import Foundation
import WebKit

// Keep private programme metadata separate from exported guides and preferences.
actor AdultListingStore {
    private let directory:URL
    init(directory:URL=URL.applicationSupportDirectory.appendingPathComponent("ca.geekcafe.dial/AdultListings",isDirectory:true)){
        self.directory=directory
    }
    private func file(_ slug:String) throws -> URL {
        guard TVPage("adult:"+slug) != nil else{throw CocoaError(.fileReadInvalidFileName)}
        return directory.appendingPathComponent(slug+".json")
    }
    func load(_ slug:String) throws -> Data {
        let url=try file(slug)
        guard let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,size<=1_000_000 else{throw CocoaError(.fileReadCorruptFile)}
        return try Data(contentsOf:url)
    }
    func save(_ data:Data,for slug:String) throws {
        let url=try file(slug)
        guard data.count<=1_000_000 else{throw CocoaError(.fileWriteUnknown)}
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try Task.checkCancellation()
        try data.write(to:url,options:.atomic)
    }
    func remove(_ slug:String) throws {
        let url=try file(slug)
        if FileManager.default.fileExists(atPath:url.path){try FileManager.default.removeItem(at:url)}
    }
}

// Metadata and explicit playback share an isolated, temporary store so site
// verification can be completed in the visible channel window.
@MainActor final class AdultListings: NSObject, WKScriptMessageHandlerWithReply, WKNavigationDelegate {
    static let store = WKWebsiteDataStore.nonPersistent()
    private let cache=AdultListingStore()
    private var rules: WKContentRuleList?
    private var reader: WKWebView?
    private var job: Task<Void,Never>?
    private var revision = 0

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard action.targetFrame?.isMainFrame == true, let url=action.request.url,
              TVPage.adult("").allows(url) else {decisionHandler(.cancel);return}
        decisionHandler(.allow)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?,String?) -> Void) {
        guard message.frameInfo.isMainFrame,message.frameInfo.securityOrigin.host=="ca.dforward.dial",
              let slug=message.body as? String else {replyHandler(nil,"Invalid request");return}
        if slug=="cancel:" {
            revision+=1;job?.cancel();reader?.stopLoading();reader=nil;job=nil
            replyHandler([],nil);return
        }
        if slug.hasPrefix("delete:") {
            Task {
                do {try await cache.remove(String(slug.dropFirst(7)));replyHandler([],nil)}
                catch {replyHandler(nil,"Could not remove cached listings.")}
            }
            return
        }
        if slug.hasPrefix("cached:") {
            Task {
                guard let data=try? await cache.load(String(slug.dropFirst(7))),
                      let rows=try? JSONSerialization.jsonObject(with:data) as? [[String:Any]] else{replyHandler([],nil);return}
                replyHandler(rows,nil)
            }
            return
        }
        guard let page=TVPage("adult:"+slug),job==nil else {replyHandler(nil,"Reader unavailable");return}
        let token=revision
        job=Task { @MainActor in
            defer {if self.revision==token {self.reader?.stopLoading();self.reader=nil;self.job=nil}}
            do {
                var rows=try await self.read(page)
                try Task.checkCancellation()
                if !rows.isEmpty {
                    rows[0]["updated"]=Int(Date.now.timeIntervalSince1970)
                    let bytes=try JSONSerialization.data(withJSONObject:rows)
                    try await cache.save(bytes,for:slug)
                }
                replyHandler(rows,nil)
            } catch {replyHandler(nil,"Listings unavailable")}
        }
    }

    private func read(_ page:TVPage) async throws -> [[String:Any]] {
        if rules==nil {
            let json = #"[{"trigger":{"url-filter":".*","resource-type":["image","media","font","style-sheet"]},"action":{"type":"block"}}]"#
            rules=try await WKContentRuleListStore.default().compileContentRuleList(forIdentifier:"DialMetadata",encodedContentRuleList:json)
        }
        try Task.checkCancellation()
        guard let rules else{return []}
        let config=WKWebViewConfiguration()
        config.websiteDataStore=Self.store
        config.mediaTypesRequiringUserActionForPlayback = .all
        config.userContentController.add(rules)
        let view=WKWebView(frame:CGRect(x:0,y:0,width:1024,height:768),configuration:config)
        view.navigationDelegate=self
        reader=view
        return try await Self.collect(page){url in
            try await self.readPage(url,channel:page,view:view)
        }
    }

    static func collect(_ page:TVPage,fetch:(URL) async throws -> [String:Any]?) async throws -> [[String:Any]] {
        for start in [page.url.appendingPathComponent("videos"),page.url] {
            var next:URL?=start
            var seen=Set<String>(),rows=[[String:Any]]()
            // Bound requests even if the provider repeats pages or pagination loops.
            for _ in 0..<30 {
                guard let url=next else{break}
                try Task.checkCancellation()
                guard let result=try await fetch(url),
                      let entries=result["rows"] as? [[String:Any]],!entries.isEmpty else{
                    // A failed continuation must not replace a complete cached list.
                    if !rows.isEmpty {throw URLError(.cannotLoadFromNetwork)}
                    break
                }
                let count=rows.count
                for row in entries {
                    guard let key=row["key"] as? String,seen.insert(key).inserted else{continue}
                    rows.append(row)
                    if rows.count==300 {return rows}
                }
                guard rows.count>count else{throw URLError(.badServerResponse)}
                next=nil
                if let text=result["next"] as? String,let candidate=URL(string:text),
                   page.allows(candidate),candidate.port==nil,
                   [page.url.path,page.url.path+"/videos"].contains(candidate.path){
                    next=candidate
                }
            }
            if !rows.isEmpty {return rows}
        }
        return []
    }

    private func readPage(_ url:URL,channel:TVPage,view:WKWebView) async throws -> [String:Any]? {
        view.load(URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12))
        defer {view.stopLoading()}
        let number=URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.first{$0.name=="page"}?.value ?? "1"
        for attempt in 0..<30 {
            try await Task.sleep(nanoseconds:400_000_000)
            guard let loaded=view.url,channel.allows(loaded),
                  loaded.path==channel.url.path || loaded.path==channel.url.path+"/videos" else{continue}
            if let result=try? await view.callAsyncJavaScript(Self.extract,arguments:["expectedPage":number],in:nil,contentWorld:.defaultClient) as? [String:Any],
               let entries=result["rows"] as? [[String:Any]],!entries.isEmpty {return result}
            if attempt>=6 && !view.isLoading {break}
        }
        return nil
    }

    static let extract = #"""
    const current=new URL(location.href)
    if((current.searchParams.get('page')||'1')!==expectedPage)return null
    const seen=new Set(),out=[]
    const avatar=document.querySelector('.previewAvatarPicture img, img.jcrop-preview, .channelAvatar img, .channelLogo img')
    let icon=''
    for(const src of [avatar?.getAttribute('data-src'),avatar?.getAttribute('data-original'),avatar?.getAttribute('src')]){
      if(!src)continue
      try{
        const url=new URL(src,location.href)
        if(url.protocol==='https:'&&url.hostname.endsWith('.phncdn.com')&&!url.username&&!url.password&&!url.port&&url.href.length<2048){
          icon=url.href;break
        }
      }catch{}
    }
    for(const a of document.querySelectorAll('a[href*="view_video.php?"]')){
      let link
      try{link=new URL(a.href,location.href)}catch{continue}
      const key=link.searchParams.get('viewkey')
      if(link.origin!==location.origin||!key||!/^[A-Za-z0-9_-]{5,64}$/.test(key)||seen.has(key))continue
      const card=a.closest('li.videoBox,li.pcVideoListItem,[data-video-vkey],.videoBox,li')
      if(!card||card.closest('aside,.adContainer,.sponsored,.recommendedVideos,.relatedVideos'))continue
      // The thumbnail often contains only the clock, even when it has a title attribute.
      const titleLink=card.querySelector('.title a, a.title, .videoTitle a, a.gtm-event-thumb-click, .title')
      const image=a.querySelector('img')
      const title=[titleLink?.textContent,titleLink?.getAttribute('title'),titleLink?.getAttribute('data-title'),
        a.getAttribute('title'),a.getAttribute('data-title'),image?.getAttribute('alt'),image?.getAttribute('title'),
        card.getAttribute('data-video-title'),a.getAttribute('aria-label')]
        .map(value=>(value||'').replace(/\s+/g,' ').trim())
        .find(value=>value&&!/^(?:\d{1,2}:)?\d{1,3}:[0-5]\d$/.test(value))
      const time=card.querySelector('.duration,.videoDuration,[data-duration],time')
      const raw=(time?.getAttribute('data-duration')||time?.textContent||'').trim()
      const stamp=raw.match(/\b(?:\d{1,2}:)?\d{1,3}:[0-5]\d\b/)
      const seconds=stamp?stamp[0].split(':').reduce((n,x)=>n*60+Number(x),0):Number(raw)
      if(!title||!Number.isInteger(seconds)||seconds<1||seconds>86400)continue
      seen.add(key);out.push({key,title:title.slice(0,240),seconds})
      if(out.length>=300)break
    }
    if(out.length&&icon)out[0].icon=icon
    let next=''
    for(const a of document.querySelectorAll('a[rel="next"],.pagination3 a,.pagination a,.page_next a,a[href*="page="]')){
      try{
        const url=new URL(a.href,location.href)
        if(url.origin===current.origin &&
           url.pathname.replace(/\/videos$/,'')===current.pathname.replace(/\/videos$/,'') &&
           url.searchParams.get('page')===String(Number(expectedPage)+1)){
          next=url.href;break
        }
      }catch{}
    }
    return {rows:out,next}
    """#
}

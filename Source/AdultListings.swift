import Foundation
import WebKit

// Metadata and explicit playback share an isolated, temporary store so site
// verification can be completed in the visible channel window.
@MainActor final class AdultListings: NSObject, WKScriptMessageHandlerWithReply, WKNavigationDelegate {
    static let store = WKWebsiteDataStore.nonPersistent()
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
        guard let page=TVPage("adult:"+slug),job==nil else {replyHandler(nil,"Reader unavailable");return}
        let token=revision
        job=Task { @MainActor in
            defer {if self.revision==token {self.reader?.stopLoading();self.reader=nil;self.job=nil}}
            do {
                let rows=try await self.read(page)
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
        for url in [page.url.appendingPathComponent("videos"),page.url] {
            try Task.checkCancellation()
            view.load(URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12))
            for attempt in 0..<30 {
                try await Task.sleep(nanoseconds:400_000_000)
                guard let loaded=view.url, page.allows(loaded),
                      loaded.path==page.url.path || loaded.path==page.url.path+"/videos" else {continue}
                if let rows=try? await view.callAsyncJavaScript(Self.extract,arguments:[:],in:nil,contentWorld:.defaultClient) as? [[String:Any]], !rows.isEmpty {return rows}
                if attempt>=6 && !view.isLoading {break}
            }
            view.stopLoading()
        }
        return []
    }

    static let extract = #"""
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
      const link=new URL(a.href,location.href)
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
      if(out.length>=30)break
    }
    if(out.length&&icon)out[0].icon=icon
    return out
    """#
}

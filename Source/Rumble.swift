import Cocoa
import WebKit

@MainActor final class Rumble: NSObject, WKScriptMessageHandlerWithReply, WKNavigationDelegate {
    static let store=WKWebsiteDataStore(forIdentifier:UUID(uuidString:"CA133693-8910-4A1A-A56D-A1AE52A03801")!)
    static func embed(_ key:String,_ seconds:Int)->URL? {
        guard key.range(of:"^v[a-z0-9]{1,14}$",options:.regularExpression) != nil,(0...86400).contains(seconds) else{return nil}
        return URL(string:"https://rumble.com/embed/\(key)/?autoplay=2&start=\(seconds)")
    }
    // The public embed advertises the same adaptive playlist as /videos.
    static func playlist(in html:String)->String? {
        guard let range=html.range(of:#""hls"\s*:\s*\{\s*"url"\s*:\s*"[^"]+""#,options:.regularExpression),
              let start=html[range].lastIndex(of:"{"),
              let pair=try? JSONDecoder().decode([String:String].self,from:Data((String(html[start..<range.upperBound])+"}").utf8)),
              let url=pair["url"],url.range(of:#"^https://rumble\.com/hls-vod/[A-Za-z0-9_-]+/playlist\.m3u8$"#,options:.regularExpression) != nil
        else{return nil}
        return url
    }
    // Live listings change independently of the six-hour subscription import.
    struct LiveResult: Sendable {
        let path:String
        var key="", title="", stream="", started=0
        var payload:[String:Any] { ["path":path,"key":key,"title":title,"stream":stream,"started":started] }
    }
    // nil means the listing failed, an empty key means a confirmed offline channel.
    nonisolated static func liveListing(_ html:String,path:String)->LiveResult? {
        let scripts = try! NSRegularExpression(pattern:#"(?s)<script\b[^>]*type="application/json"[^>]*>(.*?)</script>"#)
        var result:LiveResult?
        for match in scripts.matches(in:html,range:NSRange(html.startIndex...,in:html)) {
            guard let range=Range(match.range(at:1),in:html),
                  let json=try? JSONSerialization.jsonObject(with:Data(html[range].utf8)) as? [String:Any],
                  let items=json["items"] as? [[String:Any]] else{continue}
            if items.isEmpty { result=LiveResult(path:path) }
            for item in items {
                guard item["object_type"] as? String=="video",let by=item["by"] as? [String:Any],
                      let owner=by["relative_url"] as? String,owner.lowercased()==path.lowercased() else{continue}
                result=LiveResult(path:path)
                guard item["live"] as? Bool==true,item["livestream_status"] as? Int==2,
                      item["live_placeholder"] as? Bool != true,item["is_age_restricted"] as? Bool != true,
                      item["is_processing"] as? Bool != true,item["visibility"] as? String=="public",
                      let id=item["id"] as? Int,id>0,let title=item["title"] as? String else{continue}
                let media=item["videos"] as? [[String:Any]] ?? []
                let url=media.first{$0["type"] as? String=="hls"}?["url"] as? String ?? ""
                let start=ISO8601DateFormatter().date(from:item["live_streamed_on"] as? String ?? "")
                return LiveResult(path:path,key:"v"+String(id,radix:36),title:String(title.prefix(300)),
                                  stream:url,started:Int(start?.timeIntervalSince1970 ?? 0))
            }
        }
        return result
    }
    nonisolated static func fetchLive(_ path:String) async -> LiveResult? {
        guard path.range(of:#"^/(c|user)/[\w.-]+$"#,options:.regularExpression) != nil else{return nil}
        for suffix in ["/livestreams",""] {
            guard let url=URL(string:"https://rumble.com"+path+suffix),
                  let (data,response)=try? await URLSession.shared.data(for:URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12)),
                  let http=response as? HTTPURLResponse,http.url?.host=="rumble.com" else{return nil}
            if http.statusCode==404 && !suffix.isEmpty {continue}
            guard http.statusCode==200 else{return nil}
            return liveListing(String(decoding:data,as:UTF8.self),path:path)
        }
        return nil
    }
    nonisolated static func scanLive(_ paths:[String]) async -> [LiveResult] {
        await withTaskGroup(of:LiveResult?.self){ group in
            var results=[LiveResult]()
            for (i,path) in paths.enumerated() {
                if i>=4,let result=await group.next() ?? nil {results.append(result)}
                group.addTask { await fetchLive(path) }
            }
            for await result in group {if let result {results.append(result)}}
            return results
        }
    }
    private static let account=URL(string:"https://rumble.com/account/channel/subscriptions")!
    private var browser:WKWebView?
    private var panel:NSPanel?
    private var timer:Timer?
    private var importing=false
    private var reply:((Any?,String?)->Void)?
    private var cache:URL {
        URL.applicationSupportDirectory.appending(path:"ca.geekcafe.dial/rumble.json")
    }
    private func read()->[String:Any] {
        guard let data=try? Data(contentsOf:cache),let value=try? JSONSerialization.jsonObject(with:data) as? [String:Any] else{return [:]}
        return value
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping (Any?,String?)->Void){
        guard message.frameInfo.isMainFrame,message.frameInfo.securityOrigin.host=="ca.dforward.dial",
              let op=message.body as? String,let host=message.webView else{replyHandler(nil,"Unexpected source");return}
        if op.hasPrefix("stream:"),let url=Self.embed(String(op.dropFirst(7)),0){
            Task {
                do {
                    let (data,response)=try await URLSession.shared.data(for:URLRequest(url:url,timeoutInterval:9))
                    guard let http=response as? HTTPURLResponse,http.statusCode==200,http.url?.host=="rumble.com",
                          let stream=Self.playlist(in:String(decoding:data,as:UTF8.self)) else{replyHandler("",nil);return}
                    replyHandler(stream,nil)
                } catch {replyHandler("",nil)}
            }
            return
        }
        if op=="live" {
            let paths=(read()["rows"] as? [[String:Any]] ?? []).compactMap{$0["path"] as? String}
            Task {
                let results=await Self.scanLive(paths)
                replyHandler(results.map{$0.payload},nil)
            }
            return
        }
        if op=="cache" {replyHandler(read(),nil);return}
        guard reply==nil else{replyHandler(nil,"Rumble sync is running.");return}
        if op=="disconnect" {
            do {
                if FileManager.default.fileExists(atPath:cache.path){try FileManager.default.removeItem(at:cache)}
            } catch {replyHandler(nil,"Could not clear the Rumble guide.");return}
            Self.store.removeData(ofTypes:WKWebsiteDataStore.allWebsiteDataTypes(),modifiedSince:.distantPast){replyHandler([String:Any](),nil)}
            return
        }
        guard op=="connect" || op=="sync" else{replyHandler(nil,"Unknown Rumble action.");return}
        let config=WKWebViewConfiguration()
        config.websiteDataStore=Self.store
        config.preferences.inactiveSchedulingPolicy = .none
        let view=WKWebView(frame:NSRect(x:0,y:0,width:820,height:540),configuration:config)
        browser=view
        reply=replyHandler
        view.navigationDelegate=self
        if op=="connect",let window=host.window {
            let sheet=NSPanel(contentRect:NSRect(x:0,y:0,width:820,height:592),styleMask:[.titled,.resizable],backing:.buffered,defer:false)
            sheet.title="Dial · Rumble"
            let cancel=NSButton(title:"Cancel",target:self,action:#selector(cancelLogin))
            cancel.keyEquivalent="\u{1b}"
            cancel.frame=NSRect(x:715,y:550,width:90,height:32)
            cancel.autoresizingMask=[.minXMargin,.minYMargin]
            let label=NSTextField(labelWithString:"Sign in to Rumble. Dial will sync your followed channels automatically.")
            let retry=NSButton(title:"Load follows",target:self,action:#selector(loadFollows))
            retry.frame=NSRect(x:590,y:550,width:125,height:32)
            retry.autoresizingMask=[.minXMargin,.minYMargin]
            sheet.contentView?.addSubview(retry)
            label.frame=NSRect(x:16,y:553,width:570,height:24)
            label.autoresizingMask=[.width,.minYMargin]
            view.autoresizingMask=[.width,.height]
            sheet.contentView?.addSubview(view)
            sheet.contentView?.addSubview(label)
            sheet.contentView?.addSubview(cancel)
            panel=sheet
            window.beginSheet(sheet)
        }
        timer=Timer.scheduledTimer(withTimeInterval:op=="connect" ? 600:120,repeats:false){[weak self] _ in
            Task{@MainActor in self?.finish(nil,"Rumble timed out. Your guide was kept.")}
        }
        loadFollows()
    }
    @objc private func loadFollows(){
        browser?.load(URLRequest(url:Self.account,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:35))
    }
    @objc private func cancelLogin(){finish(nil,"Rumble sign-in cancelled.")}
    private func dismiss(){
        if let panel {panel.sheetParent?.endSheet(panel);panel.orderOut(nil)}
        panel=nil
    }
    private func finish(_ result:Any?,_ error:String?){
        timer?.invalidate();timer=nil;importing=false
        dismiss()
        browser?.navigationDelegate=nil
        browser?.stopLoading()
        browser=nil
        let callback=reply
        reply=nil
        callback?(result,error)
    }
    func webView(_ view:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void){
        guard action.targetFrame?.isMainFrame != false else{decisionHandler(.allow);return}
        guard let url=action.request.url,url.scheme=="https",let host=url.host,
              host=="rumble.com" || host.hasSuffix(".rumble.com") || host=="accounts.google.com" || host=="appleid.apple.com"
        else{decisionHandler(.cancel);return}
        decisionHandler(.allow)
    }
    func webView(_ view:WKWebView,didFinish navigation:WKNavigation!){
        guard view===browser,!importing,let url=view.url else{return}
        guard url.host==Self.account.host,url.path==Self.account.path else{
            if panel==nil {finish(nil,"Sign in to Rumble again. Your guide was kept.")}
            return
        }
        guard let file=Bundle.main.url(forResource:"Rumble",withExtension:"js"),let source=try? String(contentsOf:file,encoding:.utf8)
        else{finish(nil,"Rumble support is missing.");return}
        importing=true
        dismiss()
        let previous=read()["rows"] as? [[String:Any]] ?? []
        let hints=previous.map{["path":$0["path"] ?? "","category":$0["category"] ?? "","categories":$0["categories"] ?? [:]]}
        view.callAsyncJavaScript(source+"\nreturn await rumbleListings(previous)",arguments:["previous":hints],in:nil,in:.defaultClient){[weak self,weak view] result in
            guard let self,let view,self.browser===view else{return}
            do {
                guard var value=try result.get() as? [String:Any],var rows=value["rows"] as? [[String:Any]] else{
                    self.finish(nil,"No Rumble listings returned.");return
                }
                let cached=Dictionary(previous.compactMap{row in (row["path"] as? String).map{($0,row)}},uniquingKeysWith:{one,_ in one})
                for i in rows.indices where rows[i]["videos"]==nil {
                    if let path=rows[i]["path"] as? String,let old=cached[path]{rows[i]=old}
                }
                value["rows"]=rows
                let data=try JSONSerialization.data(withJSONObject:value)
                try FileManager.default.createDirectory(at:self.cache.deletingLastPathComponent(),withIntermediateDirectories:true)
                try data.write(to:self.cache,options:.atomic)
                self.finish(value,nil)
            } catch {
                self.finish(nil,"Could not sync Rumble. Check your sign-in and followed channels. Your guide was kept.")
            }
        }
    }
    func webView(_ view:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){
        if view===browser && (error as NSError).code != NSURLErrorCancelled {finish(nil,"Could not connect to Rumble. Your guide was kept.")}
    }
    func webView(_ view:WKWebView,didFail navigation:WKNavigation!,withError error:Error){
        webView(view,didFailProvisionalNavigation:navigation,withError:error)
    }
    func webViewWebContentProcessDidTerminate(_ view:WKWebView){
        if view===browser {finish(nil,"Rumble closed. Please try again.")}
    }
}

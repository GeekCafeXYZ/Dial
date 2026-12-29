import Cocoa
import WebKit

enum TVPage:Equatable {
    case discover, creator(String), adult(String)
    init?(_ message:String) {
        if message=="youtubeTV" {self = .discover}
        else if message.range(of:"^creator:UC[A-Za-z0-9_-]{22}$",options:.regularExpression) != nil {
            self = .creator(String(message.dropFirst(8)))
        } else if message.range(of:"^adult:[a-z0-9][a-z0-9_-]{0,79}$",options:.regularExpression) != nil {
            self = .adult(String(message.dropFirst(6)))
        } else {return nil}
    }
    var url:URL {
        switch self {
        case .discover:return URL(string:"https://www.youtube.com/tv")!
        case .creator(let id):return URL(string:"https://www.youtube.com/channel/"+id)!
        case .adult(let slug):return URL(string:"https://www.pornhub.com/channels/"+slug)!
        }
    }
    var isAdult:Bool {if case .adult=self{return true};return false}
    func allows(_ url:URL)->Bool {
        guard url.scheme=="https",let h=url.host?.lowercased(),url.user==nil,url.password==nil else{return false}
        if isAdult {return h=="pornhub.com" || h.hasSuffix(".pornhub.com")}
        return h=="youtube.com" || h.hasSuffix(".youtube.com") || h=="accounts.google.com" || h=="consent.google.com"
    }
}
@MainActor final class YouTubeTV:NSObject, WKNavigationDelegate {
    private let page:TVPage
    private let web:WKWebView
    private let guide:WKWebView
    private let container=NSView()
    private weak var window:NSWindow?
    var finished:((String)->Void)?
    init(host:WKWebView,page:TVPage = .discover){
        self.page=page
        guide=host
        window=host.window
        let config=WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback=[]
        if page.isAdult {config.websiteDataStore = .nonPersistent()}
        else if #available(macOS 14.0,*) {
            config.websiteDataStore=WKWebsiteDataStore(forIdentifier:UUID(uuidString:"2F0E0D66-318F-44A2-BF75-0FEA4753D7D9")!)
        }
        web=WKWebView(frame:host.bounds,configuration:config)
        super.init()
        if page == .discover {web.customUserAgent="Mozilla/5.0 (SMART-TV; LINUX; Tizen 10.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/150.0.0.0 TV Safari/537.36"}
        web.navigationDelegate=self
        container.frame=host.bounds
        container.autoresizingMask=[.width,.height]
        window?.contentView=container
        // Keep the guide attached for controller routing, independent of its scroll position.
        host.frame=container.bounds
        host.autoresizingMask=[.width,.height]
        container.addSubview(host)
        host.isHidden=true
        web.translatesAutoresizingMaskIntoConstraints=false
        container.addSubview(web)
        NSLayoutConstraint.activate([
            web.leftAnchor.constraint(equalTo:container.leftAnchor),
            web.topAnchor.constraint(equalTo:container.topAnchor),
            web.rightAnchor.constraint(equalTo:container.rightAnchor),
            web.bottomAnchor.constraint(equalTo:container.bottomAnchor)
        ])
        container.layoutSubtreeIfNeeded()
        web.underPageBackgroundColor = .black
        window?.makeFirstResponder(web)
        window?.title=page.isAdult ? "Dial · 18+" : "Dial · YouTube on TV"
        web.load(URLRequest(url:page.url,cachePolicy:.reloadIgnoringLocalCacheData))
    }
    func close(_ message:String=""){
        guard let done=finished else{return}
        finished=nil
        web.navigationDelegate=nil
        web.stopLoading()
        web.pauseAllMediaPlayback()
        web.removeFromSuperview()
        guide.removeFromSuperview()
        guide.isHidden=false
        window?.contentView=guide
        done(message)
    }
    static let keys:[String:(UInt16,String)]=[
        "select":(36,"\r"), "back":(51,"\u{7f}"), "left":(123,"\u{f702}"), "right":(124,"\u{f703}"),
        "down":(125,"\u{f701}"), "up":(126,"\u{f700}"), "pause":(49," ")
    ]
    func control(_ action:String){
        if action=="wide" || action=="account" {close();return}
        if page != .discover {
            if action=="back" {if web.canGoBack {_=web.goBack()}else{close()};return}
            if ["up","down","left","right","select"].contains(action){
                web.callAsyncJavaScript("""
                const links=Array.from(document.querySelectorAll('a[href],button,input')).filter(b=>b.getClientRects().length&&!b.disabled)
                const i=links.indexOf(document.activeElement)
                if(action==='select'){if(i>=0)links[i].click();return}
                const step=action==='left'||action==='up'?-1:1
                const b=links[Math.max(0,Math.min(links.length-1,i+step))]
                if(b){b.focus();b.scrollIntoView({block:'nearest'})}
                """,arguments:["action":action],in:nil,in:.page,completionHandler:nil)
                return
            }
        }
        guard let (key,text)=Self.keys[action],let window=web.window,window.isKeyWindow else{return}
        for kind in [NSEvent.EventType.keyDown,.keyUp]{
            guard let event=NSEvent.keyEvent(with:kind,location:.zero,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,characters:text,charactersIgnoringModifiers:text,isARepeat:false,keyCode:key) else{return}
            window.sendEvent(event)
        }
    }
    func webView(_ view:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void){
        guard action.targetFrame?.isMainFrame != false else{decisionHandler(.allow);return}
        guard let url=action.request.url,page.allows(url) else{decisionHandler(.cancel);return}
        if action.targetFrame==nil{decisionHandler(.cancel);view.load(action.request);return}
        decisionHandler(.allow)
    }
    func webView(_ view:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){
        let e=error as NSError
        if e.code != NSURLErrorCancelled && e.code != 102 {close("Channel could not load. Check your connection and try again.")}
    }
    func webViewWebContentProcessDidTerminate(_ view:WKWebView){close("Page closed. Select the channel to reopen it.")}
}

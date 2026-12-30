import Cocoa
import WebKit

@MainActor final class XboxSession:NSObject,WKNavigationDelegate,WKUIDelegate,WKScriptMessageHandler {
    static let startURL=URL(string:"https://www.xbox.com/remoteplay")!
    static let world=WKContentWorld.world(name:"DialXbox")
    static let choiceKey="dialXboxPreferredConsole"
    var onClose:((String)->Void)?
    private var page:WKWebView?
    private var children=[WKWebView]()
    private let surface=NSView()
    private var loadingCover:NSView?
    private var loadingTimeout:DispatchWorkItem?
    private var revealWork:DispatchWorkItem?

    private func beginLoading(){
        endLoading()
        let cover=NSView(frame:surface.bounds)
        cover.autoresizingMask=[.width,.height]
        cover.appearance=NSAppearance(named:.darkAqua)
        cover.wantsLayer=true
        cover.layer?.backgroundColor=NSColor(srgbRed:0.035,green:0.085,blue:0.065,alpha:1).cgColor
        let spinner=NSProgressIndicator()
        spinner.style = .spinning
        spinner.controlSize = .large
        spinner.sizeToFit()
        let title=NSTextField(labelWithString:"Loading Xbox")
        title.font = .systemFont(ofSize:27,weight:.semibold)
        title.textColor = .white
        let stack=NSStackView(views:[spinner,title])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing=18
        stack.translatesAutoresizingMaskIntoConstraints=false
        cover.addSubview(stack)
        NSLayoutConstraint.activate([stack.centerXAnchor.constraint(equalTo:cover.centerXAnchor),
                                     stack.centerYAnchor.constraint(equalTo:cover.centerYAnchor)])
        surface.addSubview(cover,positioned:.above,relativeTo:page)
        loadingCover=cover
        spinner.startAnimation(nil)
        // Leave a stalled or cancelled navigation accessible for retry.
        let timeout=DispatchWorkItem{[weak self] in self?.endLoading()}
        loadingTimeout=timeout
        DispatchQueue.main.asyncAfter(deadline:.now()+30,execute:timeout)
    }
    private func endLoading(){
        revealWork?.cancel();revealWork=nil
        loadingTimeout?.cancel();loadingTimeout=nil
        loadingCover?.removeFromSuperview();loadingCover=nil
    }
    private weak var dialWindow:NSWindow?
    private var guide:WKWebView?
    private var signingIn=Set<ObjectIdentifier>()
    private var returned=false
    private var current:WKWebView? {children.last ?? page}
    static func xboxSite(_ host:String)->Bool {
        ["xbox.com","www.xbox.com","play.xbox.com"].contains(host.lowercased())
    }
    static func loginSite(_ host:String)->Bool {
        let h=host.lowercased()
        return ["login.live.com","account.live.com","login.microsoftonline.com","login.microsoft.com","login.windows.net","account.microsoft.com","login.microsoftonline.us","login.xbox.com"].contains(h)
    }
    static func home(_ url:URL)->Bool {
        guard xboxSite(url.host ?? "") else{return false}
        return url.path.range(of:"^/(?:[a-z]{2}-[a-z]{2}/?)?(?:play/?)?$",options:[.regularExpression,.caseInsensitive]) != nil
    }
    static func permits(_ url:URL?)->Bool{
        guard let url else{return true}
        return url.scheme=="https" || url.absoluteString=="about:blank" || url.absoluteString.isEmpty
    }
    private func show(_ web:WKWebView){
        web.uiDelegate=self
        web.navigationDelegate=self
        web.frame=surface.bounds
        web.autoresizingMask=[.width,.height]
        surface.addSubview(web)
        dialWindow?.makeFirstResponder(web)
    }
    private func reveal(){
        guard let top=current else{return}
        top.isHidden=false
        dialWindow?.makeFirstResponder(top)
    }

    func start(in host:WKWebView){
        guard let window=host.window else {onClose?("Open Dial and try channel 02 again.");return}
        guard let playbackURL=Bundle.main.url(forResource:"XboxPlayback",withExtension:"js"),
              let playback=try? String(contentsOf:playbackURL,encoding:.utf8),
              let codeURL=Bundle.main.url(forResource:"Xbox",withExtension:"js"),
              let code=try? String(contentsOf:codeURL,encoding:.utf8) else{
            onClose?("Xbox Remote Play resources are missing. Please reinstall Dial.")
            return
        }
        guide=host
        dialWindow=window
        surface.frame=host.bounds
        surface.autoresizingMask=[.width,.height]
        window.contentView=surface
        window.title="Dial · Xbox Remote Play"
        let config=WKWebViewConfiguration()
        if #available(macOS 14.0,*) {
            config.preferences.inactiveSchedulingPolicy = .none
            config.websiteDataStore=WKWebsiteDataStore(forIdentifier:UUID(uuidString:"A038DC1D-3242-44D0-AB24-21B685C79F21")!)
        }
        config.userContentController.addUserScript(WKUserScript(source:playback,injectionTime:.atDocumentStart,forMainFrameOnly:true,in:.page))
        config.mediaTypesRequiringUserActionForPlayback=[]
        config.applicationNameForUserAgent="Version/18.0 Safari/605.1.15"
        let name=DialPreferences.store.string(forKey:Self.choiceKey) ?? ""
        let preferred=(try? JSONEncoder().encode(name)).map{String(decoding:$0,as:UTF8.self)} ?? "\"\""
        config.userContentController.add(self,contentWorld:Self.world,name:"consoleChoice")
        config.userContentController.addUserScript(WKUserScript(source:"const preferred="+preferred+";\n"+code,injectionTime:.atDocumentEnd,forMainFrameOnly:true,in:Self.world))
        let web=WKWebView(frame:host.bounds,configuration:config)
        page=web
        show(web)
        beginLoading()
        web.load(URLRequest(url:Self.startURL))
    }
    func userContentController(_ controller:WKUserContentController,didReceive m:WKScriptMessage){
        guard m.frameInfo.isMainFrame,m.webView===current,let u=m.frameInfo.request.url,u.scheme=="https",
              ["xbox.com","www.xbox.com","play.xbox.com"].contains(u.host ?? ""),
              let name=m.body as? String,!name.isEmpty,name.count<=100 else{return}
        DialPreferences.store.set(name,forKey:Self.choiceKey)
    }
    func close(_ message:String=""){
        guard let web=page else{return}
        endLoading()
        page=nil
        web.configuration.userContentController.removeScriptMessageHandler(forName:"consoleChoice",contentWorld:Self.world)
        for v in children+[web]{
            v.navigationDelegate=nil;v.uiDelegate=nil
            v.stopLoading();v.removeFromSuperview()
        }
        children.removeAll()
        if let guide {
            dialWindow?.contentView=guide
            dialWindow?.title="Dial "+(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "")
        }
        guide=nil
        onClose?(message)
        onClose=nil
    }
    func retry(){
        guard let page else{return}
        while let child=children.last {dismiss(child)}
        signingIn.removeAll()
        returned=false
        beginLoading()
        page.load(URLRequest(url:Self.startURL,cachePolicy:.reloadIgnoringLocalCacheData))
    }
    // Preserve WebKit's opener, POST body, cookies and callback relationship.
    // A new browsing context always uses the same physical Dial window.
    func webView(_ webView:WKWebView,createWebViewWith configuration:WKWebViewConfiguration,for action:WKNavigationAction,windowFeatures:WKWindowFeatures)->WKWebView? {
        guard page != nil,action.targetFrame==nil,Self.permits(action.request.url),children.count<6 else{return nil}
        let child=WKWebView(frame:surface.bounds,configuration:configuration)
        current?.isHidden=true
        children.append(child)
        show(child)
        return child
    }
    func webViewDidClose(_ webView:WKWebView){
        if webView===page {close()} else {dismiss(webView)}
    }
    private func dismiss(_ child:WKWebView){
        guard let i=children.firstIndex(where:{$0===child}) else{return}
        children.remove(at:i)
        signingIn.remove(ObjectIdentifier(child))
        child.uiDelegate=nil;child.navigationDelegate=nil
        child.stopLoading();child.removeFromSuperview()
        reveal()
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void){
        guard action.targetFrame?.isMainFrame != false else{decisionHandler(.allow);return}
        decisionHandler(Self.permits(action.request.url) ? .allow:.cancel)
    }
    func webView(_ webView:WKWebView,didStartProvisionalNavigation navigation:WKNavigation!){
        if webView===page {revealWork?.cancel();revealWork=nil}
    }
    func webView(_ webView:WKWebView,didCommit navigation:WKNavigation!){
        guard let host=webView.url?.host else{return}
        if Self.loginSite(host){signingIn.insert(ObjectIdentifier(webView))}
        if webView===current {dialWindow?.title="Dial · "+host}
    }
    // The remote-play shell finishes navigation before its console list is populated.
    private func waitForConsoleList(_ web:WKWebView,attempt:Int=0){
        guard web===page,loadingCover != nil,!web.isLoading,let url=web.url else{return}
        guard Self.xboxSite(url.host ?? ""),attempt<22 else{
            endLoading();return
        }
        let ready="""
        const visible=el=>el.getClientRects().length && !el.disabled && !el.closest('[aria-hidden="true"]')
        const actions=document.querySelectorAll('button,[role="button"],a[href],[class*="ConsoleCard" i]')
        return !!document.querySelector('video,[aria-modal="true"]') ||
          [...actions].some(el=>visible(el) && /connect a console|enable remote features|connected standby|sign in to|add a console|set up your console/i.test(
             el.innerText+' '+el.getAttribute('aria-label'))) ||
          [...document.querySelectorAll('main [aria-haspopup],main [role="alert"]')].some(el=>
             visible(el) && !el.closest('header,nav,footer,aside') && el.innerText.trim().length>0)
        """
        web.callAsyncJavaScript(ready,arguments:[:],in:nil,in:Self.world){[weak self,weak web] result in
            guard let self,let web,self.page===web,self.loadingCover != nil,web.url==url,!web.isLoading else{return}
            if (try? result.get() as? Bool)==true {self.endLoading();return}
            let next=DispatchWorkItem{[weak self,weak web] in
                if let web {self?.waitForConsoleList(web,attempt:attempt+1)}
            }
            self.revealWork=next
            DispatchQueue.main.asyncAfter(deadline:.now()+0.35,execute:next)
        }
    }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
        if webView===page,loadingCover != nil {
            // Allow immediate redirects to settle. Popup sign-in views are above the cover.
            revealWork?.cancel()
            let reveal=DispatchWorkItem{[weak self,weak webView] in
                guard let self,let webView,webView===self.page,!webView.isLoading else{return}
                self.waitForConsoleList(webView)
            }
            revealWork=reveal
            DispatchQueue.main.asyncAfter(deadline:.now()+0.45,execute:reveal)
        }
        guard !returned,signingIn.contains(ObjectIdentifier(webView)),let url=webView.url,
              Self.home(url),url.query==nil,url.fragment==nil else{return}
        // A genuine popup callback can close itself. Only recover an idle Xbox home page.
        DispatchQueue.main.asyncAfter(deadline:.now()+2){[weak self,weak webView] in
            guard let self,let webView,self.current===webView,!webView.isLoading,
                  webView.url==url,!self.returned else{return}
            self.returned=true
            webView.load(URLRequest(url:Self.startURL))
        }
    }
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){
        report(error)
    }
    func webView(_ webView:WKWebView,didFail navigation:WKNavigation!,withError error:Error){
        report(error)
    }
    private func report(_ error:Error){
        let e=error as NSError
        if (e.domain==NSURLErrorDomain && e.code==NSURLErrorCancelled) || (e.domain=="WebKitErrorDomain" && e.code==102){return}
        close("Xbox page failed to load (code " + String(e.code) + "). Select 02 to retry.")
    }
    func webViewWebContentProcessDidTerminate(_ webView:WKWebView){
        close("Xbox Remote Play stopped. Select 02 to reconnect.")
    }
}

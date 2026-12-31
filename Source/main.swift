import Sparkle
import UniformTypeIdentifiers
import Cocoa
import WebKit

final class DialWindow:NSWindow {
    var onBack:(()->Void)?
    var menuExit=false
    override func cancelOperation(_ sender:Any?){
        if attachedSheet == nil {onBack?()} else {super.cancelOperation(sender)}
    }
    override func toggleFullScreen(_ sender:Any?){
        menuExit=styleMask.contains(.fullScreen) && sender is NSMenuItem
        super.toggleFullScreen(sender)
    }
}

class Host:NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    let window = DialWindow(contentRect:NSRect(x:0,y:0,width:1180,height:825),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
    let gamepad = Gamepad()
    let origin = URL(string:"https://ca.dforward.dial/")!
    var cinema=false
    var escapeMonitor:Any?
    private var restoreSpace=false
    private var lastBack:TimeInterval = -1
    private var guideSize=GuideScale(rawValue:DialPreferences.store.string(forKey:"guideSize") ?? "") ?? .auto
    private weak var guideView:WKWebView?
    private func applyGuideSize(){
        guard let view=guideView,window.contentView===view,let screen=window.screen else{return}
        let id=(screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        let external=id.map{CGDisplayIsBuiltin($0)==0} ?? true
        let zoom=guideSize.zoom(in:view.bounds.size,external:external)
        guard abs(view.pageZoom-zoom)>0.001 else{return}
        view.pageZoom=zoom
    }
    func windowDidResize(_ notification:Notification){applyGuideSize()}
    func windowDidChangeScreen(_ notification:Notification){applyGuideSize()}
    func windowDidEnterFullScreen(_ notification:Notification){applyGuideSize()}
    private var tv:YouTubeTV?
    func openTV(_ host:WKWebView,page:TVPage){
        guard tv==nil,xbox==nil else{return}
        let session=YouTubeTV(host:host,page:page)
        tv=session
        gamepad.tvInput={ [weak session] action in session?.control(action) }
        session.finished={ [weak self,weak host] message in
            guard let self,let host else{return}
            self.gamepad.tvInput=nil
            self.gamepad.active=false
            self.tv=nil
            self.window.title="Dial \(dialVersion)"
            self.applyGuideSize()
            self.window.makeFirstResponder(host)
            host.callAsyncJavaScript("tvReturned(message)",arguments:["message":message],in:nil,in:.page,completionHandler:nil)
        }
    }
    @objc func showTVResolution(){tv?.showResolution()}
    @objc func backFromTV(){tv?.close()}
    private var xbox:XboxSession?
    @MainActor func openXbox(_ host:WKWebView){
        guard tv==nil,xbox==nil else{return}
        let session=XboxSession()
        xbox=session
        gamepad.xboxExit={ [weak session] in session?.close() }
        session.onClose={ [weak self,weak host] message in
            guard let self, let host else{return}
            self.gamepad.xboxExit=nil
            self.gamepad.active=false
            self.xbox=nil
            self.applyGuideSize()
            self.window.makeFirstResponder(host)
            host.callAsyncJavaScript("xboxReturned(message)",arguments:["message":message],in:nil,in:.page,completionHandler:nil)
        }
        session.start(in:host)
    }
    @MainActor @objc func tuneXbox(){
        guard tv==nil,xbox==nil,window.attachedSheet==nil,let guide=window.contentView as? WKWebView else{return}
        guide.evaluateJavaScript("if(document.body.classList.contains('wide'))setCinema(false); launchXbox()",completionHandler:nil)
    }
    @MainActor @objc func retryXbox(){
        if let xbox {xbox.retry()} else {tuneXbox()}
    }
    @MainActor @objc func leaveXbox(){
        xbox?.close()
    }
    @MainActor @objc func forgetConsole(){
        DialPreferences.store.removeObject(forKey:XboxSession.choiceKey)
        xbox?.close("Console preference cleared. Open 02 to choose again.")
    }
    private var typing=false
    private var digits=""
    private var numberTimer:DispatchWorkItem?
    private var numberLabel:NSTextField?
    private var numberRevision=0

    private func clearNumber(){
        numberRevision+=1
        numberTimer?.cancel()
        numberTimer=nil
        digits=""
        numberLabel?.removeFromSuperview()
        numberLabel=nil
    }
    func windowDidResignKey(_ notification:Notification){clearNumber()}
    private func showNumber(_ text:String,in host:WKWebView){
        let label=numberLabel ?? NSTextField(labelWithString:"")
        let scale=host.pageZoom
        label.stringValue="  "+text+"  "
        label.font = .monospacedDigitSystemFont(ofSize:22*scale,weight:.semibold)
        label.textColor = .white
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines=1
        label.wantsLayer=true
        label.layer?.cornerRadius=10*scale
        label.layer?.backgroundColor=NSColor(srgbRed:0.05,green:0.08,blue:0.14,alpha:0.94).cgColor
        label.sizeToFit()
        let w=min(label.frame.width,host.bounds.width*0.7),h=label.frame.height
        let top=(cinema ? 32 : 80)*scale
        label.frame=CGRect(x:host.bounds.width-w-32*scale,y:host.isFlipped ? top : host.bounds.height-top-h,width:w,height:h)
        if label.superview==nil {host.addSubview(label,positioned:.above,relativeTo:nil)}
        numberLabel=label
    }
    private func commitNumber(){
        let value=digits
        clearNumber()
        guard !value.isEmpty,!typing,let host=guideView,window.contentView===host,window.isKeyWindow else{return}
        let revision=numberRevision
        host.callAsyncJavaScript("return tuneNumber(value)",arguments:["value":value],in:nil,in:.page){[weak self,weak host] result in
            guard let self,let host,self.numberRevision==revision,self.window.contentView===host,
                  case .success(let answer)=result,let name=answer as? String,!name.isEmpty else{return}
            self.window.makeFirstResponder(host)
            self.showNumber(name,in:host)
            let hide=DispatchWorkItem{[weak self] in self?.clearNumber()}
            self.numberTimer=hide
            DispatchQueue.main.asyncAfter(deadline:.now()+1.2,execute:hide)
        }
    }
    // Catch number keys even when the embedded video has keyboard focus.
    private func channelKey(_ event:NSEvent)->Bool{
        // Leave all typing and form navigation to the account page.
        if let page=watchPage,!page.isHidden,YouTubeTV.isAccountPage(page.url){return false}
        guard !typing,tv==nil,xbox==nil,let host=guideView,window.contentView===host,
              event.modifierFlags.intersection([.command,.control,.option,.shift]).isEmpty else{return false}
        // WebKit can keep keyboard focus inside the player after a channel change.
        // Route guide navigation through the same actions as the controller.
        if digits.isEmpty && !cinema,
           let action=[36:"select",76:"select",123:"left",124:"right",125:"down",126:"up"][Int(event.keyCode)] {
            if !event.isARepeat || action != "select" {
                host.callAsyncJavaScript("padAction(action)",arguments:["action":action],in:nil,in:.page,completionHandler:nil)
            }
            return true
        }
        if !digits.isEmpty && [36,76].contains(event.keyCode){
            if !event.isARepeat {commitNumber()}
            return true
        }
        var next=digits
        if event.keyCode==51 && !next.isEmpty {next.removeLast()}
        else if let key=event.characters,key.utf8.count==1,let byte=key.utf8.first,(48...57).contains(byte){
            if event.isARepeat || next.count>=5 {return true}
            next+=key
        } else {
            if !digits.isEmpty && event.keyCode != 53 {clearNumber()}
            return false
        }
        clearNumber()
        guard !next.isEmpty else{return true}
        digits=next
        showNumber(next,in:host)
        let tune=DispatchWorkItem{[weak self] in self?.commitNumber()}
        numberTimer=tune
        DispatchQueue.main.asyncAfter(deadline:.now()+1.1,execute:tune)
        return true
    }
    func handleBack(){
        if !digits.isEmpty {clearNumber();return}
        if let tv {tv.close();return}
        if let xbox {xbox.close();return}
        let now=ProcessInfo.processInfo.systemUptime
        guard now-lastBack>0.22 else{return}
        lastBack=now
        window.makeFirstResponder(window.contentView)
        (window.contentView as? WKWebView)?.evaluateJavaScript("padAction('back')",completionHandler:nil)
    }
    func windowWillExitFullScreen(_ notification:Notification){
        restoreSpace = !window.menuExit && watchPage != nil && (cinema || ProcessInfo.processInfo.systemUptime-lastBack<0.5)
    }
    func windowDidExitFullScreen(_ notification:Notification){
        if cinema {returnToGuide()}
        window.menuExit=false
        guard restoreSpace else{return}
        restoreSpace=false
        DispatchQueue.main.async { [weak self] in
            guard let self,self.window.isVisible,!self.window.styleMask.contains(.fullScreen) else{return}
            self.window.toggleFullScreen(nil)
        }
    }
    func returnToGuide(){
        (window.contentView as? WKWebView)?.evaluateJavaScript("setCinema(false)",completionHandler:nil)
    }
    @MainActor func confirmRemoval(_ title:String) async ->Bool {
        guard window.isKeyWindow,window.attachedSheet==nil else{return false}
        let alert=NSAlert()
        alert.messageText="Unsubscribe from “"+title+"”?"
        alert.informativeText="This removes the subscription on YouTube across your devices. To keep the subscription, cancel and use Hide channel instead."
        let cancel=alert.addButton(withTitle:"Cancel")
        let remove=alert.addButton(withTitle:"Unsubscribe")
        remove.hasDestructiveAction=true
        cancel.keyEquivalent="\r"
        var destructive=false
        gamepad.sheetInput={action in
            switch action{
            case "back":cancel.performClick(nil)
            case "left","up","right","down":
                destructive.toggle()
                alert.window.defaultButtonCell=(destructive ? remove:cancel).cell as? NSButtonCell
            case "select":(destructive ? remove:cancel).performClick(nil)
            default:break
            }
        }
        defer{gamepad.sheetInput=nil}
        let result=await withCheckedContinuation { reply in
            alert.beginSheetModal(for:window){reply.resume(returning:$0)}
        }
        return result == .alertSecondButtonReturn
    }
    private var watchPage:WKWebView?
    private var rumblePlayer=false
    private var adultPlayer=false
    private var adultRequest:URLRequest?
    // Fit the whole YouTube player, with its own controls, in both the guide preview and fullscreen.
    private var twitchFrame:WKFrameInfo?
    // Observe the actual media element, including changes made by the site's controls.
    // The isolated script has no access to the guide's account or settings handlers.
    private func observePlayback(_ config:WKWebViewConfiguration,twitch:Bool){
        let controller=config.userContentController
        controller.add(self,contentWorld:.defaultClient,name:"mediaState")
        let script="""
        (()=>{
          if (\(twitch ? "location.origin!=='https://player.twitch.tv'||window===top" : "window!==top")) return
          if (['accounts.google.com','accounts.youtube.com','consent.google.com'].includes(location.hostname)) return
          // Twitch may restore its own volume when the first frames arrive.
          // Initialize each feed once and respect later manual adjustments.
          const twitchFeed=\(twitch ? "true" : "false")
          const initialized=new WeakSet()
          function report(){
            const v=document.querySelector('[data-dial-player] .mgp_videoWrapper video') || document.querySelector('#movie_player video.html5-main-video,#player video,#playerContainer video') || document.querySelector('video')
            if(!v)return
            if(twitchFeed&&!initialized.has(v)&&!v.ended&&!v.error){
              v.volume=1
              v.muted=false
              if(!v.paused&&v.readyState>=3)initialized.add(v)
            }
            window.webkit.messageHandlers.mediaState.postMessage(!v.paused&&!v.ended&&!v.error)
          }
          for(const event of ['playing','pause','ended','emptied','error','loadedmetadata'])
            document.addEventListener(event,e=>{if(e.target.tagName==='VIDEO')report()},true)
          report()
        })()
        """
        controller.addUserScript(WKUserScript(source:script,injectionTime:.atDocumentEnd,forMainFrameOnly:!twitch,in:.defaultClient))
    }
    private func mediaState(_ message:WKScriptMessage){
        guard let host=guideView,let page=message.webView,let playing=message.body as? Bool else{return}
        let kind:String
        if page===host,!message.frameInfo.isMainFrame,message.frameInfo.securityOrigin.host=="player.twitch.tv" {
            twitchFrame=message.frameInfo
            kind="twitch"
        }else if page===watchPage,message.frameInfo.isMainFrame {
            kind=adultPlayer ? "adult":(rumblePlayer ? "rumble":"youtube")
        }else{return}
        host.callAsyncJavaScript("reportPlayback(kind,playing)",arguments:["kind":kind,"playing":playing],in:nil,in:.page,completionHandler:nil)
    }
    private let watchStyle = """
    if(location.origin==='https://www.youtube.com' && location.pathname==='/watch'){
        const style=document.createElement('style')
        style.textContent=`
        /* A transformed or contained ancestor can anchor a fixed player below the masthead. */
        html:has(#movie_player),body:has(#movie_player),body :has(#movie_player) {
          transform:none!important;contain:none!important;will-change:auto!important;
          overflow:visible!important;clip-path:none!important;filter:none!important;
          isolation:auto!important;z-index:auto!important;
        }
        html:has(#movie_player),html body:has(#movie_player) {
          margin:0!important;overflow:hidden!important;background:black!important;
        }
        html body:has(#movie_player) :is(#masthead-container,ytd-masthead,ytm-mobile-topbar-renderer) {
          display:none!important;
        }
        /* Keep the surrounding watch layout from painting above the player. */
        html body:has(#movie_player) :is(#secondary,#below,#related,#comments,#panels,ytd-watch-metadata,ytm-watch-metadata,ytm-item-section-renderer):not(:has(#movie_player)) {
          display:none!important;
        }
        html body #movie_player {
          position:fixed!important;inset:0!important;z-index:2147483646!important;
          width:100vw!important;height:100vh!important;max-width:none!important;max-height:none!important;
          min-width:0!important;min-height:0!important;margin:0!important;padding:0!important;
          transform:none!important;background:black!important;
        }
        html body #movie_player .html5-video-container,
        html body #movie_player video.html5-main-video {
          position:absolute!important;inset:0!important;width:100%!important;height:100%!important;
          max-width:none!important;max-height:none!important;object-fit:contain!important;
        }
        `
        document.documentElement.appendChild(style)
    }
    """

    // Prefer WebKit's native HLS transport for this embed only. The site's
    // player still selects the source, checks access and handles playback.
    private func preferNativeHLS(_ controller:WKUserContentController) {
        let script = """
        (() => {
          if (location.hostname !== 'www.pornhub.com' || !location.pathname.startsWith('/embed/')) return
          if (!document.createElement('video').canPlayType('application/vnd.apple.mpegurl')) return
          for (const key of ['ManagedMediaSource','MediaSource','WebKitMediaSource']) {
            if (Object.getOwnPropertyDescriptor(window,key)?.configurable)
              Object.defineProperty(window,key,{value:undefined,configurable:true})
          }
        })()
        """
        controller.addUserScript(WKUserScript(source:script,injectionTime:.atDocumentStart,forMainFrameOnly:true,in:.page))
    }
    // Poll only the current player. No page URLs, titles or watch history are logged.
    private func checkPlayback(_ page:WKWebView,host:WKWebView,source:String,length:Int,remaining:Int,lastReload:Double?=nil){
        DispatchQueue.main.asyncAfter(deadline:.now()+2){ [weak self,weak page,weak host] in
            guard let self,let page,let host,self.watchPage===page,self.adultPlayer else{return}
            page.callAsyncJavaScript("return window.dialRecovery?.() ?? null",arguments:[:],in:nil,in:.page){
                [weak self,weak page,weak host] result in
                guard let self,let page,let host,self.watchPage===page,var request=self.adultRequest else{return}
                var next=remaining,previous=lastReload
                if !page.isHidden,!page.isLoading,page.url?.path==request.url?.path,
                   let state=(try? result.get()) as? [String:Any],
                   let position=state["position"] as? Double,position.isFinite,position>=0,position<Double(length),
                   let reason=state["reason"] as? String,["startup","empty","error","seek","buffer","clock","pause","frames"].contains(reason) {
                    // A later stall gets a new budget only after real progress.
                    if let lastReload,position >= lastReload+20 {next=2}
                    if next <= 0 {
                        if next == 0 {
                            host.callAsyncJavaScript("if(pageOpen&&shown?.adult)$('notice').textContent=message",
                                arguments:["message":"Playback stalled ("+reason+"). Press Play to retry."],in:nil,in:.page,completionHandler:nil)
                        }
                        // Keep monitoring after a manual retry without repeating the notice.
                        self.checkPlayback(page,host:host,source:source,length:length,remaining:-1,lastReload:previous)
                        return
                    }
                    next-=1
                    let resume=min(Double(length-1),position+0.25)
                    previous=resume
                    let controller=page.configuration.userContentController
                    controller.removeAllUserScripts()
                    controller.removeScriptMessageHandler(forName:"mediaState",contentWorld:.defaultClient)
                    self.preferNativeHLS(controller)
                    self.observePlayback(page.configuration,twitch:false)
                    controller.addUserScript(WKUserScript(source:source+"(\(resume),\(length))",injectionTime:.atDocumentEnd,forMainFrameOnly:true,in:.page))
                    request.cachePolicy = .reloadIgnoringLocalCacheData
                    page.load(request)
                }
                self.checkPlayback(page,host:host,source:source,length:length,remaining:next,lastReload:previous)
            }
        }
    }

    private func watchMessage(_ data:[String:Any],_ host:WKWebView){
        if let kind=data["toggleVideo"] as? String {
            let twitch=kind=="twitch"
            guard twitch ? twitchFrame != nil : (kind==(rumblePlayer ? "rumble":"youtube") && !adultPlayer),
                  let page=twitch ? host : watchPage else{return}
            page.callAsyncJavaScript("""
                const video=document.querySelector('#movie_player video.html5-main-video') || document.querySelector('video')
                if(!video)return
                if(video.paused||video.ended)await video.play()
                else video.pause()
                """,arguments:[:],in:twitch ? twitchFrame:nil,in:.defaultClient,completionHandler:nil)
            return
        }
        if data["toggleAdult"] as? Bool == true,adultPlayer,let page=watchPage {
            page.callAsyncJavaScript("""
                return await window.dialTogglePlayback?.()
                """,arguments:[:],in:nil,in:.page){ [weak self,weak page] result in
                    guard let self,let page,self.watchPage===page,let request=self.adultRequest else{return}
                    if case .success(let playing)=result,playing as? Bool==true{return}
                    page.load(request)
                }
            return
        }
        if data["close"] as? Bool == true {
            adultRequest=nil
            watchPage?.stopLoading()
            watchPage?.removeFromSuperview()
            watchPage=nil
            return
        }
        var destination:URL?
        let rumble=data["rumble"] as? String
        let adult=data["adultKey"] as? String
        if let key=rumble,let seconds=data["seconds"] as? Int {
            destination=Rumble.embed(key,seconds)
        } else if let key=adult, key.range(of:"^[a-zA-Z0-9_-]{5,64}$",options:.regularExpression) != nil {
            destination=URL(string:"https://www.pornhub.com/embed/"+key+"?autoplay=1")
        } else if let id=data["video"] as? String,
           id.range(of:"^[A-Za-z0-9_-]{11}$",options:.regularExpression) != nil,
           let seconds=data["seconds"] as? Int,seconds>=0 {
            destination=URL(string:"https://www.youtube.com/watch?v=\(id)&t=\(seconds)s")
        }
        if let url=destination {
            if adult != nil || adultPlayer || rumble != nil || rumblePlayer {
                watchPage?.pauseAllMediaPlayback()
                watchPage?.stopLoading()
                watchPage?.removeFromSuperview()
                watchPage=nil
            }
            rumblePlayer=rumble != nil
            adultPlayer=adult != nil
            if watchPage == nil {
                let config=WKWebViewConfiguration()
                config.websiteDataStore = adultPlayer ? AdultListings.store : (rumblePlayer ? Rumble.store : YouTubeTV.store)
                config.mediaTypesRequiringUserActionForPlayback=[]
                let offset=max(0,min(86400,data["seconds"] as? Int ?? 0))
                var script=watchStyle
                var playbackSource:String?
                if rumblePlayer {
                    script="""
                    if(location.origin==="https://rumble.com"&&location.pathname.startsWith("/embed/")){
                      const start=v=>v.play().catch(()=>{})
                      const video=document.querySelector("video")
                      if(video)start(video)
                      else document.addEventListener("loadedmetadata",e=>{
                        if(e.target.tagName==="VIDEO")start(e.target)
                      },{capture:true,once:true})
                    }
                    """
                } else if adultPlayer {
                    preferNativeHLS(config.userContentController)
                    config.preferences.inactiveSchedulingPolicy = .none
                    script=""
                    if let file=Bundle.main.url(forResource:"AdultPlayback",withExtension:"js"),
                          let source=try? String(contentsOf:file,encoding:.utf8) {
                        playbackSource=source
                        script=source+"(\(offset),\(data["length"] as? Int ?? 0))"
                    }
                }
                let style=WKUserScript(source:script,injectionTime:.atDocumentEnd,forMainFrameOnly:true,in:adultPlayer ? .page : .defaultClient)
                config.userContentController.addUserScript(style)
                observePlayback(config,twitch:false)
                let page=WKWebView(frame:.zero,configuration:config)
                page.navigationDelegate=self
                host.addSubview(page)
                watchPage=page
                if let source=playbackSource,let length=data["length"] as? Int,length>0 {
                    checkPlayback(page,host:host,source:source,length:length,remaining:2)
                }
            }
            let request=URLRequest(url:url)
            adultRequest=adultPlayer ? request:nil
            watchPage?.load(request)
            if adultPlayer,let page=watchPage {
                DispatchQueue.main.asyncAfter(deadline:.now()+12){ [weak self,weak host,weak page] in
                    guard let self,let page,self.watchPage===page else{return}
                    page.callAsyncJavaScript("""
                        if(!location.pathname.startsWith('/embed/')||window.dialNeedsAccess?.())return 'access'
                        const v=document.querySelector('[data-dial-player] video')
                        if(v && (v.currentTime>0 || (!v.paused && v.readyState>=2)))return 'playing'
                        if(typeof window.dialTogglePlayback!=='function')return 'script'
                        if(!v)return 'player'
                        if(v.error)return 'media'
                        if(!v.currentSrc && !v.src)return 'source'
                        return v.paused ? 'paused' : 'buffering'
                        """,arguments:[:],in:nil,in:.page){ [weak self,weak page,weak host] result in
                        guard let page,self?.watchPage===page else{return}
                        let reason:String
                        switch (try? result.get()) as? String {
                        case "playing","paused":return
                        case "access":reason="Check site access using Open site in Settings."
                        case "script":reason="Playback controls did not initialize."
                        case "player":reason="The site did not load its player."
                        case "media":reason="The video could not be decoded or loaded."
                        case "source":reason="The player has no video source."
                        default:reason="Waiting for the video to load."
                        }
                        host?.callAsyncJavaScript("if(pageOpen&&shown?.adult)$('notice').textContent=message",
                            arguments:["message":reason+" Press Play to retry."],in:nil,in:.page,completionHandler:nil)
                    }
                }
            }
        }
        guard let page=watchPage,let rect=data["rect"] as? [Double],rect.count==4 else{return}
        page.wantsLayer=true
        let wide=data["wide"] as? Bool == true
        let zoom=host.pageZoom
        page.layer?.cornerRadius=(wide || data["direct"] as? Bool == true) ? 0 : 20*zoom
        page.layer?.cornerCurve = .continuous
        page.layer?.masksToBounds=true
        page.isHidden=data["hidden"] as? Bool ?? false
        let bounds=host.bounds
        let y=host.isFlipped ? rect[1]*zoom : bounds.height-(rect[1]+rect[3])*zoom
        let frame=wide ? bounds : CGRect(x:rect[0]*zoom,y:y,width:rect[2]*zoom,height:rect[3]*zoom).intersection(bounds)
        guard page.frame != frame else{return}
        page.frame=frame
        sizeWatchPage(page)
    }
    private func sizeWatchPage(_ page:WKWebView){
        guard !YouTubeTV.isAccountPage(page.url) else{return}
        page.callAsyncJavaScript("window.dispatchEvent(new Event('resize'))",arguments:[:],in:nil,in:.defaultClient,completionHandler:nil)
    }
    func webView(_ page:WKWebView,didFinish navigation:WKNavigation!){
        if page===watchPage {sizeWatchPage(page)}
    }
    @objc func backupGuide(){
        guard window.attachedSheet==nil else{return}
        guard let raw=DialPreferences.store.string(forKey:"channels"),raw != "[]",!raw.isEmpty else{
            guideWarning("Sync your YouTube channels before backing up the guide.")
            return
        }
        let panel=NSSavePanel()
        panel.allowedContentTypes=[.propertyList]
        panel.canCreateDirectories=true
        panel.nameFieldStringValue="Dial Guide "+Date.now.ISO8601Format().prefix(10)+".plist"
        panel.prompt="Back Up"
        panel.message="Save YouTube channel listings. Sign-ins, settings and other services are excluded."
        panel.beginSheetModal(for:window){[weak self] response in
            guard response == .OK,let url=panel.url,let self else{return}
            Task { @MainActor in
                do {
                    try await Task.detached(priority:.userInitiated){try DialPreferences.exportGuide(raw,to:url)}.value
                    _ = try? await self.guideView?.evaluateJavaScript("$('status').textContent='Guide backup saved.'")
                } catch {self.guideWarning("Could not back up the guide. "+error.localizedDescription)}
            }
        }
    }
    @objc func restoreGuideBackup(){
        guard let view=guideView,window.contentView===view,window.attachedSheet==nil else{return}
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.propertyList]
        panel.prompt="Restore Guide"
        panel.message="Choose a Dial guide backup or preferences file. Only YouTube channel listings will be restored to an empty guide."
        panel.beginSheetModal(for:window){[weak self,weak view] response in
            guard response == .OK,let url=panel.url,let self,let view else{return}
            Task { @MainActor in
                let raw:String
                do {
                    raw=try await Task.detached(priority:.userInitiated){try DialPreferences.guideBackup(url)}.value
                } catch {self.guideWarning("Choose a valid Dial backup with a saved YouTube guide.");return}
                view.callAsyncJavaScript("return !busy && !submitting && !saved.length",arguments:[:],in:nil,in:.page){result in
                    let prefs=DialPreferences.store
                    let existing=prefs.string(forKey:"channels") ?? "[]"
                    guard (try? result.get()) as? Bool == true,existing=="[]" else{
                        self.guideWarning("Wait for sync to finish. Restore is only available when the saved guide is empty.")
                        return
                    }
                    prefs.set(raw,forKey:"channels")
                    guard prefs.synchronize() else{self.guideWarning("macOS could not save the guide.");return}
                    view.callAsyncJavaScript("restore(JSON.parse(raw)); $('status').textContent='Guide restored from backup.'",arguments:["raw":raw],in:nil,in:.page,completionHandler:nil)
                }
            }
        }
    }
    private func guideWarning(_ message:String){
        let alert=NSAlert()
        alert.messageText=message
        alert.beginSheetModal(for:window)
    }
    private let twitchService=Twitch()
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{
        twitchService.deferQuitIfExchanging() ? .terminateLater : .terminateNow
    }
    func start(){
        let c = WKWebViewConfiguration()
        let account=Account()
        account.confirmRemoval={ [weak self] title in
            guard let self else{return false}
            return await self.confirmRemoval(title)
        }
        c.userContentController.addScriptMessageHandler(AdultListings(),contentWorld:.page,name:"adultListings")
        c.userContentController.addScriptMessageHandler(Rumble(),contentWorld:.page,name:"rumble")
        c.userContentController.addScriptMessageHandler(twitchService,contentWorld:.page,name:"twitch")
        c.userContentController.addScriptMessageHandler(IPTVHandler(),contentWorld:.page,name:"iptv")
        c.userContentController.addScriptMessageHandler(account,contentWorld:.page,name:"account")
        c.mediaTypesRequiringUserActionForPlayback = []
        observePlayback(c,twitch:true)
        c.userContentController.add(self,name:"lineup")
        let view = WKWebView(frame:.zero,configuration:c)
        guideView=view
        view.navigationDelegate = self
        view.uiDelegate = self
        window.title="Dial \(dialVersion)"
        window.contentView = view
        window.delegate=self
        window.backgroundColor = .black
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.onBack={ [weak self] in self?.handleBack() }
        gamepad.onBack=window.onBack
        escapeMonitor=NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.leftMouseDown]){[weak self] event in
            guard let self,self.window.isKeyWindow,self.window.attachedSheet==nil else{return event}
            if event.type == .leftMouseDown {
                if self.numberLabel != nil {self.clearNumber()}
                return event
            }
            if self.channelKey(event){return nil}
            guard event.keyCode==53 else{return event}
            if !event.isARepeat {self.handleBack()}
            return nil
        }
        window.minSize = NSSize(width:870,height:650)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named:.darkAqua)
        window.center()
        window.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.window.styleMask.contains(.fullScreen) else{return}
            self.window.toggleFullScreen(nil)
        }
        applyGuideSize()
        gamepad.start(view)
        guard let url=Bundle.main.url(forResource:"guide",withExtension:"html"),
              let html=try? String(contentsOf:url,encoding:.utf8) else{
            guideWarning("The guide could not be loaded. Please reinstall Dial.")
            return
        }
        view.loadHTMLString(html,baseURL:origin)
    }
    private func saveGuideMessage(_ s:String)->Bool {
        let d=DialPreferences.store
        if s.hasPrefix("live:"),s.utf8.count<1500000 {
            d.set(String(s.dropFirst(5)),forKey:"liveState")
            return true
        }
        if s.hasPrefix("prefs:"),s.utf8.count<500000 {
            d.set(String(s.dropFirst(6)),forKey:"guidePrefs")
            return true
        }
        if s.hasPrefix("stations:"),s.utf8.count<=500009 {
            d.set(String(s.dropFirst(9)),forKey:"stingrayDirectory")
            return true
        }
        if s.first == "[" && s.utf8.count < 15000000 {
            d.set(s,forKey:"channels")
            return true
        }
        return false
    }
    func userContentController(_ controller:WKUserContentController,didReceive m:WKScriptMessage){
        if m.name=="mediaState" {mediaState(m);return}
        guard m.frameInfo.isMainFrame,let host=m.webView,host===guideView else{return}
        // A network sync can finish while Discover or Xbox owns the window.
        // Keep saving its results, but route UI commands only from the visible guide.
        if let value=m.body as? String,saveGuideMessage(value){return}
        guard host===window.contentView else{return}
        if let data=m.body as? [String:Any]{watchMessage(data,host);return}
        guard let s=m.body as? String else{return}
        if s=="updates" {updater.checkForUpdates();return}
        if s=="typing" || s=="tuning" {
            typing=s=="typing"
            if typing {clearNumber()}
            return
        }
        if s=="xbox" {clearNumber();typing=false}
        if s.hasPrefix("size:"),let choice=GuideScale(rawValue:String(s.dropFirst(5))){
            guideSize=choice
            DialPreferences.store.set(choice.rawValue,forKey:"guideSize")
            applyGuideSize()
            return
        }
        if let page=TVPage(s) {clearNumber();typing=false;openTV(host,page:page);return}
        if s=="xbox" {openXbox(host);return}
        let d = DialPreferences.store
        if s.hasPrefix("channel:") {
            let id=String(s.dropFirst(8))
            if id.range(of:"^UC[A-Za-z0-9_-]{22}$",options:.regularExpression) != nil,
               let link=URL(string:"https://www.youtube.com/channel/"+id+"/videos") {
                NSWorkspace.shared.open(link)
            }
            return
        }
        if s == "watching" || s == "guide" {
            if cinema && s=="guide" {window.makeFirstResponder(host)}
            cinema = s == "watching"
            NSCursor.setHiddenUntilMouseMoves(cinema)
            return
        }
        if s.hasPrefix("last:") {
            let id=String(s.dropFirst(5))
            if id.isEmpty {d.removeObject(forKey:"lastChannel")}
            else if id.range(of:"^rb:/(c|user)/[A-Za-z0-9_.-]{1,180}$",options:.regularExpression) != nil || (id.hasPrefix("iptv:") && id.utf8.count<=4096) || id.range(of:"^dial-(new|news|blogs|gaming|film|auto|tech|hs|music|sports|docs|entertainment|travel|pets)$",options:.regularExpression) != nil || id.range(of:"^UC[A-Za-z0-9_-]{22}$",options:.regularExpression) != nil {
                d.set(id,forKey:"lastChannel")
            }
            return
        }
        if s == "read" {
            let raw = d.string(forKey:"channels") ?? "[]"
            let categories=Bundle.main.url(forResource:"categories",withExtension:"json").flatMap{try? String(contentsOf:$0,encoding:.utf8)} ?? "{}"
            let stations=d.string(forKey:"stingrayDirectory") ?? Bundle.main.url(forResource:"ca_stingray",withExtension:"m3u").flatMap{try? String(contentsOf:$0,encoding:.utf8)} ?? ""
            m.webView?.callAsyncJavaScript("boot(JSON.parse(raw),JSON.parse(prefs),JSON.parse(cache),lastID,guideSize,stations,JSON.parse(categories),version)",arguments:["version":dialVersion,"categories":categories,"stations":stations,"guideSize":guideSize.rawValue,"lastID":d.string(forKey:"lastChannel") ?? "","cache":d.string(forKey:"liveState") ?? "null","raw":raw,"prefs":d.string(forKey:"guidePrefs") ?? "{}"],in:nil,in:.page,completionHandler:nil)
        }
    }
    func webView(_ w:WKWebView,runOpenPanelWith parameters:WKOpenPanelParameters,initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping ([URL]?)->Void){
        guard frame.isMainFrame else {completionHandler(nil);return}
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.beginSheetModal(for:window){result in completionHandler(result == .OK ? panel.urls:nil)}
    }
    func webView(_ w:WKWebView,decidePolicyFor a:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void){
        if w===watchPage && rumblePlayer && a.targetFrame?.isMainFrame != false {
            guard let url=a.request.url,url.scheme=="https",url.host=="rumble.com",url.path.hasPrefix("/embed/") else{decisionHandler(.cancel);return}
        }
        if w===watchPage && adultPlayer && a.targetFrame?.isMainFrame != false {
            guard let url=a.request.url,TVPage.adult("").allows(url) else {decisionHandler(.cancel);return}
        }
        if w===watchPage,!adultPlayer,!rumblePlayer,a.targetFrame?.isMainFrame != false,
           YouTubeTV.isAccountPage(a.request.url) {
            clearNumber()
            if a.targetFrame == nil {
                decisionHandler(.cancel)
                w.load(a.request)
                return
            }
        }
        if w===watchPage {decisionHandler(a.request.url?.scheme=="https" ? .allow : .cancel);return}
        if a.targetFrame?.isMainFrame == false {decisionHandler(.allow);return}
        if let u = a.request.url, u == origin || u.absoluteString == "about:blank" {decisionHandler(.allow);return}
        if let u=a.request.url,let h=u.host,XboxSession.xboxSite(h)||XboxSession.loginSite(h){
            decisionHandler(.cancel)
            if XboxSession.xboxSite(h) && a.navigationType == .linkActivated {tuneXbox()}
            return
        }
        if let u = a.request.url,u.scheme == "https",a.navigationType == .linkActivated || a.targetFrame == nil {NSWorkspace.shared.open(u)}
        decisionHandler(.cancel)
    }
}
let dialVersion = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
let app = NSApplication.shared
if let url=Bundle.main.url(forResource:"Dial",withExtension:"icns"),let icon=NSImage(contentsOf:url){app.applicationIconImage=icon}
app.setActivationPolicy(.regular)
let host = Host()
app.delegate=host
let menu = NSMenu()
func addMenu(_ name:String,_ items:[(String,String,String)]){
    let m = NSMenu(title:name)
    menu.addItem(withTitle:name,action:nil,keyEquivalent:"").submenu = m
    for (title,selector,key) in items {m.addItem(withTitle:title,action:NSSelectorFromString(selector),keyEquivalent:key)}
}
addMenu("Dial",[("Quit Dial","terminate:","q")])
addMenu("Edit",[("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")])
addMenu("Window",[("Minimize","performMiniaturize:","m"),("Full Screen","toggleFullScreen:","f"),("Close","performClose:","w")])
menu.item(at:2)?.submenu?.addItem(withTitle:"Return to Guide",action:#selector(Host.backFromTV),keyEquivalent:"").target=host
menu.item(at:2)?.submenu?.addItem(withTitle:"YouTube TV Playback Resolution",action:#selector(Host.showTVResolution),keyEquivalent:"").target=host
let restoreItem=NSMenuItem(title:"Restore Guide from Backup…",action:#selector(Host.restoreGuideBackup),keyEquivalent:"i")
restoreItem.keyEquivalentModifierMask=[.command,.shift]
restoreItem.target=host
menu.item(at:0)?.submenu?.insertItem(restoreItem,at:0)
let backupItem=NSMenuItem(title:"Back Up Guide…",action:#selector(Host.backupGuide),keyEquivalent:"b")
backupItem.keyEquivalentModifierMask=[.command,.shift]
backupItem.target=host
menu.item(at:0)?.submenu?.insertItem(backupItem,at:0)
let xboxMenu=NSMenu(title:"Xbox")
menu.addItem(withTitle:"Xbox",action:nil,keyEquivalent:"").submenu=xboxMenu
xboxMenu.addItem(withTitle:"Xbox Remote Play · 02",action:#selector(Host.tuneXbox),keyEquivalent:"2").target=host
xboxMenu.addItem(withTitle:"Retry Remote Play",action:#selector(Host.retryXbox),keyEquivalent:"").target=host
xboxMenu.addItem(withTitle:"Return to Guide",action:#selector(Host.leaveXbox),keyEquivalent:"").target=host
xboxMenu.addItem(withTitle:"Forget Preferred Console",action:#selector(Host.forgetConsole),keyEquivalent:"").target=host
app.mainMenu = menu
final class DialUpdateDriver:SPUStandardUserDriver {
    private var approved=false
    private weak var prompt:NSAlert?
    private func present(_ title:String,_ message:String,install:Bool=false,reply:@escaping (Bool)->Void){
        super.dismissUpdateInstallation()
        let alert=NSAlert()
        alert.messageText=title
        alert.informativeText=message+(install ? "\n\nD-pad to choose   •   A to confirm   •   B for later":"\n\nPress A or B to close.")
        let primary=alert.addButton(withTitle:install ? "Install & Restart":"OK")
        let later=install ? alert.addButton(withTitle:"Remind Me Later"):nil
        alert.buttons.forEach{$0.controlSize = .large}
        later?.keyEquivalent="\u{1b}"
        prompt=alert
        let pad=host.gamepad
        var selected=later ?? primary
        func route(){
            pad.active=false
            pad.sheetInput={action in
                switch action {
                case "left","up":selected=later ?? primary
                case "right","down":selected=primary
                case "select":selected.performClick(nil);return
                case "back":(later ?? primary).performClick(nil);return
                default:return
                }
                alert.window.defaultButtonCell=selected.cell as? NSButtonCell
            }
        }
        func show(){
            guard self.prompt===alert else{return}
            if host.window.attachedSheet != nil {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.25){show()}
                return
            }
            route()
            alert.beginSheetModal(for:host.window){result in
                pad.sheetInput=nil
                pad.active=false
                guard self.prompt===alert else{return}
                self.prompt=nil
                reply(result == .alertFirstButtonReturn)
            }
            alert.window.defaultButtonCell=selected.cell as? NSButtonCell
        }
        show()
    }
    private func offer(_ title:String,reply:@escaping (SPUUserUpdateChoice)->Void){
        approved=false
        present(title,"Dial will restart after the update is installed.",install:true){install in
            self.approved=install
            reply(install ? .install:.dismiss)
        }
    }
    override func showUpdateFound(with appcastItem:SUAppcastItem,state:SPUUserUpdateState,reply:@escaping (SPUUserUpdateChoice)->Void){
        if appcastItem.isInformationOnlyUpdate {
            super.showUpdateFound(with:appcastItem,state:state,reply:reply)
            return
        }
        offer("Dial "+appcastItem.displayVersionString+" is available",reply:reply)
    }
    override func showUpdateNotFoundWithError(_ error:Error,acknowledgement:@escaping ()->Void){
        present("Dial is up to date",error.localizedDescription){_ in acknowledgement()}
    }
    override func showUpdaterError(_ error:Error,acknowledgement:@escaping ()->Void){
        present("Update failed",error.localizedDescription){_ in acknowledgement()}
    }
    override func showReady(toInstallAndRelaunch reply:@escaping (SPUUserUpdateChoice)->Void){
        if approved {approved=false;reply(.install)}
        else {offer("Dial is ready to update",reply:reply)}
    }
    override func dismissUpdateInstallation(){
        approved=false
        let sheet=prompt?.window
        prompt=nil
        if let sheet, sheet.sheetParent===host.window {host.window.endSheet(sheet)}
        super.dismissUpdateInstallation()
    }
}
let updateDriver=DialUpdateDriver(hostBundle:.main,delegate:nil)
let updater=SPUUpdater(hostBundle:.main,applicationBundle:.main,userDriver:updateDriver,delegate:nil)
let launchUpdater=NotificationCenter.default.addObserver(forName:NSApplication.didFinishLaunchingNotification,object:app,queue:.main){ _ in
    do {try updater.start()} catch {NSApp.presentError(error);return}
    if updater.automaticallyChecksForUpdates && !updater.sessionInProgress {
        updater.checkForUpdatesInBackground()
    }
}
let updateItem = NSMenuItem(title:"Check for Updates…",action:#selector(SPUUpdater.checkForUpdates),keyEquivalent:"")
updateItem.target = updater
menu.item(at:0)?.submenu?.insertItem(updateItem,at:0)
host.start()
let observer = NotificationCenter.default.addObserver(forName:NSWindow.willCloseNotification,object:host.window,queue:.main){_ in NSApp.terminate(nil)}
app.activate(ignoringOtherApps:true)
app.run()

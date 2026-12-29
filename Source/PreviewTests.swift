import Cocoa
import WebKit

// A local layout fixture for both sizes of the watch-page player.
let app = NSApplication.shared
let source = try String(contentsOfFile:"main.swift",encoding:.utf8)
let style = source.components(separatedBy:"private let watchStyle = \"\"\"")[1].components(separatedBy:"\"\"\"")[0].components(separatedBy:"`")[1]
let guide = try String(contentsOfFile:"../Dial.app/Contents/Resources/guide.html",encoding:.utf8)
let top = guide.components(separatedBy:"<dialog")[0]
precondition(!top.contains(">Watch TV</button>") && !top.contains(">Watch Later</button>") && top.contains(">Settings</button>"))
let sizes = [(608,342),(1512,982),(416,234)]
let config=WKWebViewConfiguration();config.websiteDataStore = .nonPersistent()
let web = WKWebView(frame:CGRect(x:0,y:0,width:608,height:342),configuration:config)
final class LayoutTest:NSObject,WKNavigationDelegate {
    var i=0
    func run(){
        let (w,h)=sizes[i]
        web.frame=CGRect(x:0,y:0,width:w,height:h)
        web.loadHTMLString("""
        <!DOCTYPE html><style>body{margin:0}#player-container-outer{transform:translateY(12px);contain:paint;width:75%;max-width:450px}#player-container-inner{padding-top:56.25%;height:0}
        \(style)</style><header style="height:55px"></header><ytd-watch-flexy><div id="player-container-outer"><div id="player-container-inner"><div id="movie_player"><div class="html5-video-container"><video class="html5-main-video" style="width:250px;height:140px;top:25px"></video></div></div></div></div></ytd-watch-flexy>
        """,baseURL:nil)
    }
    func webView(_ v:WKWebView,didFinish navigation:WKNavigation!){
        v.evaluateJavaScript("let r=document.querySelector('video').getBoundingClientRect();[r.x,r.y,r.width,r.height]"){value,error in
            let (w,h)=sizes[self.i]
            print("WebKit player bounds",value ?? "nil")
            guard value as? [Int] == [0,0,w,h] else {exit(1)}
            self.i+=1
            if self.i==sizes.count {print("PASS guide shortcuts, preview and fullscreen bounds");exit(0)}
            self.run()
        }
    }
}
let test=LayoutTest()
web.navigationDelegate=test
test.run()
DispatchQueue.main.asyncAfter(deadline:.now()+10){exit(2)}
app.run()

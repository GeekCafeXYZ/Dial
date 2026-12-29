import Foundation
@main struct XboxNavigationTests {
    @MainActor static func main(){
        precondition(XboxSession.permits(nil))
        precondition(XboxSession.permits(URL(string:"about:blank")))
        precondition(XboxSession.permits(URL(string:"https://login.live.com/")))
        precondition(!XboxSession.permits(URL(string:"xbox://launch")))
        precondition(XboxSession.loginSite("login.live.com"))
        precondition(!XboxSession.loginSite("login.live.com.example.com"))
        for path in ["/","/en-CA","/en-US/","/play","/en-ca/play/"] {
            precondition(XboxSession.home(URL(string:"https://www.xbox.com"+path)!))
        }
        for path in ["/en-CA/remoteplay","/play/consoles","/auth/callback","/play/games/x"] {
            precondition(!XboxSession.home(URL(string:"https://www.xbox.com"+path)!))
        }
        print("PASS blank popup, secure navigation, Microsoft host recognition and home redirect boundaries")
    }
}

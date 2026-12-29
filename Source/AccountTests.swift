import Foundation
@main struct Check {
 @MainActor static func main() throws {
    let flow=BrowserLogin()
    precondition(flow.callback("GET /?state=wrong&code=xyz HTTP/1.1")==nil)
    precondition(flow.callback("GET /?state=\(flow.state)&code=a%2Fb HTTP/1.1")?.last?.value=="a/b")
    precondition(flow.verifier.count==64)
    precondition(encoded(["key":"a+b=c&d"])=="key=a%2Bb%3Dc%26d")
    let fake=Data(#"{"installed":{"client_id":"example.apps.googleusercontent.com","client_secret":"fake"}}"#.utf8)
    let parsed=try Client.parse(fake)
    precondition(parsed.client_secret=="fake")
    precondition((try? Client.parse(Data("{}".utf8)))==nil)
    print("PASS callback state, code decoding, verifier, encoding and desktop JSON validation")
 }
}

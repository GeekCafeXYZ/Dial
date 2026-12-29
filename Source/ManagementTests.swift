#if MOCK_MANAGEMENT
import Foundation

final class SimulatedYouTube:URLProtocol {
    static var mismatched=false,expired=false,deletes=0,refreshes=0
    override class func canInit(with request:URLRequest)->Bool {true}
    override class func canonicalRequest(for request:URLRequest)->URLRequest {request}
    override func stopLoading(){}
    override func startLoading(){
        let url=request.url!
        var status=200
        let body:String
        if url.path=="/token" {
            Self.refreshes+=1
            body=Self.expired ? #"{"error":"invalid_grant"}"# : #"{"access_token":"mock-write","expires_in":3600}"#
        }else if request.httpMethod=="DELETE"{
            precondition(request.value(forHTTPHeaderField:"Authorization")=="Bearer mock-write")
            precondition(url.query=="id=sub1")
            Self.deletes+=1;status=204;body=""
        }else{
            precondition(url.path.hasSuffix("/subscriptions"))
            let mismatch=Self.mismatched && request.value(forHTTPHeaderField:"Authorization")=="Bearer mock-write"
            let id=mismatch ? "other":"sub1"
            body="{\"items\":[{\"id\":\"\(id)\",\"snippet\":{\"title\":\"Fixture\",\"resourceId\":{\"channelId\":\"UCabcdefghijklmnopqrstuv\"}}}]}"
        }
        client!.urlProtocol(self,didReceive:HTTPURLResponse(url:url,statusCode:status,httpVersion:nil,headerFields:nil)!,cacheStoragePolicy:.notAllowed)
        client!.urlProtocol(self,didLoad:Data(body.utf8))
        client!.urlProtocolDidFinishLoading(self)
    }
}
@main struct Check {
 @MainActor static func main() async throws {
    Vault.storage["client"]=Data(#"{"installed":{"client_id":"example.apps.googleusercontent.com","client_secret":"fake"}}"#.utf8)
    Vault.storage["refresh"]=Data("mock-read-refresh".utf8)
    let command=["op":"unsubscribe","channel":"UCabcdefghijklmnopqrstuv"]
    func reader()->Account {
        let a=Account();a.expiry = .distantFuture;a.token="mock-read";return a
    }
    let a=reader()
    var confirms=0
    a.confirmRemoval={name in precondition(name=="Fixture");confirms+=1;return confirms>1}
    do{_=try await a.handle(command);fatalError()}catch{}
    Vault.storage["subscriptionManagement"]=Data("mock-refresh".utf8)
    SimulatedYouTube.mismatched=true
    do{_=try await a.handle(command);fatalError()}catch{}
    precondition(confirms==0)
    SimulatedYouTube.mismatched=false
    let cancelled=try await a.handle(command)
    precondition(cancelled as? Bool==false && SimulatedYouTube.deletes==0)
    for _ in 1...2 {let ok=try await a.handle(command);precondition(ok as? Bool==true)}
    precondition(SimulatedYouTube.deletes==2 && SimulatedYouTube.refreshes==1)
    let b=reader();b.confirmRemoval={_ in fatalError()}
    SimulatedYouTube.expired=true
    do{_=try await b.handle(command);fatalError()}catch{}
    precondition(Vault.storage["subscriptionManagement"]==nil && Vault.storage["refresh"] != nil)
    SimulatedYouTube.expired=false
    let fresh=Account()
    let calls=SimulatedYouTube.refreshes
    @MainActor @Sendable func request() async throws {
        _=try await fresh.handle(["op":"api","route":"subscriptions","params":["part":"id"]])
    }
    async let first:Void=request()
    async let second:Void=request()
    async let third:Void=request()
    _=try await (first,second,third)
    precondition(SimulatedYouTube.refreshes==calls+1)
    print("PASS concurrent requests share one refresh")
    print("PASS simulated API: setup required, account mismatch, cancel, two confirmed deletes, token reuse and independent expiry")
 }
}
#endif

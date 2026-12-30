#if MOCK_MANAGEMENT
import Foundation
typealias SimulatedYouTube = FakeTwitch
final class FakeTwitch:URLProtocol {
    static var polls=0,denyListing=false,expire=false,followsOnly=false
    override class func canInit(with request:URLRequest)->Bool {true}
    override class func canonicalRequest(for request:URLRequest)->URLRequest {request}
    override func stopLoading(){}
    override func startLoading(){
        let url=request.url!
        var status=200
        var obj:[String:Any]=[:]
        func row(_ id:String)->[String:Any]{["id":id,"user_id":id,"user_login":"test"+id,"type":"live"]}
        switch url.path {
        case "/oauth2/device": obj=["user_code":"EXAMPLE","device_code":"test-only","expires_in":900,"interval":5]
        case "/oauth2/token":
            Self.expire=false
            Self.polls+=1
            if Self.polls==6 {status=400}
            else if Self.polls==7 {status=400;obj=["error_description":"missing client secret"]}
            else if Self.polls>7 {status=400;obj=["message":"Invalid refresh token"]}
            else if Self.polls==5 {status=403}
            else if Self.polls==1 {status=400;obj=["message":"authorization_pending"]}
            else {obj=["access_token":"access"+String(Self.polls),"refresh_token":"refresh"+String(Self.polls)]}
        case "/oauth2/validate":
            if Self.expire || Self.polls>4 || request.value(forHTTPHeaderField:"Authorization")=="Bearer access2"{status=401}
            else{obj=["user_id":"42","client_id":"exampleclient","scopes":Self.followsOnly ? ["user:read:follows"] : ["user:read:follows","user:read:subscriptions"]]}
        case "/helix/streams/followed":
            if Self.denyListing {Self.denyListing=false;status=401;break}
            precondition(request.value(forHTTPHeaderField:"Client-Id")=="exampleclient")
            precondition(request.value(forHTTPHeaderField:"Authorization")=="Bearer access"+String(Self.polls))
            if url.query!.contains("after=next"){obj=["data":[row("2"),row("1")]]}
            else{obj=["data":[row("1")],"pagination":["cursor":"next"]]}
        case "/helix/users":
            let query=URLComponents(url:url,resolvingAgainstBaseURL:false)!.queryItems!
            precondition(query.allSatisfy{$0.name=="login"})
            if query.count==2 {
                precondition(query.map{$0.value!}==["test1","test2"])
                obj=["data":[["login":"test2","profile_image_url":"https://example.org/b.png"],["login":"test1","profile_image_url":"https://example.org/a.png"]]]
            } else {
                precondition(query.first?.value=="test3")
                status=503
            }
        case "/helix/streams":obj=["data":[row("3")]]
        case "/helix/subscriptions/user":
            if url.query!.contains("broadcaster_id=2"){status=404}else{obj=["data":[["tier":"1000"]]]}
        default:fatalError("Unexpected request")
        }
        client!.urlProtocol(self,didReceive:HTTPURLResponse(url:url,statusCode:status,httpVersion:nil,headerFields:nil)!,cacheStoragePolicy:.notAllowed)
        client!.urlProtocol(self,didLoad:try! JSONSerialization.data(withJSONObject:obj))
        client!.urlProtocolDidFinishLoading(self)
    }
}
@main struct TwitchCheck {
 @MainActor static func main() async throws {
    let config=URLSessionConfiguration.ephemeral
    config.protocolClasses=[FakeTwitch.self]
    let twitch=Twitch(session:URLSession(configuration:config))
    let start=try await twitch.handle(["op":"start","client":"exampleclient"])
    precondition(start["code"] as? String=="EXAMPLE" && start["device_code"]==nil)
    let pending=try await twitch.handle(["op":"poll"])
    precondition(pending["connected"]==nil)
    Vault.failNextWrite=true
    let success=try await twitch.handle(["op":"poll"])
    precondition(success["connected"] as? Bool==true)
    let lockPath=FileManager.default.temporaryDirectory.appendingPathComponent("ca.dforward.dial.twitch.lock").path
    let lock=open(lockPath,O_RDWR | O_NOFOLLOW)
    precondition(lock>=0 && flock(lock,LOCK_EX | LOCK_NB)==0)
    do { _=try await twitch.handle(["op":"live"]);preconditionFailure() }
    catch {precondition(String(describing:error).contains("another window"))}
    close(lock)
    precondition(FakeTwitch.polls==2)
    Vault.failNextWrite=true
    let streams=try await twitch.handle(["op":"live"])
    precondition(FakeTwitch.polls==3)
    let restarted=Twitch(session:URLSession(configuration:config))
    _=try await restarted.handle(["op":"live"])
    precondition(FakeTwitch.polls==3)
    precondition((streams["streams"] as! [Twitch.JSON]).count==2)
    let rows=streams["streams"] as! [Twitch.JSON]
    precondition(rows.compactMap{$0["icon"] as? String}==["https://example.org/a.png","https://example.org/b.png"])
    FakeTwitch.followsOnly=true
    let follows=try await restarted.handle(["op":"live"])
    precondition((follows["streams"] as? [Twitch.JSON])?.count==2)
    let needsPaid=try await restarted.handle(["op":"live","paid":true])
    precondition(needsPaid["permission"] as? Bool==true && FakeTwitch.polls==3)
    FakeTwitch.followsOnly=false
    let filtered=try await twitch.handle(["op":"live","paid":true,"extra":"test3"])
    let names=(filtered["streams"] as! [Twitch.JSON]).compactMap{$0["login"] as? String}
    let paid=filtered["streams"] as! [Twitch.JSON]
    precondition(paid[0]["icon"] as? String=="https://example.org/a.png" && paid[1]["icon"]==nil)
    precondition(names==["test1","test3"] && FakeTwitch.polls==3)
    FakeTwitch.denyListing=true
    _=try await twitch.handle(["op":"live","paid":true,"extra":"test3"])
    precondition(FakeTwitch.polls==3)
    FakeTwitch.expire=true
    _=try await twitch.handle(["op":"live","paid":true,"extra":"test3"])
    precondition(FakeTwitch.polls==4)
    FakeTwitch.expire=true
    do { _=try await twitch.handle(["op":"live"]);preconditionFailure() }
    catch {precondition(String(describing:error).contains("retry automatically"))}
    precondition(FakeTwitch.polls==5)
    do { _=try await twitch.handle(["op":"live"]);preconditionFailure() }
    catch {precondition(String(describing:error).contains("retry automatically"))}
    let configError=try await twitch.handle(["op":"live"])
    precondition(configError["reconnect"] as? Bool==true && configError["clientIssue"] as? Bool==true)
    let expired=try await twitch.handle(["op":"live"])
    precondition(expired["reconnect"] as? Bool==true)
    let rejectedCount=FakeTwitch.polls
    let repeated=try await twitch.handle(["op":"live"])
    precondition(repeated["reconnect"] as? Bool==true && FakeTwitch.polls==rejectedCount)
    // Simulate the Keychain receiving a working pair from a different window.
    FakeTwitch.polls=3
    Vault.storage["twitch.device.v1"]=try JSONEncoder().encode(["access":"access3","refresh":"refresh3","client":"exampleclient"])
    let recovered=try await twitch.handle(["op":"live","paid":true])
    precondition(recovered["streams"] != nil && FakeTwitch.polls==3)
    precondition(!twitch.deferQuitIfExchanging())
    _=try await twitch.handle(["op":"cancel"])
    let retained=try await twitch.handle(["op":"status"])
    precondition(retained["client"] as? String=="exampleclient" && retained["paid"] as? Bool==true)
    _=try await twitch.handle(["op":"disconnect"])
    precondition(Vault.storage.isEmpty)
    print("PASS simulated Twitch authorization, expiry, refresh, pagination, deduplication, paid checks, extra subscriptions, profile photo batching, cache, failure fallback and disconnect")
 }
}
#endif

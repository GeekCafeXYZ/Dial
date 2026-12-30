import Cocoa
import WebKit

// The guide receives stream metadata only. Device and OAuth tokens stay native.
@MainActor final class Twitch: NSObject, WKScriptMessageHandlerWithReply {
    typealias JSON = [String:Any]
    private let vaultKey = "twitch.device.v1"
    private let scopes = "user:read:follows user:read:subscriptions"
    private let auth = "https://id.twitch.tv/oauth2/"
    private let api = "https://api.twitch.tv/helix/"
    private var pending: (client:String,code:String,until:Date)?
    private var busy = false
    private var exchanging = false
    private var quitRequested = false
    private var declined:Login?
    // A normal quit or updater restart must not discard a newly rotated pair.
    func deferQuitIfExchanging() -> Bool {
        if exchanging {quitRequested=true}
        return exchanging
    }
    private func finishExchange(){
        exchanging=false
        if quitRequested {
            quitRequested=false
            NSApp.reply(toApplicationShouldTerminate:true)
        }
    }
    private var photos = [String:(url:String,expires:Date)]()
    private var session:URLSession
    init(session:URLSession = .shared){self.session=session}
    private struct Login:Codable,Equatable {
        var client:String, access:String, refresh:String
    }
    // A rotated device refresh token is single use. Retry a failed Keychain write
    // before sending another request, unless another copy changed the login.
    private var unsaved:(previous:Login?,next:Login)?
    private func login(fresh:Bool=false) async throws -> Login? {
        if let change=unsaved {
            let bytes=try await Vault.get(vaultKey,fresh:true)
            let current=try bytes.map{try JSONDecoder().decode(Login.self,from:$0)}
            if current==change.previous {
                try await Vault.put(vaultKey,JSONEncoder().encode(change.next))
                unsaved=nil
                return change.next
            }
            unsaved=nil
            return current
        }
        guard let data=try await Vault.get(vaultKey,fresh:fresh) else{return nil}
        return try JSONDecoder().decode(Login.self,from:data)
    }
    private func save(_ response:JSON,client:String,previous:Login?) async throws -> Login {
        guard let a=response["access_token"] as? String,let r=response["refresh_token"] as? String,!a.isEmpty,!r.isEmpty else{throw Problem("Reconnect Twitch to continue.")}
        let tokens=Login(client:client,access:a,refresh:r)
        unsaved=(previous,tokens)
        do {
            try await Vault.put(vaultKey,JSONEncoder().encode(tokens))
            unsaved=nil
        } catch {
            // Reread the shared record before retrying. Never submit the old
            // token again after a successful exchange, even on first sign-in.
            guard let restored=try await login(fresh:true) else{throw error}
            return restored
        }
        return tokens
    }
    private struct HTTP:Error {let code:Int;let stage:String;let message:String}
    private func request(_ url:String,_ params:[String:String]=[:],_ token:Login?=nil,post:Bool=false,logins:[String]=[]) async throws -> JSON {
        let loginKey=url==api+"users" ? "login" : "user_login"
        let form=([encoded(params)]+logins.map{encoded([loginKey:$0])}).filter{!$0.isEmpty}.joined(separator:"&")
        var req=URLRequest(url:URL(string:url+(post || form.isEmpty ? "" : "?"+form))!,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:18)
        if post {
            req.httpMethod="POST";req.httpBody=Data(form.utf8)
            req.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type")
        }
        if let t=token {
            req.setValue("Bearer "+t.access,forHTTPHeaderField:"Authorization")
            req.setValue(t.client,forHTTPHeaderField:"Client-Id")
        }
        let (data,resp)=try await session.data(for:req)
        let status=(resp as? HTTPURLResponse)?.statusCode ?? 0
        let obj=(try? JSONSerialization.jsonObject(with:data)) as? JSON
        guard status==200 else {throw HTTP(code:status,stage:URL(string:url)!.lastPathComponent,message:(obj?["message"] ?? obj?["error_description"] ?? obj?["error"]) as? String ?? "")}
        guard let obj else {throw Problem("Unexpected Twitch response. Try again.")}
        return obj
    }
    private func validate(_ token:Login) async throws -> JSON {
        let info=try await request(auth+"validate",[:],token)
        guard let granted=info["scopes"] as? [String],info["client_id"] is String else{
            throw Problem("Incomplete Twitch validation. Dial will retry automatically.")
        }
        guard info["client_id"] as? String == token.client,granted.contains("user:read:follows") else{throw Problem("Reconnect Twitch and approve access to followed channels.")}
        return info
    }
    // Keep the fresh Keychain read, single-use exchange and durable write together
    // even when two installed copies are running. The file contains no credentials.
    private func renewalLock() throws -> Int32 {
        let path=FileManager.default.temporaryDirectory.appendingPathComponent("ca.dforward.dial.twitch.lock").path
        let fd=open(path,O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW,0o600)
        guard fd>=0 else{throw Problem("Unable to start Twitch renewal. Dial will retry automatically.")}
        guard flock(fd,LOCK_EX | LOCK_NB)==0 else{
            close(fd)
            throw Problem("Twitch is updating in another window. Dial will retry automatically.")
        }
        return fd
    }
    private func live(_ input:JSON) async throws -> JSON {
        guard let token=try await login(fresh:declined != nil) else{throw Problem("Connect your Twitch account.")}
        do {
            let result=try await listings(input,token)
            declined=nil
            return result
        }
        catch let error as HTTP where error.code==401 {
            // A single Helix endpoint can reject a request with a valid session.
            if error.stage != "validate" {
                do {
                    _=try await validate(token)
                    return try await listings(input,token)
                } catch let check as HTTP where check.code==401 && check.stage=="validate" {}
            }
            let fd=try renewalLock()
            // Recheck the shared item before consuming a one-time token.
            var latest:Login
            do {
                defer {close(fd)}
                guard let saved=try await login(fresh:true) else{throw Problem("Connect your Twitch account.")}
                latest=saved
                if latest==token {
                    if declined==token {return ["reconnect":true,"clientIssue":false]}
                    exchanging=true
                    defer {finishExchange()}
                    let response:JSON
                    do {
                        response=try await request(auth+"token",["client_id":token.client,"grant_type":"refresh_token","refresh_token":token.refresh],post:true)
                    } catch let failure as HTTP where [400,401].contains(failure.code) {
                        // Another copy can rotate the single-use token while this request is in flight.
                        if let newer=try await login(fresh:true),newer != token {
                            return try await listings(input,newer)
                        }
                        let reason=failure.message.lowercased()
                        let clientIssue=reason.contains("client secret") || reason.contains("invalid client") || reason.contains("invalid_client")
                        guard clientIssue || reason.contains("invalid refresh token") || reason.contains("invalid_grant") || reason.contains("revoked") else {throw failure}
                        if !clientIssue {declined=token}
                        return ["reconnect":true,"clientIssue":clientIssue]
                    }
                    latest=try await save(response,client:token.client,previous:token)
                }
            }
            declined=nil
            return try await listings(input,latest)
        }
    }
    private func listings(_ input:JSON,_ token:Login) async throws -> JSON {
        let info=try await validate(token)
        guard let id=info["user_id"] as? String else{throw Problem("Reconnect Twitch.")}
        let paid=input["paid"] as? Bool == true
        if paid && !(info["scopes"] as? [String] ?? []).contains("user:read:subscriptions"){
            return ["reconnect":true,"permission":true]
        }
        let names=Set((input["extra"] as? String ?? "").lowercased().split(whereSeparator:{$0.isWhitespace || $0==","}).map{String($0).trimmingCharacters(in:CharacterSet(charactersIn:"@"))})
        guard names.count<=20,names.allSatisfy({$0.range(of:"^[a-z0-9_]{1,25}$",options:.regularExpression) != nil}) else{throw Problem("Enter up to 20 Twitch usernames separated by commas.")}
        var results=[JSON](),seen=Set<String>()
        func append(_ page:JSON,check:Bool) async throws {
            guard let streams=page["data"] as? [JSON] else{throw Problem("Missing Twitch stream list.")}
            for item in streams {
                guard item["type"] as? String=="live",let uid=item["user_id"] as? String,
                      let name=item["user_login"] as? String,name.range(of:"^[a-zA-Z0-9_]{1,25}$",options:.regularExpression) != nil,
                      let stream=item["id"] as? String,seen.insert(uid).inserted else{continue}
                if check {
                    do { _=try await request(api+"subscriptions/user",["user_id":id,"broadcaster_id":uid],token) }
                    catch let e as HTTP where e.code==404 {continue}
                }
                results.append(["login":name,"name":item["user_name"] as? String ?? name,"title":item["title"] as? String ?? name,"game":item["game_name"] as? String ?? "","started":item["started_at"] as? String ?? "","id":stream])
                if results.count>=97 {break}
            }
        }
        var params=["user_id":id,"first":"100"],cursors=Set<String>()
        repeat {
            let page:JSON
            do {page=try await request(api+"streams/followed",params,token)}
            catch let error as HTTP where error.code==400 && params["after"] != nil {break}
            try await append(page,check:paid)
            guard results.count<97,(page["data"] as? [JSON])?.isEmpty==false,let next=(page["pagination"] as? JSON)?["cursor"] as? String,!next.isEmpty,cursors.insert(next).inserted else{break}
            params["after"]=next
        } while true
        // Twitch checks paid status by broadcaster. Include gifted or paid subs outside follows.
        var warning=""
        if !names.isEmpty && results.count<97 {
            do {
                let page=try await request(api+"streams",[:],token,logins:names.sorted())
                try await append(page,check:true)
            } catch let error as HTTP where error.code==400 {
                warning=" · Check additional Twitch usernames"
            }
        }
        // The live list is capped at 97, within the 100-login limit of Get Users.
        let namesOnAir=results.compactMap{($0["login"] as? String)?.lowercased()}
        let missing=namesOnAir.filter{(photos[$0]?.expires ?? .distantPast) <= Date()}
        if !missing.isEmpty,
           let profiles=try? await request(api+"users",[:],token,logins:missing),
           let users=profiles["data"] as? [JSON] {
            for user in users {
                guard let login=user["login"] as? String,let image=user["profile_image_url"] as? String,
                      let url=URL(string:image),url.scheme=="https",url.host != nil else{continue}
                photos[login.lowercased()]=(image,Date().addingTimeInterval(3600))
            }
        }
        for i in results.indices {
            if let name=results[i]["login"] as? String,let photo=photos[name.lowercased()] {
                results[i]["icon"]=photo.url
            }
        }
        DialPreferences.store.set(paid,forKey:"twitchPaid")
        DialPreferences.store.set(names.sorted().joined(separator:", "),forKey:"twitchExtra")
        return ["streams":results,"warning":warning,"name":info["login"] as? String ?? "Twitch"]
    }
    func handle(_ input:JSON) async throws -> JSON {
        guard !busy else{throw Problem("Twitch is busy. Please retry.")}
        busy=true;defer{busy=false}
        let defaults=DialPreferences.store
        do {
            switch input["op"] as? String {
            case "status":
                let t=try await login()
                return ["connected":t != nil,"client":t?.client ?? defaults.string(forKey:"twitchClient") ?? "","paid":defaults.bool(forKey:"twitchPaid"),"extra":defaults.string(forKey:"twitchExtra") ?? ""]
            case "start":
                guard let client=input["client"] as? String,client.range(of:"^[a-zA-Z0-9]{10,64}$",options:.regularExpression) != nil else{throw Problem("Enter your public Twitch Client ID.")}
                let obj=try await request(auth+"device",["client_id":client,"scopes":scopes],post:true)
                guard let code=obj["device_code"] as? String,let display=obj["user_code"] as? String,let seconds=obj["expires_in"] as? Int else{throw Problem("Could not start Twitch sign-in.")}
                pending=(client,code,Date().addingTimeInterval(Double(seconds)))
                defaults.set(client,forKey:"twitchClient")
                return ["code":display,"interval":max(5,obj["interval"] as? Int ?? 5)]
            case "poll":
                guard let p=pending,p.until>Date() else{throw Problem("Twitch code expired. Connect again.")}
                do {
                    let fd=try renewalLock()
                    defer {close(fd)}
                    let previous=try await login(fresh:true)
                    exchanging=true
                    defer {finishExchange()}
                    let response=try await request(auth+"token",["client_id":p.client,"device_code":p.code,"scopes":scopes,"grant_type":"urn:ietf:params:oauth:grant-type:device_code"],post:true)
                    _=try await save(response,client:p.client,previous:previous)
                    declined=nil;pending=nil
                    return ["connected":true]
                } catch let e as HTTP where e.message=="authorization_pending" || e.message=="slow_down" {
                    return ["slow":e.message=="slow_down"]
                }
            case "live":return try await live(input)
            case "cancel":
                pending=nil
                return [:]
            case "disconnect":
                let fd=try renewalLock()
                defer {close(fd)}
                try await Vault.put(vaultKey,nil);unsaved=nil;declined=nil;pending=nil;photos.removeAll()
                defaults.removeObject(forKey:"twitchExtra");defaults.removeObject(forKey:"twitchPaid")
                return [:]
            default:throw Problem("Unknown Twitch action.")
            }
        } catch let e as HTTP {
            if input["op"] as? String=="live",e.stage=="token" {
                throw Problem("Twitch renewal failed (HTTP \(e.code)). Dial will retry automatically.")
            }
            if e.code==429 {throw Problem("Twitch rate limit reached. Try again later.")}
            if e.code==401 || e.code==403 {throw Problem("Twitch authorization failed. Check the public Client ID or reconnect.")}
            if e.message.lowercased().contains("invalid refresh token") {
                throw Problem("Twitch sign-in expired. Disconnect and connect Twitch again.")
            }
            throw Problem("Twitch \(e.stage) returned HTTP \(e.code). Check your public Client ID or reconnect.")
        }
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping (Any?,String?)->Void){
        guard message.frameInfo.isMainFrame,message.frameInfo.securityOrigin.host=="ca.dforward.dial",let input=message.body as? JSON else{replyHandler(nil,"Unexpected source");return}
        Task {do{replyHandler(try await handle(input),nil)}catch{replyHandler(nil,error.localizedDescription)}}
    }
}

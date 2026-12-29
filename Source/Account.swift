import Cocoa
import CryptoKit
import Network
import WebKit
import UniformTypeIdentifiers

struct Problem:LocalizedError {
    let message:String
    init(_ s:String){message=s}
    var errorDescription:String?{message}
}
struct Client:Codable {
    let client_id:String
    let client_secret:String
    struct Download:Decodable {let installed:Client}
    static func parse(_ data:Data)throws->Client {
        guard let c=try? JSONDecoder().decode(Download.self,from:data).installed,
              c.client_id.hasSuffix(".apps.googleusercontent.com"), !c.client_secret.isEmpty else {
            throw Problem("Select the Desktop app OAuth JSON downloaded from Google Cloud.")
        }
        return c
    }
}
// Only ordinary startup credentials share an item. Write access stays independent.
final class StartupVault {
    typealias Record = [String:Data]
    static let key = "startup.v1"
    private let read:(String)throws->Data?
    private let write:(String,Data?)throws->Void
    private var cached:Record?
    init(read:@escaping(String)throws->Data?,write:@escaping(String,Data?)throws->Void){
        self.read=read;self.write=write
    }
    private func load()throws->Record {
        if let cached {return cached}
        let record:Record
        if let bytes=try read(Self.key){
            record=try JSONDecoder().decode(Record.self,from:bytes)
        }else{record=[:]}
        cached=record
        return record
    }
    private func store(_ record:Record)throws{
        // Multiple development builds may exist. Reject stale writes.
        if let previous=cached {
            cached=nil
            guard try load()==previous else{
                throw Problem("Another Dial window changed the saved login. Reopen Dial before continuing.")
            }
        }
        let bytes=try JSONEncoder().encode(record)
        try write(Self.key,record.isEmpty ? nil : bytes)
        cached=record
    }
    func invalidate(){cached=nil}
    func get(_ name:String)throws->Data? {
        var record=try load()
        if let value=record[name]{return value}
        guard let legacy=try read(name) else{return nil}
        // Migrate on first use only, never remove a legacy item on a failed copy.
        record[name]=legacy
        try store(record)
        cached=nil
        guard try load()==record else{
            cached=nil
            throw Problem("Could not verify the new Dial Keychain item.")
        }
        try write(name,nil)
        return legacy
    }
    func put(_ name:String,_ data:Data?)throws{
        var record=try load()
        // A failed legacy cleanup must never restore a disconnected account.
        if data==nil {try write(name,nil)}
        if record[name]==data{return}
        record[name]=data
        try store(record)
    }
}
#if MOCK_MANAGEMENT
enum Vault {
    static func contains(_ name:String)async throws->Bool {storage[name] != nil}
    static var storage:[String:Data]=[:]
    static func get(_ name:String,fresh:Bool=false)async throws->Data? {storage[name]}
    static var failNextWrite=false
    static func put(_ name:String,_ value:Data?)async throws {
        if failNextWrite {failNextWrite=false;throw Problem("Simulated Keychain failure")}
        storage[name]=value
    }
}
#else
@globalActor actor KeychainWorker {
    static let shared=KeychainWorker()
}
@KeychainWorker enum Vault {
    private static let startup=StartupVault(read:read,write:write)
    private static let routine:Set<String>=["client","refresh","twitch.device.v1"]
    static func get(_ name:String,fresh:Bool=false)throws->Data? {
        if fresh {startup.invalidate()}
        return try routine.contains(name) ? startup.get(name) : read(name)
    }
    static func put(_ name:String,_ data:Data?)throws{
        if routine.contains(name){try startup.put(name,data)}else{try write(name,data)}
    }
    static func contains(_ name:String)throws->Bool {
        // Ask for attributes only, never the subscription management token.
        var q=query(name);q[kSecReturnAttributes as String]=true
        var result:CFTypeRef?
        let rc=SecItemCopyMatching(q as CFDictionary,&result)
        if rc==errSecItemNotFound{return false}
        guard rc==errSecSuccess else{throw Problem("Could not check Dial’s Keychain item.")}
        return true
    }
    static func query(_ name:String)->[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"ca.dforward.dial.youtube",kSecAttrAccount as String:name]
    }
    private static var retryAfter:[String:Date]=[:]
    private static func read(_ name:String)throws->Data? {
        if let until=retryAfter[name],until>Date(){throw Problem("Keychain access declined. Retry in a minute.")}
        var q=query(name);q[kSecReturnData as String]=true
        var result:CFTypeRef?
        let rc=SecItemCopyMatching(q as CFDictionary,&result)
        if rc == errSecItemNotFound {return nil}
        if rc == errSecAuthFailed || rc == errSecUserCanceled {retryAfter[name]=Date().addingTimeInterval(60)}
        guard rc == errSecSuccess else{throw Problem("Could not read Dial’s Keychain item.")}
        return result as? Data
    }
    private static func write(_ name:String,_ data:Data?)throws {
        var q=query(name)
        let rc:OSStatus
        if let data=data {
            let values=[kSecValueData as String:data]
            let update=SecItemUpdate(q as CFDictionary,values as CFDictionary)
            if update == errSecItemNotFound {
                q[kSecValueData as String]=data
                q[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                rc=SecItemAdd(q as CFDictionary,nil)
            } else {rc=update}
        }else{rc=SecItemDelete(q as CFDictionary)}
        guard rc == errSecSuccess || (data==nil && rc == errSecItemNotFound) else{throw Problem("Could not update Keychain.")}
    }
}
#endif
func base64url(_ d:Data)->String {
    d.base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")
}
func encoded(_ params:[String:String])->String {
    let allowed=CharacterSet.alphanumerics.union(CharacterSet(charactersIn:"-._~"))
    return params.map{$0.key+"="+$0.value.addingPercentEncoding(withAllowedCharacters:allowed)!}.joined(separator:"&")
}
@MainActor final class BrowserLogin {
    let state=UUID().uuidString
    let verifier=base64url(Data((0..<48).map{_ in UInt8.random(in:0...255)}))
    var redirect=""
    var listener:NWListener?
    var pending:CheckedContinuation<String,Error>?
    func finish(_ result:Result<String,Error>){
        listener?.cancel();listener=nil
        pending?.resume(with:result);pending=nil
    }
    func callback(_ line:String)->[URLQueryItem]? {
        let fields=line.split(separator:" ")
        guard fields.count>=3,fields[0]=="GET",fields[1].hasPrefix("/?"),
              let items=URLComponents(string:String(fields[1]))?.queryItems,
              items.first(where:{$0.name=="state"})?.value == state else{return nil}
        return items
    }
    func accept(_ c:NWConnection,_ partial:Data=Data()){
        c.receive(minimumIncompleteLength:1,maximumLength:8192){[weak self] data,_,done,error in MainActor.assumeIsolated {
            guard let self,let data,error==nil,partial.count+data.count<=16384 else{c.cancel();return}
            let all=partial+data
            let text=String(decoding:all,as:UTF8.self)
            if !text.contains("\r\n") && !done {self.accept(c,all);return}
            guard let items=self.callback(text.components(separatedBy:"\r\n")[0]) else{c.cancel();return}
            let code=items.first(where:{$0.name=="code"})?.value
            let msg="HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nCache-Control: no-store\r\nConnection: close\r\n\r\nReturn to Dial. You may close this tab."
            c.send(content:Data(msg.utf8),completion:.contentProcessed{_ in c.cancel()})
            NSApp.activate(ignoringOtherApps:true)
            if let code {self.finish(.success(code))}else{self.finish(.failure(Problem("Google access was declined.")))}
        }}
    }
    func run(_ id:String,write:Bool=false)async throws->String {
        let params=NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:.any)
        let l=try NWListener(using:params)
        listener=l
        return try await withCheckedThrowingContinuation{cont in
            pending=cont
            l.newConnectionHandler={ [weak self] c in MainActor.assumeIsolated {
                c.start(queue:.main);self?.accept(c)
                DispatchQueue.main.asyncAfter(deadline:.now()+10){c.cancel()}
            }}
            l.stateUpdateHandler={ [weak self] event in MainActor.assumeIsolated {
                guard let self, self.pending != nil else{return}
                switch event {
                case .ready:
                    guard let port=self.listener?.port else{self.finish(.failure(Problem("Missing login port.")));return}
                    self.redirect="http://127.0.0.1:\(port.rawValue)/"
                    let query=encoded(["client_id":id,"redirect_uri":self.redirect,"response_type":"code","scope":write ? "https://www.googleapis.com/auth/youtube.force-ssl" : "https://www.googleapis.com/auth/youtube.readonly","state":self.state,"code_challenge":base64url(Data(SHA256.hash(data:Data(self.verifier.utf8)))),"code_challenge_method":"S256","access_type":"offline","prompt":"select_account consent"])
                    if !NSWorkspace.shared.open(URL(string:"https://accounts.google.com/o/oauth2/v2/auth?"+query)!) {self.finish(.failure(Problem("Could not open browser.")))}
                case .failed(let e):self.finish(.failure(e))
                default:break
                }
            }}
            l.start(queue:.main)
            DispatchQueue.main.asyncAfter(deadline:.now()+300){[weak self] in self?.finish(.failure(Problem("Sign-in timed out. Try again.")))}
        }
    }
}

@MainActor final class Account:NSObject,WKScriptMessageHandlerWithReply {
    var token=""
    var expiry=Date.distantPast
    var login:BrowserLogin?
    #if MOCK_MANAGEMENT
    var session:URLSession={
        let c=URLSessionConfiguration.ephemeral
        c.protocolClasses=[SimulatedYouTube.self]
        return URLSession(configuration:c)
    }()
    #else
    var session=URLSession(configuration:.ephemeral)
    #endif
    func client()async throws->Client? {
        if let url=Bundle.main.url(forResource:"DesktopClient",withExtension:"json"){return try Client.parse(Data(contentsOf:url))}
        guard let data=try await Vault.get("client") else{return nil}
        return try Client.parse(data)
    }
    func exchange(_ client:Client,_ fields:[String:String],temporary:Bool=false) async throws {
        var params=fields
        params["client_id"]=client.client_id;params["client_secret"]=client.client_secret
        var req=URLRequest(url:URL(string:"https://oauth2.googleapis.com/token")!)
        req.httpMethod="POST";req.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type")
        req.httpBody=Data(encoded(params).utf8)
        let (data,_)=try await session.data(for:req)
        try Task.checkCancellation()
        let j=try JSONSerialization.jsonObject(with:data) as? [String:Any]
        guard let access=j?["access_token"] as? String else{
            if j?["error"] as? String=="invalid_grant" && fields["refresh_token"] != nil {try await Vault.put(refreshKey,nil);if refreshKey==managementKey {throw Problem("Permission expired. Enable in-app unsubscribe again in Settings.")}}
            throw Problem("Google authorization failed. Check the desktop client and sign in again.")
        }
        if temporary {
            guard let refresh=j?["refresh_token"] as? String,!refresh.isEmpty,
                  let scopes=j?["scope"] as? String,scopes.split(separator:" ").contains("https://www.googleapis.com/auth/youtube.force-ssl")
            else{throw Problem("Google did not grant ongoing subscription access. No subscription changed.")}
            pendingRefresh=Data(refresh.utf8)
        }else if let refresh=j?["refresh_token"] as? String {try await Vault.put(refreshKey,Data(refresh.utf8))}
        else if !temporary && fields["code"] != nil {throw Problem("Google did not grant offline access. Try signing in again.")}
        token=access;expiry=Date().addingTimeInterval((j?["expires_in"] as? Double ?? 3600)-90)
    }
    private var removing=false
    private var management:Account?
    private var refreshKey="refresh"
    private var pendingRefresh:Data?
    private let managementKey="subscriptionManagement"
    var confirmRemoval:((String) async ->Bool)?
    private func clearManagement()async throws {
        try await Vault.put(managementKey,nil)
        management=nil
    }
    private func owner() async throws ->String {
        let result=try await handle(["op":"api","route":"channels","params":["part":"id","mine":"true"]])
        guard let text=result as? String,
              let json=try JSONSerialization.jsonObject(with:Data(text.utf8)) as? [String:Any],
              let items=json["items"] as? [[String:Any]],items.count==1,
              let id=items.first?["id"] as? String,!id.isEmpty else{throw Problem("Could not verify your YouTube channel.")}
        return id
    }
    private func enableManagement(_ config:Client) async throws ->Bool {
        guard !removing,login==nil else{throw Problem("Another request is in progress.")}
        let flow=BrowserLogin();login=flow;defer{login=nil}
        let expected=try await owner()
        let code=try await flow.run(config.client_id,write:true)
        let writer=Account()
        writer.refreshKey=managementKey
        try await writer.exchange(config,["code":code,"code_verifier":flow.verifier,"redirect_uri":flow.redirect,"grant_type":"authorization_code"],temporary:true)
        guard let refresh=writer.pendingRefresh,try await writer.owner()==expected else{
            throw Problem("Choose the same YouTube account you use for Dial.")
        }
        try await Vault.put(managementKey,refresh)
        writer.pendingRefresh=nil
        management=writer
        return true
    }
    private func subscription(_ channel:String) async throws ->(id:String,title:String) {
        let response=try await handle(["op":"api","route":"subscriptions","params":["part":"snippet","mine":"true","forChannelId":channel]])
        guard let text=response as? String,
              let json=try JSONSerialization.jsonObject(with:Data(text.utf8)) as? [String:Any],
              let items=json["items"] as? [[String:Any]],
              let row=items.first(where:{ row in
                  let snippet=row["snippet"] as? [String:Any]
                  let resource=snippet?["resourceId"] as? [String:Any]
                  return resource?["channelId"] as? String == channel
              }),let id=row["id"] as? String,!id.isEmpty,
              let snippet=row["snippet"] as? [String:Any],let title=snippet["title"] as? String,!title.isEmpty
        else {throw Problem("No matching subscription. Sync your guide and check the selected account.")}
        return (id,title)
    }
    private func unsubscribe(_ channel:String) async throws ->Bool {
        guard !removing,login==nil,channel.range(of:"^UC[A-Za-z0-9_-]{22}$",options:.regularExpression) != nil else{throw Problem("Invalid channel or request in progress.")}
        guard try await Vault.contains(managementKey),let confirmRemoval else{throw Problem("Enable in-app unsubscribe in Settings first.")}
        removing=true
        defer {removing=false}
        let expected=try await subscription(channel)
        let writer=management ?? Account()
        writer.refreshKey=managementKey
        management=writer
        let verified=try await writer.subscription(channel)
        guard expected.id==verified.id else{throw Problem("The YouTube accounts do not match. No subscription changed.")}
        guard await confirmRemoval(expected.title) else{return false}
        var req=URLRequest(url:URL(string:"https://youtube.googleapis.com/youtube/v3/subscriptions?"+encoded(["id":verified.id]))!)
        req.httpMethod="DELETE"
        req.setValue("Bearer "+writer.token,forHTTPHeaderField:"Authorization")
        let (_,response)=try await writer.session.data(for:req)
        let code=(response as? HTTPURLResponse)?.statusCode
        if code==401 { writer.expiry = .distantPast }
        guard code==204 else{throw Problem("YouTube did not confirm the change. Sync to check your subscriptions.")}
        return true
    }
    private var refreshing:Task<Void,Error>?
    private func refreshAccess()async throws{
        if let refreshing {return try await refreshing.value}
        let task=Task<Void,Error> {
            guard let config=try await client(),let data=try await Vault.get(refreshKey),let refresh=String(data:data,encoding:.utf8) else{throw Problem("Please sign in again.")}
            try Task.checkCancellation()
            try await exchange(config,["refresh_token":refresh,"grant_type":"refresh_token"])
        }
        refreshing=task
        defer{refreshing=nil}
        try await task.value
    }
    func handle(_ input:[String:Any])async throws->Any {
        let op=input["op"] as? String
        if op=="cancel"{login?.finish(.failure(Problem("Sign-in cancelled.")));return true}
        if op=="managementStatus"{return try await Vault.contains(managementKey)}
        if (removing || login != nil) && op != "api" && op != "status" {throw Problem("Please finish the current request first.")}
        if op=="disableManagement"{try await clearManagement();return true}
        if op=="logout"{
            refreshing?.cancel()
            try await clearManagement()
            try await Vault.put("refresh",nil);token="";expiry = .distantPast
            DialPreferences.store.removeObject(forKey:"lastChannel")
            DialPreferences.store.removeObject(forKey:"liveState")
            DialPreferences.store.removeObject(forKey:"channels")
            DialPreferences.store.removeObject(forKey:"watchLater")
            return true
        }
        if op=="status"{return try await Vault.get("refresh") != nil}
        if op=="configure" {
            let panel=NSOpenPanel()
            panel.allowedContentTypes=[.json];panel.message="Choose Dial’s Desktop OAuth client JSON from Google Cloud."
            guard panel.runModal() == .OK,let url=panel.url else{throw Problem("Setup cancelled. Choose the downloaded JSON to continue.")}
            let data=try Data(contentsOf:url)
            _=try Client.parse(data)
            try await clearManagement()
            try await Vault.put("client",data)
            return true
        }
        if op != "api" {
            guard let config=try await client() else{throw Problem("Complete the one-time developer setup below, then sign in.")}
            if op=="enableManagement"{return try await enableManagement(config)}
            if op=="unsubscribe",let channel=input["channel"] as? String {
                return try await unsubscribe(channel)
            }
            if op=="login"{
                guard login==nil else{throw Problem("Sign-in is already open.")}
                let flow=BrowserLogin();login=flow;defer{login=nil}
                let code=try await flow.run(config.client_id)
                try await clearManagement()
                try await exchange(config,["code":code,"code_verifier":flow.verifier,"redirect_uri":flow.redirect,"grant_type":"authorization_code"])
                DialPreferences.store.removeObject(forKey:"lastChannel")
                DialPreferences.store.removeObject(forKey:"liveState")
                DialPreferences.store.removeObject(forKey:"channels")
                DialPreferences.store.removeObject(forKey:"watchLater")
                return true
            }
        }
        guard op=="api",let route=input["route"] as? String,
              ["subscriptions","channels","playlistItems","videos","search"].contains(route),
              let args=input["params"] as? [String:Any] else{throw Problem("Invalid request.")}
        if expiry<Date(){try await refreshAccess()}
        let query=encoded(args.mapValues{String(describing:$0)})
        var req=URLRequest(url:URL(string:"https://www.googleapis.com/youtube/v3/"+route+"?"+query)!)
        let sentToken=token
        req.setValue("Bearer "+sentToken,forHTTPHeaderField:"Authorization")
        let (data,response)=try await session.data(for:req)
        if let http=response as? HTTPURLResponse,http.statusCode != 200 {
            let obj=try? JSONSerialization.jsonObject(with:data) as? [String:Any]
            let err=obj?["error"] as? [String:Any]
            let reason=(err?["errors"] as? [[String:Any]])?.first?["reason"] as? String ?? "Please retry"
            if http.statusCode==401 && token==sentToken{expiry = .distantPast}
            throw Problem("YouTube \(http.statusCode) · \(reason)")
        }
        return String(decoding:data,as:UTF8.self)
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping (Any?,String?)->Void){
        guard message.frameInfo.isMainFrame,message.frameInfo.securityOrigin.host=="ca.dforward.dial",let input=message.body as? [String:Any] else{replyHandler(nil,"Unexpected source");return}
        Task {do {replyHandler(try await handle(input),nil)}catch{replyHandler(nil,error.localizedDescription)}}
    }
}

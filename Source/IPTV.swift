import Foundation
import WebKit
import zlib

struct Airing: Codable {
    let start: Int
    let end: Int
    let title: String
}

// Parse XMLTV on a background executor. Keep only the near-term programme window.
final class ScheduleParser: NSObject, XMLParserDelegate {
    private var channel = "", title = ""
    private var start = 0, end = 0
    private var reading = false
    private let now: Int
    var programmes: [String:[Airing]] = [:]
    init(now: Int) { self.now = now }
    private let date: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier:"en_US_POSIX")
        f.dateFormat = "yyyyMMddHHmmss Z"
        return f
    }()
    private var times: [String:Int] = [:]
    private func timestamp(_ text:String) -> Int {
        if let n = times[text] { return n }
        guard let value = date.date(from:text.count == 14 ? text+" +0000" : text) else { return 0 }
        let n = Int(value.timeIntervalSince1970)
        times[text] = n
        return n
    }
    func parser(_ parser:XMLParser,didStartElement name:String,namespaceURI:String?,qualifiedName:String?,attributes a:[String:String]) {
        if name == "programme" {
            channel = ""
            guard let id = a["channel"], let s = a["start"], let e = a["stop"] else { return }
            start = timestamp(s)
            end = timestamp(e)
            if start > 0 && start < now+7*86400 && end > now-3600 && end > start {
                channel = id
                title = ""
            }
        } else if name == "title" && !channel.isEmpty && title.isEmpty { reading = true }
    }
    func parser(_ parser:XMLParser,foundCharacters string:String) {
        if reading && title.count < 300 { title += string.prefix(300) }
    }
    func parser(_ parser:XMLParser,didEndElement name:String,namespaceURI:String?,qualifiedName:String?) {
        if name == "title" { reading = false }
        if name == "programme" && !channel.isEmpty {
            title = title.trimmingCharacters(in:.whitespacesAndNewlines)
            if !title.isEmpty { programmes[channel,default:[]].append(Airing(start:start,end:end,title:title)) }
            channel = ""
        }
    }
    func parse(_ data:Data) -> Bool {
        let parser = XMLParser(data:data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = self
        return parser.parse() && !programmes.isEmpty
    }
}

actor IPTVGuides {
    // Only use HTTPS XMLTV mirrors listed in the current iptv-org/epg directory.
    static let sources = ["https://epg.kanya.io/us/guide.xml.gz","https://epg.kanya.io/ke/guide.xml.gz","https://broadcastatlas.com/guide.xml.gz"]
    private var cached: [String:[Airing]] = [:]
    private var expires = Date.distantPast
    private var pending: Task<[String:[Airing]],Never>?
    static func read(_ url:URL, now:Int) -> [String:[Airing]] {
        guard let file = gzopen(url.path,"rb") else { return [:] }
        defer { gzclose(file) }
        var data = Data(), buffer = [UInt8](repeating:0,count:65536)
        while data.count < 128*1024*1024 {
            let count = gzread(file,&buffer,UInt32(buffer.count))
            if count < 0 { return [:] }
            if count == 0 {
                let reader = ScheduleParser(now:now)
                return reader.parse(data) ? reader.programmes : [:]
            }
            data.append(contentsOf:buffer.prefix(Int(count)))
        }
        return [:]
    }
    static func download() async -> [String:[Airing]] {
        var result: [String:[Airing]] = [:]
        let session = URLSession(configuration:.ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let directory = URL(string:"https://raw.githubusercontent.com/iptv-org/epg/master/GUIDES.md")!
        guard let (data,_) = try? await session.data(from:directory),
              let text = String(data:data,encoding:.utf8) else { return [:] }
        for link in sources where text.contains("href=\""+link+"\"") {
            let request = URLRequest(url:URL(string:link)!,timeoutInterval:35)
            guard let (file,response) = try? await session.download(for:request),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
            defer { try? FileManager.default.removeItem(at:file) }
            let list = read(file,now:Int(Date().timeIntervalSince1970))
            result.merge(list) { first,_ in first }
        }
        return result
    }
    static func cacheDirectory() throws -> URL {
        let root = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
            .appendingPathComponent("ca.dforward.dial/EPG",isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        return root
    }
    func schedule(for ids:[String], force:Bool) async -> [String:[[Any]]] {
        let file = try? Self.cacheDirectory().appendingPathComponent("community.json")
        if cached.isEmpty,let file,let data=try? Data(contentsOf:file),
           let old=try? JSONDecoder().decode([String:[Airing]].self,from:data) {
            cached=old
            if ids.allSatisfy({cached[$0] != nil}),let modified=try? file.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate {
                expires=modified.addingTimeInterval(14400)
            }
        }
        if force { expires = .distantPast }
        if Date() >= expires {
            let job = pending ?? Task.detached(priority:.utility) { await IPTVGuides.download() }
            pending = job
            let fresh = await job.value
            pending = nil
            if !fresh.isEmpty {
                cached.merge(fresh) { _,new in new }
                let selected = Set(ids)
                if let file,let data=try? JSONEncoder().encode(cached.filter{selected.contains($0.key)}) {
                    try? data.write(to:file,options:.atomic)
                }
            }
            expires = Date().addingTimeInterval(fresh.isEmpty ? 900 : 14400)
        }
        var output: [String:[[Any]]] = [:]
        let now = Int(Date().timeIntervalSince1970)
        for id in ids {
            guard let rows = cached[id] else { continue }
            let items = rows.filter{$0.end > now-3600}.sorted{$0.start < $1.start}
            if !items.isEmpty { output[id] = items.map{[$0.start,$0.end,$0.title]} }
        }
        return output
    }
}

// Only the signed helper and packaged adapters run. The input contains channel IDs, never executable paths.
@MainActor final class DirectGuide {
    private var process: Process?
    func stop(){
        if let process,process.isRunning { process.terminate() }
        process=nil
    }
    func run(ids:[String],force:Bool,root:URL,folder:URL,receive:@escaping ([String:Any]) -> Void) async throws -> Bool {
        stop()
        let task=Process(),pipe=Pipe()
        task.executableURL=root.appendingPathComponent("Helpers/DialEPG")
        task.arguments=["--max-old-space-size=512",root.appendingPathComponent("Resources/EPG/grab.cjs").path]
        task.currentDirectoryURL=folder
        task.qualityOfService = .utility
        task.environment=["HOME":folder.path,"PATH":"/usr/bin:/bin","NODE_NO_WARNINGS":"1"]
        for key in ["HTTP_PROXY","HTTPS_PROXY","NO_PROXY","NODE_USE_ENV_PROXY"] {
            task.environment?[key]=ProcessInfo.processInfo.environment[key]
        }
        let input=folder.appendingPathComponent(UUID().uuidString+".json")
        try JSONSerialization.data(withJSONObject:["ids":ids,"force":force]).write(to:input,options:.atomic)
        defer { try? FileManager.default.removeItem(at:input) }
        let handle=try FileHandle(forReadingFrom:input)
        defer { try? handle.close() }
        task.standardInput=handle
        task.standardOutput=pipe
        task.standardError=FileHandle.nullDevice
        try task.run()
        process=task
        defer { if process===task { stop() } }
        var completed=false
        for try await line in pipe.fileHandleForReading.bytes.lines {
            guard process===task else { return false }
            guard line.hasPrefix("DIAL "),let event=try? JSONSerialization.jsonObject(with:Data(line.dropFirst(5).utf8)) as? [String:Any] else { continue }
            receive(event)
            if event["complete"] as? Bool == true { completed=true }
        }
        return completed
    }
}

// The guide explicitly collects each page. A completed process cannot overtake its last listings.
@MainActor final class GuideDelivery {
    typealias Reply = (Any?,String?) -> Void
    let revision:Int
    private var queue=[[String:Any]]()
    private var waiting:Reply?
    private var finished:Bool?
    init(_ revision:Int){self.revision=revision}
    func append(_ event:[String:Any]){
        guard finished == nil else {return}
        queue.append(event)
        deliver()
    }
    func finish(_ success:Bool){
        finished=success
        deliver()
    }
    func next(_ reply:@escaping Reply){
        guard waiting == nil else {reply(nil,"Duplicate guide request");return}
        waiting=reply
        deliver()
    }
    private func deliver(){
        guard let reply=waiting,!queue.isEmpty || finished != nil else {return}
        waiting=nil
        let batch=Array(queue.prefix(48))
        queue.removeFirst(batch.count)
        reply(["events":batch,"finished":finished != nil && queue.isEmpty,"success":finished == true],nil)
    }
}

@MainActor final class IPTVHandler:NSObject,WKScriptMessageHandlerWithReply {
    private let guides = IPTVGuides()
    private let direct = DirectGuide()
    override init(){
        super.init()
        NotificationCenter.default.addObserver(self,selector:#selector(stop),name:NSApplication.willTerminateNotification,object:nil)
    }
    private var delivery:GuideDelivery?
    @objc private func stop(){
        delivery?.finish(false)
        delivery=nil
        direct.stop()
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping (Any?,String?)->Void){
        guard message.frameInfo.isMainFrame,message.frameInfo.securityOrigin.host=="ca.dforward.dial",
              let request=message.body as? [String:Any],let action=request["action"] as? String else {replyHandler(nil,"Invalid guide request");return}
        if action=="cancel" { stop();replyHandler(true,nil);return }
        if action=="next" {
            guard let delivery,request["revision"] as? Int == delivery.revision else {replyHandler(nil,"Expired guide request");return}
            delivery.next(replyHandler)
            return
        }
        if action=="playlist",let name=request["file"] as? String,
           name.range(of:"^[a-z]{2}(_[a-z0-9_]+)?[.]m3u$",options:.regularExpression) != nil,
           name.utf8.count<100 {
            let text=request["text"] as? String
            let remove=request["remove"] as? Bool == true
            Task {
                let value=await Task.detached(priority:.utility){ () -> String in
                    guard let file=try? IPTVGuides.cacheDirectory().appendingPathComponent(name) else {return ""}
                    if remove {try? FileManager.default.removeItem(at:file);return ""}
                    if let text {
                        if text.utf8.count<=5000000 {try? Data(text.utf8).write(to:file,options:.atomic)}
                        return ""
                    }
                    return (try? String(contentsOf:file,encoding:.utf8)) ?? ""
                }.value
                replyHandler(value,nil)
            }
            return
        }
        guard let ids=request["ids"] as? [String],!ids.isEmpty,ids.count<=50000,
              ids.allSatisfy({$0.utf8.count<=256}),let revision=request["revision"] as? Int else {replyHandler(nil,"Invalid channel IDs");return}
        let force=request["force"] as? Bool == true
        if action=="community" {
            Task { replyHandler(await guides.schedule(for:ids,force:force),nil) }
            return
        }
        guard action=="direct" else {replyHandler(nil,"No guide");return}
        stop()
        let page=GuideDelivery(revision)
        delivery=page
        page.next(replyHandler)
        Task {
            guard delivery===page else {return}
            do {
                let complete=try await direct.run(ids:ids,force:force,root:Bundle.main.bundleURL.appendingPathComponent("Contents"),folder:IPTVGuides.cacheDirectory()){ event in
                    page.append(event)
                }
                page.finish(complete)
            } catch {page.finish(false)}
        }
    }
}

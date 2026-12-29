import Foundation
import WebKit
import zlib

struct Airing {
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
            if start > 0 && start < now+86400 && end > now-3600 && end > start {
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
    func schedule(for ids:[String]) async -> [String:[[Any]]] {
        if Date() >= expires {
            let job = pending ?? Task.detached(priority:.utility) { await IPTVGuides.download() }
            pending = job
            let fresh = await job.value
            pending = nil
            if !fresh.isEmpty { cached.merge(fresh) { _,new in new } }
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

@MainActor final class IPTVHandler:NSObject,WKScriptMessageHandlerWithReply {
    private let guides = IPTVGuides()
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping (Any?,String?)->Void){
        guard message.frameInfo.isMainFrame,message.frameInfo.securityOrigin.host=="ca.dforward.dial",
              let ids=message.body as? [String],!ids.isEmpty,ids.count<=50000 else {replyHandler(nil,"Invalid guide request");return}
        Task { replyHandler(await guides.schedule(for:ids),nil) }
    }
}

import Foundation
@main struct IPTVTests {
    @MainActor static func main() {
        let base=URL(string:"https://example.org/channel/master.m3u8")!
        let master="#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1234\nlow/index.m3u8\n#EXT-X-STREAM-INF:BANDWIDTH=5678\n/high.m3u8"
        guard case .variants(let urls)=PlaylistProbe.parse(master,base:base) else {fatalError()}
        precondition(urls.map{$0.absoluteString}==["https://example.org/channel/low/index.m3u8","https://example.org/high.m3u8"])
        guard case .media=PlaylistProbe.parse("#EXTM3U\n#EXTINF:4.0,\nsegment.ts",base:base),
              case .invalid=PlaylistProbe.parse("<html>Expired</html>",base:base) else {fatalError()}
        precondition(PlaylistProbe.status(410) == .unavailable && PlaylistProbe.status(429) == .unknown)
        for raw in ["http://example.org/x.m3u8","https://127.0.0.1/test","https://test.local/x","https://user:pass@example.org/x"] {
            precondition(!PlaylistProbe.permitted(URL(string:raw)!))
        }
        print("PASS HLS variants, media playlists, unavailable responses and URL restrictions")
        let pages=GuideDelivery(1)
        var output=[Int](), finished=false
        func readPage(){
            pages.next { data,error in
                let page=data as! [String:Any]
                output += (page["events"] as! [[String:Int]]).map{$0["id"]!}
                finished=page["finished"] as! Bool
            }
        }
        readPage()
        for id in 0..<4097 { pages.append(["id":id]) }
        precondition(output == [0] && !finished)
        pages.finish(true)
        for _ in 0..<86 { readPage() }
        precondition(finished && output==Array(0..<4097))
        let cancelled=GuideDelivery(2)
        var stopped=false
        cancelled.next{data,_ in stopped=(data as? [String:Any])?["success"] as? Bool == false}
        cancelled.finish(false)
        precondition(stopped)
        print("PASS 4097 ordered channel updates, final batch and cancellation")
        let now = 1735689600
        let xml = """
        <tv>
        <programme channel="Test.ca@SD" start="20241231160000 -0800" stop="20250101010000 +0000"><title>A &amp; B</title><title>Alternate</title><desc>One &amp; <![CDATA[Two]]></desc><desc>Other</desc></programme>
        <programme channel="Old" start="20241201000000 +0000" stop="20241201010000 +0000"><title>Old</title></programme>
        <programme channel="Missing" start="20250101000000 +0000"><title>Incomplete</title></programme>
        </tv>
        """
        let parser = ScheduleParser(now:now)
        precondition(parser.parse(Data(xml.utf8)))
        precondition(parser.programmes.count == 1)
        let row = parser.programmes["Test.ca@SD"]!.first!
        precondition(row.title == "A & B" && row.synopsis == "One & Two" && row.start == now && row.end == now+3600)
        print("PASS XMLTV time zones, channel IDs, escaped titles and invalid or expired listings")
    }
}

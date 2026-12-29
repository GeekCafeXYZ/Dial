import Foundation
@main struct IPTVTests {
    @MainActor static func main() {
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
        for id in 0..<201 { pages.append(["id":id]) }
        precondition(output == [0] && !finished)
        pages.finish(true)
        for _ in 0..<5 { readPage() }
        precondition(finished && output==Array(0..<201))
        let cancelled=GuideDelivery(2)
        var stopped=false
        cancelled.next{data,_ in stopped=(data as? [String:Any])?["success"] as? Bool == false}
        cancelled.finish(false)
        precondition(stopped)
        print("PASS 201 ordered channel updates, final batch and cancellation")
        let now = 1735689600
        let xml = """
        <tv>
        <programme channel="Test.ca@SD" start="20241231160000 -0800" stop="20250101010000 +0000"><title>A &amp; B</title><title>Alternate</title></programme>
        <programme channel="Old" start="20241201000000 +0000" stop="20241201010000 +0000"><title>Old</title></programme>
        <programme channel="Missing" start="20250101000000 +0000"><title>Incomplete</title></programme>
        </tv>
        """
        let parser = ScheduleParser(now:now)
        precondition(parser.parse(Data(xml.utf8)))
        precondition(parser.programmes.count == 1)
        let row = parser.programmes["Test.ca@SD"]!.first!
        precondition(row.title == "A & B" && row.start == now && row.end == now+3600)
        print("PASS XMLTV time zones, channel IDs, escaped titles and invalid or expired listings")
    }
}

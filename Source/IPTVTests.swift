import Foundation
@main struct IPTVTests {
    static func main() {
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

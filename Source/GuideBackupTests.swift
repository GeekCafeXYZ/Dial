import Foundation

@main struct GuideBackupTests {
    static func main() throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".plist")
        defer {try? FileManager.default.removeItem(at:url)}
        func read(_ text:String)throws -> String {
            let data=try PropertyListSerialization.data(fromPropertyList:["channels":text,"guidePrefs":"different"],format:.binary,options:0)
            try data.write(to:url)
            return try DialPreferences.guideBackup(url)
        }
        let row=#"{"id":"UCabcdefghijklmnopqrstuv","name":"Station","videos":[["abcdefghijk","Show",600,"22",null,1234]]}"#
        let raw="["+row+"]"
        let restored=try read(raw)
        precondition(restored==raw)
        try DialPreferences.exportGuide(raw,to:url)
        let exported=try DialPreferences.guideBackup(url)
        let plist=try PropertyListSerialization.propertyList(from:Data(contentsOf:url),format:nil) as! [String:String]
        precondition(exported==raw && plist==["channels":raw])
        precondition((try? DialPreferences.exportGuide("[]",to:url))==nil)
        let retained=try DialPreferences.guideBackup(url)
        precondition(retained==raw)
        for invalid in ["[]","invalid",raw.replacingOccurrences(of:"abcdefghijk",with:"bad/link"),"["+row+","+row+"]"] {
            precondition((try? read(invalid))==nil)
        }
        print("PASS guide-only backup round trip, safe overwrite, restore and rejection of malformed, empty or duplicate channels")
    }
}

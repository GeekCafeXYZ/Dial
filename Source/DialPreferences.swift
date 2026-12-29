import Foundation

// Separate Dial's own preferences from the bundle domain used by AppKit and Sparkle.
enum DialPreferences {
    static let domain = "ca.geekcafe.dial"
    #if MOCK_MANAGEMENT
    static let store = UserDefaults(suiteName: "test." + UUID().uuidString)!
    #else
    static let store = UserDefaults(suiteName: domain)!
    #endif
}

extension DialPreferences {
    static func guideBackup(_ url:URL) throws -> String {
        let invalid=CocoaError(.fileReadCorruptFile)
        guard let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,size<40_000_000,
              let data=try PropertyListSerialization.propertyList(from:Data(contentsOf:url),format:nil) as? [String:Any],
              let raw=data["channels"] as? String,raw.utf8.count<15_000_000,
              let list=try JSONSerialization.jsonObject(with:Data(raw.utf8)) as? [[String:Any]],!list.isEmpty else{throw invalid}
        var ids=Set<String>()
        for row in list {
            guard let id=row["id"] as? String,id.range(of:"^UC[0-9a-zA-Z_-]{22}$",options:.regularExpression) != nil,
                  ids.insert(id).inserted,row["name"] is String,let videos=row["videos"] as? [[Any]],
                  Set(row.keys).isSubset(of:["id","name","videos","icon","regularSource","availability","pendingGuide"])
            else{throw invalid}
            if let icon=row["icon"] as? String,URL(string:icon)?.scheme != "https"{throw invalid}
            for v in videos {
                guard v.count>=3,let key=v[0] as? String,key.range(of:"^[0-9a-zA-Z_-]{11}$",options:.regularExpression) != nil,
                      v[1] is String,let seconds=v[2] as? Int,seconds>0,
                      v.count<5 || v[4] is NSNull || v[4] as? String=="page" else{throw invalid}
            }
        }
        return raw
    }
}

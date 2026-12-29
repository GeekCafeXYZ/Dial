import Foundation

@main struct EPGIntegrationTests {
    @MainActor static func main() async throws {
        let root=URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent("Contents")
        let work=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:work,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:work) }
        let direct=DirectGuide()
        let ids=["CBCNewsNetwork.ca@SD","Unmapped.example@SD"]
        var lastCount=0
        for force in [true,false] {
            var total = -1, count=0
            let ok=try await direct.run(ids:ids,force:force,root:root,folder:work){ event in
                if let n=event["total"] as? Int {total=n}
                if let rows=event["rows"] as? [[Any]],!rows.isEmpty {
                    precondition(event["id"] as? String == ids.first)
                    precondition(rows.allSatisfy{$0.count>=5 && $0[4] is String})
                    print("Provider descriptions",rows.filter{($0[4] as? String)?.isEmpty==false}.count)
                    count=rows.count
                    print("Listings",count,rows.first![0],rows.last![1])
                }
            }
            guard ok,count>0,total==(force ? 1:0),force || lastCount==count else {throw NSError(domain:"EPG integration",code:total)}
            lastCount=count
        }
        let pluto="PlutoTV/ca#62e925bc68d18a00077bb990"
        var found=false
        let regional=try await direct.run(ids:[pluto],force:true,root:root,folder:work){ event in
            if event["id"] as? String==pluto,let rows=event["rows"] as? [[Any]] {
                found = !rows.isEmpty
                precondition(rows.allSatisfy{$0.count>=5 && $0[4] is String})
                print("Regional descriptions",rows.filter{($0[4] as? String)?.isEmpty==false}.count)
            }
        }
        precondition(regional && found)
        print("PASS regional Pluto Canada schedule by native station ID")
        let cancelled=try await direct.run(ids:ids,force:true,root:root,folder:work){ event in
            if event["total"] != nil { direct.stop() }
        }
        precondition(!cancelled)
        print("PASS live download, progress, unknown ID, local cache and cancellation")
    }
}

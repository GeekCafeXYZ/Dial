import Foundation

@main struct AdultListingTests {
    @MainActor static func main() async throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:folder)}
        let store=AdultListingStore(directory:folder)
        let rows=(0..<300).map{["key":"sample_\($0)","title":"Show \($0)","seconds":60] as [String:Any]}
        let channel=TVPage.adult("example")
        var pages=0
        let result=try await AdultListings.collect(channel){url in
            pages+=1
            let start=(pages-1)*39
            let next=channel.url.absoluteString+"/videos?page="+String(pages+1)
            return ["rows":Array(rows.dropFirst(start).prefix(40)),"next":next]
        }
        precondition(pages==8 && result.count==300 && result.last?["key"] as? String=="sample_299")
        do {
            _=try await AdultListings.collect(channel){url in
                if url.query != nil{return nil}
                return ["rows":Array(rows.prefix(40)),"next":url.absoluteString+"?page=2"]
            }
            fatalError("Partial refresh should fail")
        }catch is URLError{}
        let restricted=try await AdultListings.collect(channel){_ in
            ["rows":Array(rows.prefix(40)),"next":"https://example.org/channels/example/videos?page=2"]
        }
        precondition(restricted.count==40)
        print("PASS eight-page collection, duplicate removal, incomplete refresh and off-site link rejection")
        let data=try JSONSerialization.data(withJSONObject:rows)
        try await store.save(data,for:"example")
        let reloaded=AdultListingStore(directory:folder)
        let disk=try await reloaded.load("example")
        precondition(disk==data)
        do {try await store.save(data,for:"../invalid");fatalError("Unsafe channel name")}catch{}
        do {try await store.save(Data(count:1_000_001),for:"example");fatalError("Oversized cache")}catch{}
        let unchanged=try await store.load("example")
        precondition(unchanged==data)
        try await store.remove("example")
        let removed=try? await reloaded.load("example")
        precondition(removed==nil)
        print("PASS persistent 300-item listing cache, path validation, failed write and deletion")
    }
}

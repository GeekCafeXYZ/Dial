import Foundation

@main struct RumblePlaybackTests {
    @MainActor static func main(){
        let html = #"""
        {"u":{"hls":{"url":"https:\/\/rumble.com\/hls-vod\/sample_1-2\/playlist.m3u8"}}}
        """#
        precondition(Rumble.playlist(in:html)=="https://rumble.com/hls-vod/sample_1-2/playlist.m3u8")
        precondition(Rumble.playlist(in:html.replacingOccurrences(of:"rumble.com",with:"rumble.com.invalid"))==nil)
        precondition(Rumble.playlist(in:"no playlist")==nil)
        precondition(Rumble.embed("vabc123",180)?.host=="rumble.com")
        precondition(Rumble.embed("vabc/../",0)==nil)
        let listing = #"""
        <script type="application/json">{"items":[
        {"object_type":"video","id":36,"by":{"relative_url":"/c/Test"},"title":"Now","visibility":"public","live":true,"livestream_status":2,"live_streamed_on":"2026-12-30T18:30:00Z","videos":[{"type":"hls","url":"https://rumble.com/live-hls-dvr/sample/playlist.m3u8"}]}
        ]}</script>
        """#
        let live=Rumble.liveListing(listing,path:"/c/Test")
        precondition(live?.key=="v10" && live?.started != 0 && live?.stream.contains("live-hls-dvr")==true)
        for status in [0,1] {
            let inactive=listing.replacingOccurrences(of:"status\":2",with:"status\":\(status)")
            precondition(Rumble.liveListing(inactive,path:"/c/Test")?.key=="")
        }
        precondition(Rumble.liveListing(listing,path:"/c/Other")==nil)
        precondition(Rumble.liveListing("Unavailable",path:"/c/Test")==nil)
        print("PASS Rumble live, scheduled, ended and missing listings")
        print("PASS Rumble cached programme stream lookup and URL validation")
    }
}

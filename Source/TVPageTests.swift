import Foundation
@main struct TVPageTests {
    @MainActor static func main(){
        precondition(YouTubeTV.tvZoom(size:CGSize(width:1280,height:720),scale:1)==2.0/3.0)
        precondition(YouTubeTV.tvZoom(size:CGSize(width:1920,height:1080),scale:1)==1)
        precondition(YouTubeTV.tvZoom(size:CGSize(width:1920,height:1080),scale:2)==0.5)
        precondition(YouTubeTV.tvZoom(size:CGSize(width:3840,height:2160),scale:1)==1)
        let id="UC"+String(repeating:"A",count:22)
        let store=YouTubeTV.store
        precondition(store.isPersistent && store === YouTubeTV.store && store !== AdultListings.store)
        if #available(macOS 14.0,*) {
            precondition(store.identifier == UUID(uuidString:"2F0E0D66-318F-44A2-BF75-0FEA4753D7D9"))
        }
        print("PASS persistent Discover profile and separate adult storage")
        for url in ["https://accounts.google.com/v3/signin","https://consent.google.com/","https://www.youtube.com/signin?next=watch"] {
            precondition(YouTubeTV.isAccountPage(URL(string:url)))
        }
        for url in ["https://www.youtube.com/watch?v=abcdefghijk","https://accounts.google.com.invalid/","http://accounts.google.com/"] {
            precondition(!YouTubeTV.isAccountPage(URL(string:url)))
        }
        print("PASS YouTube account page input isolation")
        let creator=TVPage("creator:"+id)!
        let adult=TVPage("adult:test-name")!
        precondition(creator.url.absoluteString=="https://www.youtube.com/tv#/browse?c="+id)
        precondition(adult.url.absoluteString=="https://www.pornhub.com/channels/test-name")
        precondition(adult.allows(adult.url) && creator.allows(creator.url))
        precondition(!adult.allows(creator.url) && !creator.allows(adult.url))
        precondition(!adult.allows(URL(string:"https://pornhub.com.example.org")!))
        precondition(!adult.allows(URL(string:"http://www.pornhub.com")!))
        precondition(TVPage("adult:../other")==nil && TVPage("creator:bad")==nil)
        print("PASS channel links and domain restrictions")
    }
}

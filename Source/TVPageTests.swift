import Foundation
@main struct TVPageTests {
    static func main(){
        let id="UC"+String(repeating:"A",count:22)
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

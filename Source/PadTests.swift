import Foundation
@main struct PadTests {
 static func main(){
    var event=PadRepeat()
    precondition(event.changes(["down"],time:0)==["down"])
    precondition(event.changes(["down"],time:0.1).isEmpty)
    precondition(event.changes(["down"],time:0.4)==["down"])
    precondition(event.changes(["up"],time:0.42)==["up"])
    precondition(event.changes(["select"],time:1)==["select"])
    precondition(event.changes(["select"],time:2).isEmpty)
    precondition(event.changes([],time:3).isEmpty)
    precondition(event.changes(["select"],time:4)==["select"])
    print("PASS navigation repeat, reversal, select debouncing, release")
 }
}

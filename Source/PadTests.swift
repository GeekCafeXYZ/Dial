import Foundation
@main struct PadTests {
 static func main(){
    var view=ViewPress()
    precondition(view.action(down:true,time:1)==nil)
    precondition(view.action(down:false,time:1.2)=="dialer")
    precondition(view.action(down:true,time:2)==nil)
    precondition(view.action(down:true,time:2.6)=="account")
    precondition(view.action(down:true,time:3)==nil)
    precondition(view.action(down:false,time:3.1)==nil)
    print("PASS View tap opens dialer and hold opens Settings once")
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

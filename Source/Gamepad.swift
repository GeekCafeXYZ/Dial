import Cocoa
import GameController
import WebKit

struct PadRepeat {
    var previous = Set<String>()
    var next = 0.0
    var count = 0
    mutating func changes(_ pressed:Set<String>, time:Double)->[String] {
        if pressed.isEmpty && previous.isEmpty {return []}
        let taps = pressed.subtracting(previous)
        let directions = ["up","down","left","right","pageUp","pageDown"]
        defer {previous=pressed}
        var result=taps.filter{!directions.contains($0)}.sorted()
        if let move=directions.first(where:pressed.contains) {
            if !previous.contains(move) {
                result.append(move); next=time+0.36;count=0
            } else if time>=next {
                count+=1;result.append(move);next=time+(count>8 ? 0.072 : 0.14)
            }
        } else {next=0;count=0}
        return result
    }
}
struct ViewPress {
    private var start:Double?
    private var held=false
    private var consumed=false
    mutating func action(down:Bool,time:Double,routed:Bool=false)->String? {
        // A press that closed a sheet or Discover belongs to it through release.
        if routed || consumed {
            start=nil;held=false;consumed=down
            return nil
        }
        if down {
            if start==nil {start=time}
            if !held,let start,time-start>=0.55 {held=true;return "account"}
            return nil
        }
        defer {start=nil;held=false}
        return start != nil && !held ? "dialer" : nil
    }
}
@MainActor final class Gamepad {
    var viewPress=ViewPress()
    var xboxExit:(()->Void)? {didSet{comboStart=nil}}
    private var comboStart:TimeInterval?
    var tvInput:((String)->Void)?
    var onBack:(()->Void)?
    weak var web:WKWebView?
    var lastName:String?
    private var timer:Timer?
    var sheetInput:((String)->Void)?
    var events=PadRepeat()
    var active=false
    func start(_ view:WKWebView){
        timer?.invalidate()
        web=view
        timer=Timer.scheduledTimer(withTimeInterval:1.0/60,repeats:true){[weak self] _ in
            MainActor.assumeIsolated{self?.poll()}
        }
    }
    func poll(){
        guard let web else{timer?.invalidate();timer=nil;return}
        let focused=web.window?.isKeyWindow==true && web.window?.attachedSheet==nil
        let inSheet=sheetInput != nil && NSApp.keyWindow?.sheetParent != nil
        guard NSApp.isActive,focused || inSheet else {
            active=false
            comboStart=nil
            timer?.fireDate=Date(timeIntervalSinceNow:0.1)
            return
        }
        let controllers=GCController.controllers()
        if controllers.isEmpty {
            timer?.fireDate=Date(timeIntervalSinceNow:0.25)
            active=false
            comboStart=nil
            viewPress=ViewPress()
            if lastName=="" {return}
        }
        if let exit=xboxExit,sheetInput==nil {
            let held=controllers.contains { pad in
                guard let g=pad.extendedGamepad else{return false}
                return g.buttonOptions?.isPressed==true && g.buttonMenu.isPressed
            }
            let now=ProcessInfo.processInfo.systemUptime
            if !held {comboStart=nil}
            else if let start=comboStart {if now-start>=1.2 {exit()}}
            else {comboStart=now}
            return
        }
        var pressed=Set<String>()
        var viewDown=false
        var names=[String]()
        for pad in controllers{
            let name=pad.vendorName ?? pad.productCategory
            func direction(_ axis:GCControllerDirectionPad){
                let x=axis.xAxis.value,y=axis.yAxis.value
                guard max(abs(x),abs(y))>0.55 else{return}
                pressed.insert(abs(x)>abs(y) ? (x>0 ? "right":"left") : (y>0 ? "up":"down"))
            }
            if let g=pad.extendedGamepad {
                names.append(name)
                direction(g.dpad);direction(g.leftThumbstick)
                if g.buttonOptions?.isPressed==true {viewDown=true}
                let buttons:[(GCControllerButtonInput?,String)]=[(g.buttonA,"select"),(g.buttonB,"back"),(g.buttonX,"restart"),(g.buttonY,"live"),(g.leftShoulder,"previous"),(g.rightShoulder,"next"),(g.leftTrigger,"pageUp"),(g.rightTrigger,"pageDown"),(g.buttonMenu,"wide"),(g.leftThumbstickButton,"captions"),(g.rightThumbstickButton,"pause")]
                for (b,action) in buttons where b?.isPressed==true {pressed.insert(action)}
            }else if let g=pad.microGamepad {
                names.append(name);direction(g.dpad)
                if g.buttonA.isPressed{pressed.insert("select")}
                if g.buttonX.isPressed{pressed.insert("back")}
            }
        }
        let name=names.joined(separator:", ")
        if lastName != name && !web.isLoading {
            lastName=name
            web.callAsyncJavaScript("padStatus(name)",arguments:["name":name],in:nil,in:.page,completionHandler:nil)
        }
        let routed = !active || sheetInput != nil || tvInput != nil || names.isEmpty
        if routed && viewDown {pressed.insert("account")}
        if let action=viewPress.action(down:viewDown,time:ProcessInfo.processInfo.systemUptime,routed:routed) {pressed.insert(action)}
        if !active {events=PadRepeat();active=true;if !pressed.isEmpty{events.previous=pressed;events.next=ProcessInfo.processInfo.systemUptime+0.45;return}}
        for action in events.changes(pressed,time:ProcessInfo.processInfo.systemUptime){
            if let handler=sheetInput {handler(action);return}
            if let handler=tvInput {handler(action);return}
            if action=="back",let onBack {onBack();return}
            web.callAsyncJavaScript("padAction(action)",arguments:["action":action],in:nil,in:.page,completionHandler:nil)
        }
    }
}

import Foundation
import JavaScriptCore
let script=try String(contentsOfFile:"Xbox.js",encoding:.utf8)
func test(_ host:String="www.xbox.com",_ path:String="/en-CA/play/consoles",_ names:[String],_ preferred:String="",_ manual:Bool=false,_ expected:String){
    let j=JSContext()!
    j.exceptionHandler={_,e in fatalError(e!.toString()!)}
    j.setObject(names,forKeyedSubscript:"names" as NSString)
    j.setObject(host,forKeyedSubscript:"hostname" as NSString)
    j.setObject(path,forKeyedSubscript:"pathname" as NSString)
    j.setObject(preferred,forKeyedSubscript:"preferred" as NSString)
    j.evaluateScript(#"""
    let location={protocol:'https:',hostname,pathname},result='',timerFn,choose
    let window={webkit:{messageHandlers:{consoleChoice:{postMessage:n=>result='saved '+n}}}}
    const setInterval=f=>(timerFn=f,1),clearInterval=()=>{}
    const items=names.map(name=>({
        innerText:'Connect',getAttribute:()=>null,getClientRects:()=>[1],
        closest:s=>s.includes('ConsoleCard')?{querySelector:()=>({innerText:name})}:null,
        contains(x){return x===this},click(){result+=name}
    }))
    const document={querySelector:()=>null,querySelectorAll:()=>items,addEventListener:(k,f)=>choose=f}
    """#)
    j.evaluateScript(script)
    if manual{j.evaluateScript("choose({isTrusted:true,target:items[1]})")}
    j.evaluateScript("for(let i=0;i<8;i++)timerFn?.()")
    precondition(j.evaluateScript("result")!.toString()==expected)
}
test("www.xbox.com","/en-CA/remoteplay",["Living Room"],"",false,"Living Room")
test("www.xbox.com","/play/consoles",["A","B"],"",false,"")
test("www.xbox.com","/play/consoles",["A","B"],"",true,"saved B")
test("www.xbox.com","/play/consoles",["A","B"],"B",false,"B")
test("www.xbox.com","/play/consoles",["A","A"],"A",false,"")
test("login.live.com","/play/consoles",["A"],"",false,"")
test("www.xbox.com","/play/games",["A"],"",false,"")
print("PASS Xbox single console, manual choice, remembered console, ambiguous names, host and route restrictions")
let playback=try String(contentsOfFile:"XboxPlayback.js",encoding:.utf8)
for host in ["play.xbox.com","www.xbox.com","login.live.com"] {
    let j=JSContext()!
    j.exceptionHandler={_,e in print(e!.toString()!);exit(1)}
    j.setObject(host,forKeyedSubscript:"hostname" as NSString)
    j.evaluateScript(#"""
    const location={protocol:'https:',hostname},events={},media={srcObject:null}
    class Document {
      get hidden(){return true}
      get visibilityState(){return 'hidden'}
      hasFocus(){return false}
      querySelectorAll(){return [media]}
      addEventListener(k,f){events[k]=f}
    }
    const window=new Document(),document=new Document();
    """# + "\n" + playback + "\n" + #"""
    function check(ok){if(!ok)throw Error('Xbox focus test failed at '+hostname)}
    check(!document.hasFocus()&&document.hidden)
    media.srcObject={active:true}
    if(hostname==='login.live.com')check(!events.blur&&!document.hasFocus()&&document.hidden)
    else{
      check(document.hasFocus()&&!document.hidden&&document.visibilityState==='visible')
      let count=0
      const e={target:window,stopImmediatePropagation(){count++}}
      events.blur(e);events.visibilitychange(e);events.blur({...e,target:media})
      check(count===2)
      media.srcObject.active=false
      events.blur(e)
      check(count===2&&!document.hasFocus()&&document.hidden)
    }
    """#)
}
print("PASS Xbox background media, input blur, disconnect and Microsoft login isolation")

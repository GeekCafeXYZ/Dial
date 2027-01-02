// Electron integration test. Use a temporary profile and prevent all provider traffic.
const {app,session}=require('electron')
const path=require('node:path'),fs=require('node:fs'),os=require('node:os')
app.setPath('userData',fs.mkdtempSync(path.join(os.tmpdir(),'dial-qa-')))
app.whenReady().then(()=>{
 session.defaultSession.webRequest.onBeforeRequest((d,cb)=>cb({cancel:!d.url.startsWith('http://127.0.0.1:')&&!d.url.startsWith('data:')}))
})
app.on('browser-window-created',(_,win)=>{
 win.webContents.on('console-message',(_,details)=>{if(details.level==='error')console.error(details.message?.slice(0,180))})
 win.webContents.on('preload-error',(_,file,e)=>console.error(file,e.message))
 win.webContents.on('did-finish-load',async()=>{
   try{
     const result=await win.webContents.executeJavaScript('({booted:!document.body.classList.contains("starting"),rows:document.querySelectorAll("#grid .row").length,version:document.querySelector("#appVersion").innerText,bridge:!!window.webkit?.messageHandlers?.account,hls:!!window.Hls})')
     console.log(result)
     if(fs.existsSync(path.join(__dirname,'guide.html')))fs.writeFileSync(path.join(__dirname,'status.json'),JSON.stringify(result))
     app.exit(result.booted&&result.rows>2&&result.version&&result.bridge&&result.hls?0:1)
   }catch(e){console.error(e);app.exit(1)}
 })
})
setTimeout(()=>app.exit(2),25000)
require(fs.existsSync(path.join(__dirname,'guide.html'))?'./main.cjs':'../.build/desktop/app/main.cjs')

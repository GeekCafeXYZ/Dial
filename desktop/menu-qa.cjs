const {app,session,dialog,shell}=require('electron')
const path=require('node:path'),fs=require('node:fs'),os=require('node:os')
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'dial-test-'))
app.setPath('userData',dir)
const log=(...m)=>fs.appendFileSync(path.join(__dirname,'../../../..','qa.log'),JSON.stringify(m)+'\n')
const file=path.join(dir,'client.json')
fs.writeFileSync(file,JSON.stringify({installed:{client_id:'test.apps.googleusercontent.com',client_secret:'fixture'}}))
let choices=0,launches=0
dialog.showOpenDialog=async()=>{choices++;return {canceled:false,filePaths:[file]}}
dialog.showErrorBox=(title,msg)=>log('error',title,msg)
const request=global.fetch
global.fetch=async url=>{
 if(String(url).startsWith('https://oauth2.googleapis.com/'))return Response.json({access_token:'fixture',refresh_token:'fixture',expires_in:3600})
 if(String(url).startsWith('https://youtube.googleapis.com/'))return Response.json({items:[]})
 throw Error('Offline test')
}
shell.openExternal=async raw=>{
 const u=new URL(raw)
 if(u.hostname!=='accounts.google.com')throw Error('Unexpected URL')
 launches++
 const cb=new URL(u.searchParams.get('redirect_uri'))
 cb.searchParams.set('state',u.searchParams.get('state'));cb.searchParams.set('code','fixture')
 await request(cb)
}
app.whenReady().then(()=>session.defaultSession.webRequest.onBeforeRequest((d,cb)=>cb({cancel:!d.url.startsWith('http://127.0.0.1:')&&!d.url.startsWith('data:')})))
let authShows=0,visits=0
app.whenReady().then(()=>{
 const rb=session.fromPartition('persist:rumble')
 rb.protocol.handle('https',req=>{
   const u=new URL(req.url)
   const page=html=>new Response(html,{headers:{'Content-Type':'text/html'}})
   if(u.origin==='https://auth.rumble.com')return page('<script>setTimeout(()=>location.href="https://rumble.com/account/channel/subscriptions?ok=1",500)</script>')
   if(u.origin!=='https://rumble.com')return new Response('',{status:404})
   if(u.pathname==='/account/channel/subscriptions'){
     if(!visits++)return Response.redirect('https://auth.rumble.com/',302)
     return page('<main><a href="/c/Example">Creator</a></main>')
   }
   if(u.pathname==='/c/Example/videos')return page('<script type="application/json">'+JSON.stringify({items:[{by:{name:'Example',relative_url:'/c/Example'},id:101,object_type:'video',title:'Show',duration:500,upload_date:'2025-01-01'}]})+'</script>')
   return page('')
 })
})
app.on('browser-window-created',(_,win)=>{
 const wc=win.webContents
 if(wc.session!==session.defaultSession){
   win.once('show',()=>{authShows++})
   return
 }
 wc.on('console-message',(_,d)=>{if(d.level==='error')log(d.message?.slice(0,150))})
 wc.once('did-finish-load',async()=>{
 try{
 const js=s=>wc.executeJavaScript(s,true)
 await js('new Promise(r=>{let t=setInterval(()=>{if(!document.body.classList.contains("starting")&&!busy){clearInterval(t);r(true)}},100)})')
 const delay=ms=>new Promise(r=>setTimeout(r,ms))
 const verify=async expression=>{
   for(let i=0;i<40;i++){
     if(await js(expression)){log('passed',expression);return}
     await delay(75)
   }
   throw Error('Failed '+expression+' '+await js("$('status').textContent+' '+$('rbStatus').textContent"))
 }
 win.show();win.focus();wc.focus()
 const click=async id=>{
   await js("$('"+id+"').scrollIntoView({block:'center',behavior:'instant'})")
   await delay(150)
   const [x,y,ok]=await js("(()=>{const b=$('"+id+"'),r=b.getBoundingClientRect(),x=r.x+r.width/2,y=r.y+r.height/2;return [x,y,b.contains(document.elementFromPoint(x,y))]})()")
   if(!ok)throw Error('Obscured '+id)
   const z=wc.getZoomFactor()
   for(const type of ['mouseMove','mouseDown','mouseUp'])wc.sendInputEvent({type,x:Math.round(x*z),y:Math.round(y*z),button:'left',clickCount:1})
 }
 const key=async keyCode=>{
   for(const type of ['keyDown','keyUp'])wc.sendInputEvent({type,keyCode})
   await delay(100)
 }
 await delay(1300)
 await click('accountButton')
 await verify("$('settings').open")
 await verify("!document.getElementById('importMac')&&$('rbStatus').textContent==='Add your Rumble subscriptions as channels.'")
 if(wc.getWebRTCIPHandlingPolicy()!=='disable_non_proxied_udp')throw Error('WebRTC policy missing')
 const originalCount=win.contentView.children.length
 const fullscreen=win.isFullScreen()
 await click('rbConnect')
 await verify("!rbBusy&&rumbleRows.length===1&&rumbleRows[0].videos[0][1]==='Show'")
 await verify("$('settings').open&&document.activeElement.id==='rbConnect'")
 if(!fullscreen||!win.isFullScreen()||win.contentView.children.length!==originalCount)throw Error('Settings fullscreen state changed')
 log('passed','returned to fullscreen Settings')
 await click('rbSync')
 await verify("!rbBusy&&$('rbStatus').textContent.startsWith('Updated')")
 if(authShows!==0||visits!==3)throw Error('Rumble login windows '+authShows+' visits '+visits)
 log('passed','Rumble auto-import and saved session')
 await js("$('settings').close()")
 await verify("!$('settings').open")
 await js("showGuideStyle(true)")
 const hover=async id=>{
   await delay(400)
   const [x,y]=await js("(()=>{const r=$('"+id+"').getBoundingClientRect();return [r.x+r.width/2,r.y+r.height/2]})()")
   const z=wc.getZoomFactor()
   for(let i=0;i<3;i++){
     wc.sendInputEvent({type:'mouseMove',x:Math.round(x*z)+i,y:Math.round(y*z),button:'left',clickCount:1})
     await delay(50)
   }
   await verify("$('"+id+"').matches(':hover')&&getComputedStyle($('"+id+"')).color==='rgb(23, 23, 26)'")
 }
 await hover('accountButton');await hover('restart')
 await js("showGuideStyle(false)")
 await click('accountButton');await verify("$('settings').open")
 await click('styleDirect');await verify("directGuide")
 await click('size-large');await verify("guideSizeChoice==='large'")
 await click('styleDial');await verify("!directGuide")
 await key('Tab');await verify("document.activeElement.id==='styleDirect'")
 await key('Enter');await verify("directGuide")
 await click('categoryColours');await verify("!categoryColours")
 await click('dialSummary');await verify("$('dialCard').open")
 await click('twManage');await verify("$('twSettings').open")
 await key('Escape');await verify("!$('twSettings').open&&$('settings').open")
 await click('ipManage');await verify("$('ipSettings').open")
 await click('ipDone');await verify("!$('ipSettings').open")
 await click('login');await verify("$('setup').open")
 if(choices||launches)throw Error('Unexpected setup prompt')
 await click('configure');await verify("googleReady&&!busy")
 await click('login');await verify("signed&&!busy&&$('settings').open")
 if(choices!==1||launches!==1)throw Error('Incorrect setup or sign-in count')
 log('passed','sign-in completed')
 app.exit(0)
 }catch(e){log(e.message);app.exit(1)}
 })
})
setTimeout(()=>{log('timeout');app.exit(2)},25000)
require('./main.cjs')

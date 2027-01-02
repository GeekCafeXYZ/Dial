'use strict'
const {app,BrowserWindow,WebContentsView,ipcMain,shell,dialog,Menu,safeStorage,session}=require('electron')
const path=require('node:path'),fs=require('node:fs'),http=require('node:http')
const {storage,persist,destination,bounds,permits,iptvMediaRequests}=require('./core.cjs')
const {createAccount}=require('./account.cjs')
const {providers}=require('./providers.cjs')
app.commandLine.appendSwitch('autoplay-policy','no-user-gesture-required')
const file=name=>path.join(__dirname,name)
const text=name=>fs.readFileSync(file(name),'utf8')
const prefs={sandbox:true,contextIsolation:true,nodeIntegration:false,webSecurity:true,backgroundThrottling:false}
const open=url=>shell.openExternal(url)
// Dial has no Cast targets. Don't start Chromium's LAN media discovery.
app.commandLine.appendSwitch('disable-features','MediaRouter,DialMediaRouteProvider,CastMediaRouteProvider')
const transfer=require('./backup.cjs')
let checkUpdates,win,server,view,store,layout={},kind='',url,services
if(!app.requestSingleInstanceLock())app.quit()
else{
 app.on('second-instance',()=>{win?.restore();win?.focus()})
 app.on('window-all-closed',()=>app.quit())
 app.on('before-quit',()=>{services?.stop();server?.close();closeView()})
 app.whenReady().then(start).catch(e=>{dialog.showErrorBox('Dial',e.message);app.quit()})
}
function send(name,value){if(win&&!win.isDestroyed())win.webContents.send('dial-event',name,value)}
function fit(){
 const size=win.getContentBounds(),zoom=win.webContents.getZoomFactor()
 if(view)view.setBounds(bounds(layout,size,zoom))
}
function scale(){
 const {width,height}=win.getContentBounds()
 const target=({compact:1600,large:1280,extra:1120})[store.get('size')]||1440
 win.webContents.setZoomFactor(Math.max(.68,Math.min(width/target,height*16/9/target,5)))
 fit();send('layout')
}
function closeView(){
 if(!view)return
 const old=view,previous=kind
 view=null;kind=''
 if(!win.isDestroyed())win.contentView.removeChildView(old)
 if(!old.webContents.isDestroyed())old.webContents.close()
 if(!win.isDestroyed()&&!win.webContents.isDestroyed()){
   win.webContents.focus()
   if(['tv','xbox','adultSite'].includes(previous))send('return',previous)
 }
}
function key(keyCode){
 if(!view)return
 for(const type of ['keyDown','keyUp'])view.webContents.sendInputEvent({type,keyCode})
}
function remote(k){
 if(k==='wide'||k==='account')return closeView()
 const value={select:'Enter',back:'Backspace',up:'Up',down:'Down',left:'Left',right:'Right',pause:'Space'}[k]
 if(value)key(value)
}
function input(e,k){
 if(k.type!=='keyDown')return
 if(k.key==='F11'){e.preventDefault();win.setFullScreen(!win.isFullScreen());return}
 if(!view)return
 if(['tv','xbox','adultSite'].includes(kind)){
   if(k.key==='Escape'){e.preventDefault();closeView()}
   return
 }
 const u=new URL(view.webContents.getURL()||'about:blank')
 if((kind==='youtube'&&u.hostname!=='www.youtube.com')||u.pathname.includes('signin'))return
 const action={Escape:'back',ArrowUp:'up',ArrowDown:'down',ArrowLeft:'left',ArrowRight:'right',Enter:'select'}[k.key]
 if(action||/^\d$/.test(k.key)){e.preventDefault();send(action?'action':'digit',action||k.key)}
}
async function show(target,data){
 closeView()
 const [type,address]=target
 const section=typeof data==='string'
 kind=type;layout=section?{wide:true}:data
 const partition='persist:'+({tv:'youtube',adultSite:'adult'}[kind]||kind)
 const current=view=new WebContentsView({webPreferences:{...prefs,partition}})
 const wc=view.webContents
 win.contentView.addChildView(view)
 current.setBackgroundColor('#000000')
 fit()
 if(section){send('section',kind);wc.focus()}
 else current.setVisible(!data.hidden)
 if(kind==='tv')wc.setUserAgent('Mozilla/5.0 (SMART-TV; LINUX; Tizen 10.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/150.0.0.0 TV Safari/537.36')
 wc.on('before-input-event',input)
 const restrict=(e,url)=>{if(!permits(type,url))e.preventDefault()}
 wc.on('will-navigate',restrict);wc.on('will-redirect',restrict)
 wc.setWindowOpenHandler(({url})=>{
   if(permits(type,url))wc.loadURL(url).catch(()=>{})
   return {action:'deny'}
 })
 wc.on('media-started-playing',()=>{if(view===current)send('playback',[type,true])})
 wc.on('media-paused',()=>{if(view===current)send('playback',[type,false])})
 wc.on('dom-ready',()=>{
   if(view!==current||!permits(type,wc.getURL()))return
   const here=new URL(wc.getURL())
   const run=code=>wc.executeJavaScript(code).catch(()=>{})
   if(type==='youtube'&&here.hostname==='www.youtube.com'&&here.pathname==='/watch')wc.insertCSS(text('watch.css')).catch(()=>{})
   if(type==='adult'&&here.pathname.startsWith('/embed/'))run(text('AdultPlayback.js')+'('+data.seconds+','+(Number(data.length)||0)+')')
   if(type==='tv'&&here.pathname.startsWith('/tv'))run(text('TVQuality.js'))
   if(type==='xbox'&&['www.xbox.com','xbox.com','play.xbox.com'].includes(here.hostname)){
     run(text('XboxPlayback.js'))
     wc.executeJavaScriptInIsolatedWorld(1001,[{code:'((preferred)=>{const window={webkit:{messageHandlers:{consoleChoice:{postMessage:name=>localStorage.setItem("dialConsole",name)}}}};'+text('Xbox.js')+'\n})(localStorage.getItem("dialConsole")||"")'}]).catch(()=>{})
   }
 })
 try{await wc.loadURL(address)}catch(e){
   if(view===current&&e.code!=='ERR_ABORTED'){closeView();send('notice','This channel could not load. Try again.')}
 }
}
async function lineup(data){
 if(persist(store,data)){if(data.startsWith('size:'))scale();return}
 if(data==='read'){
   scale()
   send('desktop',{automatic:fs.existsSync(path.join(process.resourcesPath,'app-update.yml'))})
   send('boot',[store.get('channels',[]),store.get('prefs',{}),store.get('live'),store.get('last',''),store.get('size','auto'),store.get('stations')||text('ca_stingray.m3u'),require('./categories.json'),app.getVersion()])
   return
 }
 if(data==='updates')return checkUpdates()
 if(data==='backup'||data==='restore')return backup(data==='restore')
 if(data==='return'||data?.close)return closeView()
 if(typeof data==='string'&&data.startsWith('remote:'))return remote(data.slice(7))
 if(/^channel:UC[\w-]{22}$/.test(data))return open('https://www.youtube.com/channel/'+data.slice(8)+'/videos')
 const target=destination(data)
 if(target)return show(target,data)
 if(data?.toggleVideo==='twitch'){
   const frame=win.webContents.mainFrame.frames.find(f=>f.url.startsWith('https://player.twitch.tv/'))
   if(frame)await frame.executeJavaScript(toggle,true)
 }else if(view&&(data.toggleVideo||data.toggleAdult))await view.webContents.executeJavaScript(toggle,true)
 else if(view&&data.rect&&layout.rect){layout=data;view.setVisible(!data.hidden);fit()}
}
const toggle='(()=>{const v=document.querySelector("video");if(v){if(v.paused)v.play();else v.pause()}})()'
let fileDialog=false
async function backup(restore){
 if(fileDialog)return
 fileDialog=true
 try{
   if(!restore){
     const data=transfer.portable(store)
     const r=await dialog.showSaveDialog(win,{title:'Back up guide and settings',defaultPath:'Dial-guide.json',filters:[{name:'Dial backup',extensions:['json']}]})
     if(!r.canceled)fs.writeFileSync(r.filePath,JSON.stringify(data),{mode:0o600})
     return
   }
   const r=await dialog.showOpenDialog(win,{properties:['openFile'],filters:[{name:'Dial backup',extensions:['json','plist']}]})
   if(r.canceled)return
   const data=transfer.load(r.filePaths[0])
   const fields=[data.channels&&data.channels.length+' YouTube channels',data.rumble&&data.rumble.rows.length+' Rumble channels',data.prefs&&'guide settings'].filter(Boolean)
   const choice=await dialog.showMessageBox(win,{message:'Import '+fields.join(', ')+'?',detail:'Matching data in this copy of Dial will be replaced. Sign-ins stay separate. The original file is unchanged.',buttons:['Cancel','Import'],cancelId:0,defaultId:0})
   if(choice.response!==1)return
   transfer.apply(store,data)
   closeView();win.webContents.reload()
 }catch{
   dialog.showErrorBox('Dial',restore?'Choose a valid Dial JSON or plist backup.':'Could not save the guide. Check your destination and try again.')
 }finally{fileDialog=false}
}
async function start(){
 app.setAppUserModelId('ca.geekcafe.dial')
 store=storage(path.join(app.getPath('userData'),'guide'),safeStorage)
 const assets=new Map(['/guide.html','/platform.js','/hls.min.js','/Dial.png','/DialChannels.png'].map(k=>[k,fs.readFileSync(file(k.slice(1)))]))
 server=http.createServer((req,res)=>{
   if(req.headers.host!==new URL(url).host||req.method!=='GET'||!assets.has(req.url)){res.writeHead(404);res.end();return}
   const mime=req.url.endsWith('.html')?'text/html; charset=utf-8':req.url.endsWith('.js')?'text/javascript':'image/png'
   res.writeHead(200,{'Content-Type':mime,'X-Frame-Options':'DENY','Referrer-Policy':'strict-origin-when-cross-origin','Cache-Control':'no-store',
     'Permissions-Policy':'local-network-access=(), local-network=(), loopback-network=()',
     'Content-Security-Policy':"default-src 'none'; script-src 'self' 'unsafe-inline' https://www.youtube.com https://s.ytimg.com; style-src 'self' 'unsafe-inline'; img-src data: https: 'self'; media-src blob: https:; worker-src blob:; frame-src https://www.youtube.com https://player.twitch.tv; connect-src https:; object-src 'none'; base-uri 'none'"})
   res.end(assets.get(req.url))
 })
 await new Promise((ok,no)=>server.once('error',no).listen(0,'127.0.0.1',ok))
 url='http://127.0.0.1:'+server.address().port+'/guide.html'
 win=new BrowserWindow({title:'Dial',backgroundColor:'#0c0e14',width:1366,height:768,minWidth:920,minHeight:600,autoHideMenuBar:true,fullscreen:true,icon:file('Dial.png'),webPreferences:{...prefs,preload:file('preload.cjs')}})
 const wc=win.webContents
 const media=iptvMediaRequests(wc),requests=wc.session.webRequest
 const https={urls:['https://*/*']}
 requests.onBeforeSendHeaders(https,media.before)
 requests.onHeadersReceived(https,media.received)
 requests.onCompleted(media.finish)
 requests.onErrorOccurred(media.finish)
 checkUpdates=require('./updates.cjs').updates(win)
 const account=createAccount({...store,open,dialog,win})
 services=providers(store,win,session,BrowserWindow,prefs,WebContentsView)
 ipcMain.handle('dial',async(event,name,data)=>{
   if(event.sender!==wc||event.senderFrame!==wc.mainFrame||event.senderFrame.url!==url)return {error:'Unexpected frame'}
   try{
     if(!['account','lineup','rumble','adultListings','twitch','iptv'].includes(name))throw Error('Unknown service.')
     const fn={account,lineup,...services}[name]
     if(typeof fn!=='function')throw Error('Unknown operation.')
     return {value:await fn(data)}
   }catch(e){return {error:e.message}}
 })
 wc.on('before-input-event',(e,k)=>{if(k.key==='F11'||k.key==='Escape'&&view&&!layout.rect)input(e,k)})
 wc.on('will-navigate',e=>e.preventDefault())
 wc.setWindowOpenHandler(({url})=>{
   if(/^https:\/\/(takeout\.google\.com|console\.cloud\.google\.com|dev\.twitch\.tv|www\.twitch\.tv|github\.com)\//.test(url))open(url)
   return {action:'deny'}
 })
 // Restrict guide embeds only. Xbox Remote Play has its own WebContents and session.
 wc.setWebRTCIPHandlingPolicy('disable_non_proxied_udp')
 wc.session.setPermissionCheckHandler(()=>false)
 wc.session.setPermissionRequestHandler((_,__,cb)=>cb(false))
 win.on('resize',scale)
 Menu.setApplicationMenu(Menu.buildFromTemplate([{label:'Dial',submenu:[
   {label:'Settings',accelerator:'CommandOrControl+,',click:()=>{if(['tv','xbox','adultSite'].includes(kind))closeView();send('settings')}},
   {label:'Back up guide',accelerator:'CommandOrControl+Shift+B',click:()=>backup(false)},
   {label:'Restore guide',accelerator:'CommandOrControl+Shift+R',click:()=>backup(true)},
   {label:'Return to guide',accelerator:'CommandOrControl+G',click:()=>{closeView();send('action','back')}},
   {label:'Check for updates',click:()=>checkUpdates()},{role:'quit'}]}, {role:'editMenu'}]))
 await win.loadURL(url)
}


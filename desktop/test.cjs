const {test}=require('node:test')
const assert=require('node:assert/strict')
const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),vm=require('node:vm')
const {storage,persist,destination,bounds,permits}=require('./core.cjs')
const {authorization,createAccount}=require('./account.cjs')
const {liveListing,epg}=require('../.build/desktop/app/providers.cjs')
const {twitchClient}=require('./twitch.cjs')
function temporary(t){
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'dial-check-'))
 t.after(()=>fs.rmSync(dir,{recursive:true,force:true,maxRetries:4}))
 return storage(dir,{isEncryptionAvailable:()=>true,encryptString:v=>Buffer.from(v),decryptString:b=>b.toString()})
}
test('Guide persists and clears independently from display preferences',t=>{
 const s=temporary(t)
 for(const v of ['prefs:{"cc":true}','last:abc','size:compact','live:{"checked":50}','[{"name":"News"}]'])assert.ok(persist(s,v))
 assert.equal(storage(s.dir).get('channels')[0].name,'News')
 assert.equal(s.get('last'),'abc')
 assert.equal(s.get('live').checked,50)
 assert.throws(()=>s.put('../invalid',{}))
 assert.equal(persist(s,'private-google:example'),false)
 s.clear();assert.equal(s.get('channels'),null);assert.equal(s.get('prefs').cc,true)
})
test('Player URLs, scheduled offsets, restart, Xbox and Discover',()=>{
 assert.equal(destination({video:'abcdefghijk',seconds:0})[1],'https://www.youtube.com/watch?v=abcdefghijk&t=0s')
 assert.match(destination({video:'abcdefghijk',seconds:123})[1],/t=123s$/)
 assert.equal(destination({video:'../../abc',seconds:0}),undefined)
 assert.equal(destination({rumble:'v1234',seconds:1})[0],'rumble')
 assert.equal(destination('youtubeTV')[0],'tv')
 assert.equal(destination('xbox')[0],'xbox')
 assert.equal(destination('creator:UC'+'z'.repeat(22))[0],'tv')
 assert.equal(destination('adult:../../bad'),undefined)
})
test('Remote player navigation is restricted to the intended providers',()=>{
 assert(permits('youtube','https://accounts.google.com/'))
 assert(permits('xbox','https://login.live.com/'))
 for(const url of ['http://youtube.com','https://youtube.com.invalid','https://user@youtube.com','file:///C:/','https://example.org'])assert(!permits('tv',url))
})
test('Preview bounds and fullscreen scale without overflow',()=>{
 const size={width:1920,height:1080}
 assert.deepEqual(bounds({rect:[8,10,600,300]},size,1.5),{x:12,y:15,width:900,height:450})
 assert.deepEqual(bounds({wide:true},size,1.5),{x:0,y:0,...size})
 assert.throws(()=>bounds({rect:[1,NaN,1,2]},size,1))
})
test('Google callback rejects wrong state then accepts the matching local response',async t=>{
 let ready
 const started=new Promise(r=>ready=r)
 const flow=authorization({client_id:'test'},'scope',async address=>ready(new URL(address)))
 t.after(flow.cancel)
 const start=await started
 assert.equal(start.origin,'https://accounts.google.com')
 const back=new URL(start.searchParams.get('redirect_uri'))
 assert.equal(back.hostname,'127.0.0.1')
 back.searchParams.set('code','example')
 assert.equal((await fetch(back)).status,400)
 back.searchParams.set('state',start.searchParams.get('state'))
 assert.equal((await fetch(back)).status,200)
 assert.equal((await flow.promise).code,'example')
})
test('Refresh is shared by concurrent API calls and sign out clears the session',async t=>{
 const s=temporary(t)
 s.save('client',{client_id:'test'});s.save('google','mock')
 const account=createAccount(s)
 let calls=0
 t.mock.method(global,'fetch',async url=>{
   if(url.includes('/token')){calls++;return Response.json({access_token:'mock',expires_in:3600})}
   assert(url.startsWith('https://youtube.googleapis.com/youtube/v3/videos?'))
   return Response.json({items:[]})
 })
 await Promise.all(Array.from({length:8},()=>account({op:'api',route:'videos',params:{id:'abcdefghijk'}})))
 assert.equal(calls,1)
 await assert.rejects(account({op:'api',route:'../other'}))
 await account({op:'logout'})
 assert.equal(await account({op:'status'}),false)
})
const twitchValid=(client_id='mock')=>Response.json({client_id,scopes:['user:read:follows','user:read:subscriptions'],expires_in:3600})
test('Twitch follow lookup attaches profile art',async t=>{
 const s=temporary(t)
 s.save('twitch',{client:'mock',access:'mock',expires:Date.now()+180000})
 t.mock.method(global,'fetch',async url=>url.endsWith('/validate')?twitchValid():Response.json({data:url.includes('/streams/')?[{id:'5',user_id:'1',user_login:'example'}]:[{id:'1',profile_image_url:'photo'}]}))
 const result=await twitchClient(s)({op:'live',paid:false,extra:''})
 assert.equal(result.streams[0].icon,'photo')
})
test('Rumble listings verify owner and live status',()=>{
 const row={object_type:'video',by:{relative_url:'/c/test'},visibility:'public',id:45,title:'Example',live:true,livestream_status:2}
 const html=()=>'<script type="application/json">'+JSON.stringify({items:[row]})+'</script>'
 assert.equal(liveListing(html(),'/c/test').key,'v19')
 assert.equal(liveListing(html(),'/c/mismatch'),null)
 row.live=false
 assert.equal(liveListing(html(),'/c/test').key,'')
})
test('Packaged guide scripts parse together and contain no Mac-only player origin',()=>{
 const base=path.resolve('../.build/desktop/app')
 const html=fs.readFileSync(path.join(base,'guide.html'),'utf8')
 assert(!html.includes('ca.dforward.dial'))
 assert(html.includes('/platform.js')&&html.includes('playStream(video,sources[i],true)'))
 new vm.Script(fs.readFileSync(path.join(base,'platform.js'),'utf8')+'\n'+html.split('<script>')[1].split('</script>')[0])
})
test('EPG subprocess returns a complete response and rejects invalid file paths',async t=>{
 const guide=epg(temporary(t))
 t.after(guide.stop)
 let result=await guide.iptv({action:'direct',ids:[],revision:1})
 while(!result.finished)result=await guide.iptv({action:'next',revision:1})
 assert.equal(result.success,true)
 assert.equal(await guide.iptv({action:'playlist',file:'../bad.m3u',text:'bad'}),'unknown')
})

test('Only explicit Google setup opens a file picker, and setup survives a restart',async t=>{
 const s=temporary(t)
 let prompts=0
 const clientFile=path.join(s.dir,'client.json')
 const dialog={showOpenDialog:async()=>{prompts++;return {filePaths:[clientFile]}}}
 const first=createAccount({...s,dialog})
 assert.equal(await first({op:'configured'}),false)
 await assert.rejects(first({op:'login'}),/Complete Google setup/)
 assert.equal(prompts,0)
 fs.writeFileSync(clientFile,'{"web":{}}')
 await assert.rejects(first({op:'configure'}),/Desktop application/)
 fs.writeFileSync(clientFile,'\uFEFF'+JSON.stringify({installed:{client_id:'sample.apps.googleusercontent.com',client_secret:'test'}}))
 await first({op:'configure'})
 const request=global.fetch
 let browser=0
 const second=createAccount({...s,dialog,win:{focus(){}},open:async raw=>{
   browser++
   const url=new URL(raw)
   assert.equal(url.hostname,'accounts.google.com')
   const back=new URL(url.searchParams.get('redirect_uri'))
   back.searchParams.set('state',url.searchParams.get('state'));back.searchParams.set('code','test')
   await request(back)
 }})
 t.mock.method(global,'fetch',async()=>Response.json({access_token:'test',refresh_token:'test',expires_in:3600}))
 assert.equal(await second({op:'configured'}),true)
 await second({op:'login'})
 assert.equal(prompts,2)
 assert.equal(browser,1)
 assert.equal(await second({op:'status'}),true)
})
test('Expired Google grant allows reconnect without losing the guide',async t=>{
 const s=temporary(t)
 s.save('client',{client_id:'test'});s.save('google','test');s.put('channels',[{name:'Saved'}])
 const account=createAccount(s)
 t.mock.method(global,'fetch',async()=>Response.json({error:'invalid_grant'},{status:400}))
 await assert.rejects(account({op:'api',route:'subscriptions',params:{}}),/Sign in again/)
 assert.equal(await account({op:'status'}),false)
 assert.equal(await account({op:'configured'}),true)
 assert.equal(s.get('channels')[0].name,'Saved')
})

const transfer=require('../.build/desktop/app/backup.cjs')
const channels=[{id:'UC'+'a'.repeat(22),name:'Fixture',videos:[['abcde123456','Show',1200,null,'age']]}]
test('Portable backup transfers subscriptions and settings without credentials or stream URLs',t=>{
 const source=temporary(t),target=temporary(t)
 source.put('channels',channels)
 source.put('prefs',{guideStyle:'direct',ipSelected:['ca.m3u'],cc:false,token:'secret'})
 source.put('rumble',{rows:[{path:'/c/example',name:'Test',videos:[['rb:v123','Title',625,null,'rumble',0,null,null,'secret']]}]})
 source.save('google','secret')
 source.put('size','extra')
 const data=JSON.stringify(transfer.portable(source))
 assert(!data.includes('secret'))
 transfer.apply(target,transfer.decode(Buffer.from(data)))
 assert.deepEqual(target.get('channels'),channels)
 assert.deepEqual(target.get('prefs'),{guideStyle:'direct',ipSelected:['ca.m3u'],cc:false})
 assert.equal(target.get('size'),'extra')
 assert.equal(target.get('rumble').rows[0].videos[0].length,8)
 assert.equal(target.read('google'),null)
})
test('Reads native Mac preferences, Mac guide backups, and Windows preview arrays',()=>{
 const raw=JSON.stringify(channels)
 const mac=require('plist').build({channels:raw,guidePrefs:'{"guideStyle":"direct"}',guideSize:'large'})
 const data=transfer.decode(Buffer.from(mac))
 assert.equal(data.prefs.guideStyle,'direct')
 assert.equal(data.size,'large')
 for(const text of [mac,raw,require('plist').build({channels:raw})])assert.deepEqual(transfer.decode(Buffer.from(text)).channels,channels)
})
test('Rejects corrupt backups and ignores unknown settings and credential keys',()=>{
 for(const value of [[],[...channels,...channels],[{...channels[0],videos:[[null,'test',12]]}],{channels:'no'}])
   assert.throws(()=>transfer.decode(Buffer.from(JSON.stringify(value))))
 const clean=transfer.decode(Buffer.from(JSON.stringify({channels,'private-google':'invalid',prefs:{hidden:4},format:'dial-guide-2'})))
 assert.deepEqual(clean,{channels,prefs:{}})
})
test('Shared gamepad mapping routes category, selection, dialer and Discover return',()=>{
 const trace=[],pad={id:'Xbox',axes:[0,0],buttons:Array.from({length:16},()=>({pressed:false}))}
 let frame,emit
 const ctx={document:{addEventListener(){}},window:{dialEvents:f=>emit=f,webkit:{messageHandlers:{lineup:{postMessage:x=>trace.push(x)}}}},
   performance,navigator:{getGamepads:()=>[pad]},padStatus(){},padAction:x=>trace.push(x),requestAnimationFrame:f=>frame=f}
 vm.runInNewContext(fs.readFileSync('../.build/desktop/app/platform.js','utf8'),ctx)
 for(const i of [4,5,0,8,8]){
   if(trace.length===4)emit('section','tv')
   pad.buttons[i].pressed=true;frame()
   pad.buttons[i].pressed=false;frame()
 }
 assert.deepEqual(trace,['previous','next','select','dialer','return'])
})
test('Signed updater waits for approval before downloading and restarting',async()=>{
 const calls=[]
 let answer=1
 const u={on(){},async checkForUpdates(){return {isUpdateAvailable:true,updateInfo:{version:'2.0.1'}}},
   async downloadUpdate(){calls.push('download')},quitAndInstall(){calls.push('restart')}}
 const clock=()=>({unref(){}})
 const context={module:{},process:{resourcesPath:'fixture'},setInterval:clock,setTimeout:clock,require(id){
   if(id==='electron')return {app:{isPackaged:true},dialog:{showMessageBox:async()=>({response:answer})}}
   if(id==='node:fs')return {existsSync:()=>true}
   if(id==='node:path')return path
   if(id==='electron-updater')return {autoUpdater:u}
   throw Error(id)
 }}
 vm.runInNewContext(fs.readFileSync('updates.cjs','utf8'),context)
 const check=context.module.exports.updates({isDestroyed:()=>false,setProgressBar(){}})
 await check()
 assert.deepEqual(calls,[])
 assert.equal(u.autoDownload,false)
 assert.equal(u.autoInstallOnAppQuit,false)
 answer=0
 await check()
 assert.deepEqual(calls,['download','restart'])
})
test('Provider extraction and playback scripts parse in their runtime contexts',()=>{
 const read=name=>fs.readFileSync(path.resolve('../.build/desktop/app',name),'utf8')
 new vm.Script('((expectedPage)=>{'+read('listings.js')+'\n})("1")')
 for(const file of ['Rumble.js','XboxPlayback.js','TVQuality.js'])new vm.Script(read(file))
 new vm.Script(read('AdultPlayback.js')+'(0,300)')
})

test('Twitch waits through pending and slow responses and saves approved sign-in',async t=>{
 const store=temporary(t),tw=twitchClient(store)
 const client='fixtureclient123'
 const replies=[
   {device_code:'fixture',user_code:'ABCD',interval:5,expires_in:900},
   {status:400,message:'authorization_pending'},
   {status:400,message:'slow_down'},
   {access_token:'accepted',refresh_token:'renew',expires_in:3600}
 ]
 t.mock.method(global,'fetch',async()=>{
   const data=replies.shift()
   return Response.json(data,{status:data.status||200})
 })
 assert.equal((await tw({op:'start',client})).code,'ABCD')
 assert.equal((await tw({op:'poll'})).slow,false)
 assert.equal((await tw({op:'poll'})).slow,true)
 assert.equal((await tw({op:'poll'})).connected,true)
 assert.equal((await twitchClient(store)({op:'status'})).connected,true)
 assert.equal(store.read('twitch').refresh,'renew')
})

test('Concurrent Twitch refreshes rotate the credential once and preserve the new one',async t=>{
 const s=temporary(t),tw=twitchClient(s)
 s.save('twitch',{client:'mock',access:'old',refresh:'once',expires:0})
 let calls=0
 t.mock.method(global,'fetch',async (url,options)=>{
   if(url.endsWith('/token')){
     calls++
     assert.equal(options.body.get('refresh_token'),'once')
     return Response.json({access_token:'new',refresh_token:'second',expires_in:3600})
   }
   if(url.endsWith('/validate'))return options.headers.Authorization==='OAuth old'?new Response(null,{status:401}):twitchValid()
   assert.equal(options.headers.Authorization,'Bearer new')
   return Response.json({data:url.includes('/users?')?[{id:'1',display_name:'Test'}]:[]})
 })
 await Promise.all([tw({op:'live'}),tw({op:'live'})])
 assert.equal(calls,1)
 assert.equal(s.read('twitch').refresh,'second')
})
test('Twitch handles a temporary outage, code expiry, and a revoked login',async t=>{
 const s=temporary(t),tw=twitchClient(s)
 const client='fixtureclient123'
 const replies=[{device_code:'fixture',user_code:'TEST',expires_in:900},{status:503},{status:400,message:'invalid device code'},{status:401},{status:400,message:'Invalid refresh token'}]
 t.mock.method(global,'fetch',async()=>{
   const data=replies.shift()
   return Response.json(data,{status:data.status||200})
 })
 await tw({op:'start',client})
 assert.equal((await tw({op:'poll'})).retrying,true)
 await assert.rejects(tw({op:'poll'}),/expired/)
 s.save('twitch',{client,access:'old',refresh:'revoked',expires:0})
 assert.equal((await tw({op:'live'})).reconnect,true)
})
test('Packaged Twitch dialog retains its code until approval and then loads the live guide',async t=>{
 const store=temporary(t),client='publicclient123'
 const tw=require('../.build/desktop/app/twitch.cjs').twitchClient(store)
 const elements={},timers=[]
 const $=id=>elements[id]??=( {value:'',setAttribute(){}} )
 const html=fs.readFileSync('../.build/desktop/app/guide.html','utf8')
 const code=html.slice(html.indexOf('let twitchEnabled='),html.indexOf('function closeTwitch()'))
 let updates=0
 const context={$,window:{webkit:{messageHandlers:{twitch:{postMessage:tw}}}},twFilter:{paid:false,extra:''},
   setInterval(){},setTimeout(fn,ms){timers.push({fn,ms});return timers.length},clearTimeout(){},
   updateLive(){updates++},broadcasts:[],sec:()=>123,fmt:()=>''}
 vm.createContext(context)
 vm.runInContext(code,context)
 const replies=[{device_code:'dev',user_code:'TEST',interval:5,expires_in:600},
   {status:400,message:'authorization_pending'},{access_token:'test',refresh_token:'test',expires_in:3600},
   {client_id:client,scopes:['user:read:follows'],expires_in:3600},
   {data:[{id:'1',display_name:'Example'}]},
   {data:[{id:'2',user_id:'3',user_login:'creator',user_name:'Creator',title:'Live',started_at:'2026-12-31T00:00:00Z'}]},
   {data:[{id:'3',profile_image_url:'logo'}]}]
 t.mock.method(global,'fetch',async()=>{
   const data=replies.shift()
   return Response.json(data,{status:data.status||200})
 })
 await context.twitchAction('status')
 $('twClient').value=client
 await $('twStart').onclick()
 assert.equal($('twCode').textContent,'TEST')
 assert.equal(timers[0].ms,5000)
 await timers.shift().fn()
 assert.equal($('twCodeBox').hidden,false)
 assert.equal($('twStatus').textContent,'Waiting for Twitch approval…')
 await timers.shift().fn()
 assert.equal($('twCodeBox').hidden,true)
 assert.equal($('twAccount').hidden,false)
 assert.match($('twStatus').textContent,/1 live on Twitch/)
 assert.equal(updates,1)
})

const {syncRumble,subscriptions,allowed}=require('./rumble-session.cjs')
const {EventEmitter}=require('node:events')
function mockRumble(interactive){
 const win=new EventEmitter(),wc=new EventEmitter(),events=[]
 let url='',visible=false,closed=false,reads=0
 win.contentView={addChildView(){visible=true},removeChildView(){visible=false}}
 win.webContents={isDestroyed:()=>false,focus:()=>events.push('focus'),send:(_,event)=>events.push(event)}
 win.getContentBounds=()=>({width:1400,height:800})
 class WebContentsView{
   constructor(options){assert.equal(options.webPreferences.partition,'persist:rumble');this.webContents=wc}
   setBounds(rect){assert.equal(rect.width,1400)}
 }
 wc.isDestroyed=()=>false;wc.close=()=>wc.emit('destroyed');wc.focus=()=>{}
 win.isDestroyed=()=>closed
 win.destroy=()=>{closed=true;win.emit('closed')}
 wc.setWindowOpenHandler=()=>{}
 wc.isLoadingMainFrame=()=>false
 wc.getURL=()=>url
 wc.loadURL=async()=>{}
 wc.executeJavaScriptInIsolatedWorld=async()=>{
   reads++
   return {rows:[{path:'/c/One'}]}
 }
 wc.session={cookies:{flushStore:async()=>{}}}
 const promise=syncRumble({parent:win,WebContentsView,interactive,previous:[],script:'fixture',prefs:{}})
 return {promise,win,wc,events,visible:()=>visible,reads:()=>reads,visit:u=>{url=u;wc.emit('did-finish-load');wc.emit('did-stop-loading')}}
}
test('Rumble interactive login automatically imports once after the account redirect',async()=>{
 const s=mockRumble(true)
 s.visit('https://auth.rumble.com/?redirect_uri=abc')
 assert(s.visible());assert.equal(s.reads(),0)
 s.visit('https://rumble.com/account/channel/subscriptions/?from=login')
 assert.equal((await s.promise).rows.length,1)
 assert.equal(s.reads(),1);assert(!s.visible())
 assert.deepEqual(s.events,['focus','rumbleSignedIn'])
 assert.equal(s.win.isDestroyed(),false)
 assert.equal(s.win.listenerCount('resize'),0)
})
test('Rumble recognizes existing sessions without showing sign-in and never prompts during background refresh',async()=>{
 const s=mockRumble(true)
 s.visit('https://rumble.com/account/channel/subscriptions')
 await s.promise;assert(!s.visible());assert.equal(s.reads(),1);assert.deepEqual(s.events,['rumbleSignedIn'])
 const expired=mockRumble(false)
 expired.visit('https://auth.rumble.com/')
 await assert.rejects(expired.promise,/Sign in/)
 assert(!expired.visible());assert.equal(expired.reads(),0)
})
test('Rumble cancels safely and only extracts from the account page',async()=>{
 const s=mockRumble(true)
 s.visit('https://auth.rumble.com/')
 s.win.destroy()
 await assert.rejects(s.promise,/cancelled/)
 assert.equal(s.reads(),0)
 assert.equal(allowed('https://accounts.google.com/'),true)
 assert.equal(allowed('https://rumble.com.example.org/'),false)
 assert.equal(subscriptions('https://auth.rumble.com/account/channel/subscriptions'),false)
})

test('Escape dismisses only Rumble and leaves the host guide alive',async()=>{
 const s=mockRumble(true)
 s.visit('https://auth.rumble.com/')
 s.wc.emit('before-input-event',{preventDefault(){}},{type:'keyDown',key:'Escape'})
 await assert.rejects(s.promise,/cancelled/)
 assert(!s.visible());assert(!s.win.isDestroyed());assert.deepEqual(s.events,['focus'])
})
test('Twitch validates stale timestamps once and preserves a valid session on Helix 401',async t=>{
 const s=temporary(t),tw=twitchClient(s)
 s.save('twitch',{client:'mock',access:'old',refresh:'once',expires:0})
 let checks=0,deny=false
 t.mock.method(global,'fetch',async url=>{
   if(url.endsWith('/validate')){checks++;return twitchValid()}
   assert.ok(url.includes('/helix/'))
   if(deny)return new Response(null,{status:401})
   return Response.json({data:url.includes('/users?')?[{id:'1',display_name:'Test'}]:[]})
 })
 for(let i=0;i<2;i++)assert.equal((await tw({op:'live'})).name,'Test')
 assert.equal(checks,1)
 deny=true
 await assert.rejects(tw({op:'live'}),/sign-in was kept/)
 assert.equal(checks,2)
 assert.equal(s.read('twitch').refresh,'once')
})
test('Twitch retries saving rotated credentials without spending another token',async t=>{
 const s=temporary(t)
 s.save('twitch',{client:'mock',access:'old',refresh:'once',expires:0})
 let locked=true,calls=0
 const tw=twitchClient({...s,save(...args){
   if(locked)throw Error('locked')
   s.save(...args)
 }})
 t.mock.method(global,'fetch',async (url,options)=>{
   if(url.endsWith('/validate'))return options.headers.Authorization==='OAuth old'?new Response(null,{status:401}):twitchValid()
   if(url.endsWith('/token')){
     calls++
     return Response.json({access_token:'new',refresh_token:'second',expires_in:3600})
   }
   assert.equal(options.headers.Authorization,'Bearer new')
   return Response.json({data:url.includes('/users?')?[{id:'1',display_name:'Test'}]:[]})
 })
 await assert.rejects(tw({op:'live'}),/locked/)
 locked=false
 await tw({op:'live'})
 assert.equal(s.read('twitch').refresh,'second')
 await twitchClient(s)({op:'live'})
 assert.equal(calls,1)
})
test('IPTV media requests follow redirects across providers and stay anonymous',()=>{
 const frame={},hooks=require('./core.cjs').iptvMediaRequests({mainFrame:frame,isDestroyed:()=>false})
 const request={frame,id:1,method:'GET',resourceType:'xhr',url:'https://station.example:8443/live.m3u8',
   requestHeaders:{Accept:'application/x-dial-iptv, */*',Cookie:'test',Authorization:'test'},
   responseHeaders:{'access-control-allow-origin':['https://station.example'],'Access-Control-Allow-Credentials':['true'],'Content-Type':['application/x-mpegURL']}}
 function run(fn,extra={}){
   let result
   fn({...request,...extra},r=>{result=r})
   return result
 }
 for(const extra of [{frame:{}},{method:'POST'},{resourceType:'subFrame'},{url:'http://station.example/test.m3u8'},{requestHeaders:{Accept:'*/*'}}]){
   assert.deepEqual(run(hooks.before,extra),{})
   assert.deepEqual(run(hooks.received),{})
 }
 assert.deepEqual(run(hooks.before),{requestHeaders:{Accept:'*/*'}})
 const redirected={url:'https://cdn.example/segment/42',requestHeaders:{accept:'*/*',cookie:'test'}}
 assert.deepEqual(run(hooks.before,redirected),{requestHeaders:{accept:'*/*'}})
 assert.deepEqual(run(hooks.received,redirected),{responseHeaders:{'Access-Control-Allow-Origin':['*'],'Content-Type':['application/x-mpegURL']}})
 assert.deepEqual(run(hooks.received,{id:2}),{})
 hooks.finish(request)
 assert.deepEqual(run(hooks.received),{})
})
test('IPTV prefers hls.js even when native HLS is advertised, leaving other sources alone',()=>{
 const source=fs.readFileSync(path.join(__dirname,'platform.js'),'utf8')
 class Hls{
   static isSupported(){return true}
   static Events={ERROR:'error'}
   constructor(config){this.config=config}
   on(){}
   loadSource(url){this.url=url}
   attachMedia(){}
 }
 const context={window:{Hls},Hls}
 vm.runInNewContext(source.slice(source.indexOf('function playStream('),source.indexOf('// Activate the focused control')),context)
 const url='https://example.org/live.m3u8',video={canPlayType:()=> 'maybe'}
 context.playStream(video,url)
 assert.equal(video.src,url)
 context.playStream(video,url,true)
 assert.equal(video.dialHls.url,url)
 const xhr={open(){},setRequestHeader(k,v){this[k]=v}}
 video.dialHls.config.xhrSetup(xhr,url)
 assert.equal(xhr.withCredentials,false)
 assert.equal(xhr.Accept,'application/x-dial-iptv, */*')
})
test('IPTV scans due channels daily, retries alternates and restores recovered channels manually',async()=>{
 const html=fs.readFileSync(path.join(__dirname,'guide.html'),'utf8')
 const rows=[['recovered','bad','good'],['broken','bad'],['manual','bad'],['playing','bad']].map(([id,...urls])=>({id,stream:{urls}}))
 const elements={},calls=[]
 let now=1800000000000
 const ctx=vm.createContext({ipRows:rows,channels:rows,index:3,active:true,hiddenIds:new Set(['manual']),
   $:id=>elements[id]??={},window:{navigator:{onLine:true},setTimeout,clearTimeout,addEventListener(){}},
   setInterval(){},AbortController,Date:{now:()=>now},guide(){},preferences(){}})
 vm.runInContext(html.slice(html.indexOf('let ipAutoHide='),html.indexOf('function ipHideLabel()')),ctx)
 ctx.probeIPStream=async url=>{calls.push(url);return url==='good'?'available':'unavailable'}
 await vm.runInContext("ipAutoHide=true;ipHidden.add('recovered');scanIPTV()",ctx)
 assert.deepEqual([...vm.runInContext('ipHidden',ctx)],['broken'])
 assert.equal(calls.length,4)
 now+=86400000-1
 await ctx.scanIPTV()
 assert.equal(calls.length,4)
 now++
 await ctx.scanIPTV()
 assert.equal(calls.length,8)
 rows[1].stream.urls=['good']
 await elements.ipScanNow.onclick()
 assert.equal(vm.runInContext('ipHidden.size',ctx),0)
 assert.equal(calls.length,12)
 ctx.ipGuideLabel=()=>{}
 vm.runInContext("ipHidden.add('recovered')",ctx)
 const retries=[]
 ctx.probeIPStream=async url=>{retries.push(url);return url==='good'?'available':'limited'}
 await ctx.scanIPTV(true,true)
 assert.equal(retries.length,6)
 assert.equal(vm.runInContext('ipHidden.size',ctx),0)
 assert.match(elements.ipScanStatus.textContent,/1 unconfirmed/)
 ctx.window.navigator.onLine=false
 await ctx.scanIPTV(true)
 assert.equal(calls.length,12)
 assert.equal(elements.ipScanNow.disabled,true)
})
test('guide toolbar shares the manual IPTV refresh and tracks its progress',()=>{
 const html=fs.readFileSync(path.join(__dirname,'guide.html'),'utf8')
 const elements={},calls=[]
 const $=id=>elements[id]??={setAttribute(){}}
 const ctx=vm.createContext({$,refreshIPTV:(...args)=>calls.push(args),ipSelected:[],ipScan:null,ipPhase:'',ipHideMissing:false,ipMissing:new Set(),ipLastUpdate:0})
 vm.runInContext(html.slice(html.indexOf('function toolbarProgress('),html.indexOf('function ipFilter(')),ctx)
 vm.runInContext(html.split('\n').find(line=>line.startsWith("$('guideUpdate').onclick")),ctx)
 const b=$('guideUpdate'),bar=$('ipProgress')
 bar.hidden=true
 ctx.ipGuideLabel()
 assert.equal(b.disabled,true)
 ctx.ipSelected.push('ca.m3u')
 ctx.ipGuideLabel()
 assert.equal(b.disabled,false)
 assert.equal(b.onclick,$('ipRefresh').onclick)
 b.onclick()
 assert.deepEqual(calls,[[true,true]])
 ctx.ipPhase='Updating'
 bar.hidden=true
 ctx.ipGuideLabel()
 assert.equal(b.textContent,'Updating…')
 assert.ok(b.disabled&&$('ipRefresh').disabled)
 Object.assign(bar,{hidden:false,hasAttribute:()=>true,value:12,max:200})
 ctx.ipGuideLabel()
 assert.equal(b.textContent,'Guide 12/200')
 assert.equal(ctx.toolbarProgress('Live','1000/2000'),'Live 50%')
 ctx.ipPhase='Complete'
 ctx.ipGuideLabel()
 assert.equal(b.textContent,'Update guide')
 assert.equal(b.disabled,false)
 ctx.ipScan={fromGuide:true,done:2,stations:[1,2,3]}
 ctx.ipGuideLabel()
 assert.equal(b.textContent,'Scan 2/3')
 assert.equal(b.disabled,true)
 assert.match(html,/if\(ipAutoHide\)scanIPTV\(manual,manual\)/)
})
test('supplemental XMLTV matches Canadian station feeds without mixing cities',()=>{
 const {parse}=require('./community.cjs')
 const ids=new Set(['CBCTelevision.ca@CBUTDT','CBCTelevision.ca@CBLTDT','IciRadioCanadaTele.ca@CBFTDT'])
 const xml='<tv><channel id="1"><display-name>CBC Vancouver HD</display-name></channel><channel id="2"><display-name>CBFT-DT</display-name></channel>'+
 '<programme channel="1" start="20270102010000 -0800" stop="20270102020000 -0800"><title>West &amp; East</title><desc>News</desc></programme>'+
 '<programme channel="2" start="20270102090000 +0000" stop="20270102100000 +0000"><title>Montréal</title></programme></tv>'
 const now=Date.parse('2027-01-02T09:00:00Z')/1000
 const {rows}=parse(xml,'ca',ids,now)
 assert.deepEqual(rows['CBCTelevision.ca@CBUTDT'][0],[now,now+3600,'West & East',[],'News'])
 assert.equal(rows['CBCTelevision.ca@CBLTDT'],undefined)
 assert.equal(rows['IciRadioCanadaTele.ca@CBFTDT'][0][2],'Montréal')
})
test('Pluto XML artwork stays scoped to the selected region and ignores non-HTTPS links',()=>{
 const {parse}=require('./community.cjs')
 const xml='<tv><channel id="abc"><icon src="https://images.pluto.tv/logo.png"/></channel><channel id="def"><icon src="file:///private"/></channel></tv>'
 const ids=new Set(['PlutoTV/ca#abc','PlutoTV/ca#def'])
 assert.deepEqual(parse(xml,'PlutoTV/ca',ids,0).icons,{'PlutoTV/ca#abc':'https://images.pluto.tv/logo.png'})
 assert.deepEqual(parse(xml,'PlutoTV/us',ids,0).icons,{})
})

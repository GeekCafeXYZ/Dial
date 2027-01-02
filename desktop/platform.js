// Loaded in the local guide only. Provider views have no IPC bridge.
let section='',number='',numberTimer,repeatAt=0,pressed=new Set(),viewStart=0,held=false,lastPad=''
function send(payload){return window.webkit.messageHandlers.lineup.postMessage(payload)}
window.dialEvents((name,value)=>{
 if(name==='desktop'){
   if(!value.automatic)document.querySelector('.settingsHead button').textContent='View releases…'
 }
 if(name==='boot')boot(...value)
 if(name==='settings'&&!document.querySelector('dialog[open]')){
   if(document.body.classList.contains('wide'))setCinema(false)
   $('accountButton').click()
 }
 if(name==='rumbleSignedIn'){
   if(!$('settings').open)$('settings').showModal()
   $('rbStatus').textContent='Signed in. Syncing followed channels…'
   $('rumbleCard').scrollIntoView({block:'nearest'})
 }
 if(name==='section')section=value
 if(name==='return'){
   section=''
   if(value==='xbox')xboxReturned()
   else tvReturned()
 }
 if(name==='playback')reportPlayback(...value)
 if(name==='notice')$('notice').textContent=value
 if(name==='action')padAction(value)
 if(name==='digit')dialDigit(value)
 if(name==='layout'){sizeDirectGuide();layoutPage()}
})
function dialDigit(key){
 if(section||numberBlocked())return
 const label=document.getElementById('channelNumberOverlay')
 clearTimeout(numberTimer)
 if(key==='Backspace')number=number.slice(0,-1)
 else if(key!=='Enter')number=(number+key).slice(0,5)
 label.textContent=number;label.hidden=!number
 if(!number)return
 numberTimer=setTimeout(()=>{
   const result=tuneNumber(number);number=''
   label.textContent=result;label.hidden=!result
   numberTimer=setTimeout(()=>label.hidden=true,1200)
 },key==='Enter'?0:1100)
}
document.addEventListener('keydown',e=>{
 if(section||e.ctrlKey||e.altKey||e.metaKey||numberBlocked())return
 if(/^\d$/.test(e.key)||number&&['Backspace','Enter'].includes(e.key)){
   e.stopImmediatePropagation();e.preventDefault()
   if(!e.repeat)dialDigit(e.key)
 }
},true)
function gamepad(){
 requestAnimationFrame(gamepad)
 const g=Array.from(navigator.getGamepads()).find(Boolean)
 if(!g){
   if(lastPad){padStatus('');lastPad='';pressed.clear();viewStart=0}
   return
 }
 if(lastPad!==g.id){lastPad=g.id;padStatus(/xbox/i.test(g.id)?'Xbox controller':'Controller')}
 const now=performance.now(),down=i=>g.buttons[i]?.pressed
 if(section==='xbox'){
   if(down(8)&&down(9)){
     if(!viewStart)viewStart=now
     if(now-viewStart>1200&&!held){held=true;send('return')}
   }else{viewStart=0;held=false}
   return
 }
 const actions=['select','back','restart','live','previous','next','pageUp','pageDown','view','wide','captions','pause','up','down','left','right']
 const next=new Set(actions.filter((_,i)=>down(i)))
 const [x,y]=g.axes
 if(Math.max(Math.abs(x),Math.abs(y))>.55)next.add(Math.abs(x)>Math.abs(y)?x>0?'right':'left':y>0?'down':'up')
 const route=k=>section?send('remote:'+k):padAction(k)
 if(next.has('view')){
   if(!pressed.has('view')){viewStart=now;held=!!section;if(section)send('return')}
   if(!held&&now-viewStart>=550){held=true;route('account')}
 }else if(pressed.has('view')&&!held)route('dialer')
 for(const k of next){
   if(k==='view')continue
   const repeat=['up','down','left','right','pageUp','pageDown'].includes(k)
   if(!pressed.has(k)||repeat&&now>=repeatAt){
     route(k);repeatAt=now+(pressed.has(k)?110:360)
   }
 }
 pressed=next
}
requestAnimationFrame(gamepad)
function playStream(video,url,iptv=false,probe=false){
 video.dialHls?.destroy()
 // Native HLS detection can succeed even when IPTV redirects fail.
 if(!window.Hls?.isSupported()||(!iptv&&video.canPlayType('application/vnd.apple.mpegurl'))){
   video.src=url;return
 }
 const config=probe?{startLevel:0,maxBufferLength:1,maxMaxBufferLength:2,enableWorker:false}:{maxBufferLength:30}
 if(iptv)config.xhrSetup=(xhr,src)=>{
   xhr.open('GET',src,true)
   xhr.withCredentials=false
   xhr.setRequestHeader('Accept','application/x-dial-iptv, */*')
 }
 const h=video.dialHls=new Hls(config)
 h.on(Hls.Events.ERROR,(_,e)=>{
   if(video.dialHls!==h)return
   if(iptv&&e.response?.code===429){
     const value=e.networkDetails?.getResponseHeader?.('Retry-After')
     const seconds=Number(value)||((Date.parse(value)-Date.now())/1000)||30
     video.onRateLimit?.(seconds)
     if(probe)return
   }
   if(e.fatal)video.onerror?.()
 })
 h.loadSource(url);h.attachMedia(video)
}

// Activate the focused control before the guide handles Enter as gamepad Select.
// Arrow keys still use the TV guide's directional navigation.
document.addEventListener('keydown',event=>{
 if(section||event.ctrlKey||event.metaKey||event.altKey)return
 if(event.key==='Tab'){
   padUsing=false;padMark(null)
   return
 }
 const button=event.target.closest?.('button,summary,a[href]')
 if(!button||button!==document.activeElement)return
 if(event.key==='Enter'&&(!padUsing||!padFocus||padFocus===button)){
   event.preventDefault();event.stopImmediatePropagation()
   if(!event.repeat)button.click()
   return
 }
 if(button.closest('dialog[open]')&&event.key.startsWith('Arrow')&&(!padUsing||!padFocus))padMark(button,false)
},true)

let googleReady=false
function googleSettings(){
 if(signed)return
 $('login').textContent=googleReady?'Sign in with Google':'Set up Google'
 $('signInHelp').textContent=googleReady
   ?'Sign in using your default browser to sync your YouTube subscriptions.'
   :'This computer needs a Google Desktop app client once. Select Set up Google for instructions.'
}
function setupGoogle(){
 const setup=$('setup')
 setup.open=true
 setup.scrollIntoView({block:'nearest'})
 if(padUsing)padMark($('configure'))
 else $('configure').focus({preventScroll:true})
}
async function guideFile(action){
 try{await send(action)}
 catch{alert('Dial could not access the guide file. Check the folder and try again.')}
}

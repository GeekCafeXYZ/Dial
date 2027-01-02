'use strict'
const {permits}=require('./core.cjs')
const address='https://rumble.com/account/channel/subscriptions'
const signInAgain='Sign in to Rumble to refresh your followed channels. Your guide was kept.'
function allowed(raw){
 if(permits('rumble',raw))return true
 try{
   const u=new URL(raw)
   return !u.username&&!u.password&&['https://accounts.google.com','https://appleid.apple.com'].includes(u.origin)
 }catch{return false}
}
function subscriptions(raw){
 try{
   const u=new URL(raw)
   return u.origin==='https://rumble.com'&&u.pathname.replace(/\/$/,'')==='/account/channel/subscriptions'
 }catch{return false}
}
// Keep the fullscreen host alive. Even a silent sync must never create or
// destroy a native child window during an AppKit fullscreen transition.
function syncRumble({parent,WebContentsView,interactive,previous,script,prefs}){
 const views=new Set()
 const attached=new Set()
 return new Promise((resolve,reject)=>{
   let finished=false,importing=false,checking=false,interval,visible=false
   const timeout=setTimeout(()=>finish(Error('Rumble timed out. Your guide was kept.')),interactive?600000:120000)
   const cancelled=()=>finish(Error('Rumble sign-in cancelled. Your guide was kept.'))
   const hostAlive=()=>!parent.isDestroyed()&&!parent.webContents.isDestroyed()
   function resize(){
     if(!hostAlive())return
     const {width,height}=parent.getContentBounds()
     for(const pane of attached)pane.setBounds({x:0,y:0,width,height})
   }
   function attach(pane){
     if(!hostAlive()||finished||importing||attached.has(pane))return
     parent.contentView.addChildView(pane)
     attached.add(pane);resize();pane.webContents.focus()
   }
   function detach(pane){
     if(attached.delete(pane)&&hostAlive())parent.contentView.removeChildView(pane)
   }
   function revealGuide(){
     if(!attached.size)return
     for(const pane of attached)detach(pane)
     if(hostAlive())parent.webContents.focus()
   }
   function finish(error,result){
     if(finished)return
     finished=true
     clearTimeout(timeout);clearInterval(interval)
     parent.off('resize',resize);parent.off('closed',cancelled)
     revealGuide()
     // Chromium may still be dispatching a navigation or close event.
     setImmediate(()=>{
       for(const pane of views)if(!pane.webContents.isDestroyed())pane.webContents.close()
       views.clear()
     })
     if(error)reject(error)
     else resolve(result)
   }
   function createPane(options={},popup=false){
     const pane=new WebContentsView({...(options.webContents?{webContents:options.webContents}:{}),webPreferences:{...prefs,partition:'persist:rumble'}})
     views.add(pane)
     const view=pane.webContents
     for(const name of ['will-navigate','will-redirect'])view.on(name,(e,url)=>{
       if(!allowed(typeof url==='string'?url:e.url))e.preventDefault()
     })
     view.setWindowOpenHandler(({url})=>{
       if(!interactive||importing||finished||popup||!allowed(url))return {action:'deny'}
       return {action:'allow',createWindow:opts=>{
         const child=createPane(opts,true)
         attach(child)
         return child.webContents
       }}
     })
     view.on('before-input-event',(e,k)=>{
       if(k.type!=='keyDown'||k.key!=='Escape')return
       e.preventDefault()
       if(popup)view.close()
       else cancelled()
     })
     view.once('destroyed',()=>{
       views.delete(pane);detach(pane)
       if(finished||importing)return
       if(!popup)return cancelled()
       if(!wc.isDestroyed())wc.focus()
       checkSession()
     })
     if(popup)view.on('did-finish-load',checkSession)
     return pane
   }
   const main=createPane(),wc=main.webContents
   parent.on('resize',resize);parent.once('closed',cancelled)
   function load(){
     wc.loadURL(address).catch(e=>{
       if(!finished&&!importing&&e.code!=='ERR_ABORTED')finish(Error('Could not reach Rumble. Your guide was kept.'))
     })
   }
   // Some sign-in methods complete in a popup or return to the home page.
   // Check the protected page using the existing partition, never read cookies.
   async function checkSession(){
     if(!visible||checking||finished||importing||wc.isLoadingMainFrame())return
     checking=true
     try{
       const res=await wc.session.fetch(address,{redirect:'manual',cache:'no-store',signal:AbortSignal.timeout(8000)})
       await res.body?.cancel()
       if(!finished&&!importing&&res.ok&&subscriptions(res.url)&&!wc.isLoadingMainFrame())load()
     }catch{}finally{checking=false}
   }
   async function inspect(){
     if(finished||importing||wc.isLoadingMainFrame())return
     if(!wc.getURL()||wc.getURL()==='about:blank')return
     if(!subscriptions(wc.getURL())){
       if(!interactive)return finish(Error(signInAgain))
       if(!visible){
         visible=true;attach(main)
         interval=setInterval(checkSession,8000)
       }else checkSession()
       return
     }
     importing=true
     clearInterval(interval)
     revealGuide()
     if(interactive&&hostAlive())parent.webContents.send('dial-event','rumbleSignedIn')
     try{
       const result=await wc.executeJavaScriptInIsolatedWorld(1002,[{code:script+'\nrumbleListings('+JSON.stringify(previous)+')'}])
       if(!Array.isArray(result?.rows)||!result.rows.length)throw Error('No Rumble channels found. Your guide was kept.')
       await wc.session.cookies.flushStore()
       finish(null,result)
     }catch(e){finish(e)}
   }
   wc.on('render-process-gone',()=>finish(Error('Rumble closed unexpectedly. Your guide was kept.')))
   wc.on('did-finish-load',inspect)
   wc.on('did-stop-loading',()=>{if(!finished)inspect()})
   wc.on('did-navigate-in-page',()=>{if(!finished&&subscriptions(wc.getURL()))inspect()})
   load()
 })
}
module.exports={syncRumble,subscriptions,allowed}

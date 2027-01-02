'use strict'
const {spawn}=require('node:child_process')
const fs=require('node:fs'),path=require('node:path'),readline=require('node:readline')
const {syncRumble}=require('./rumble-session.cjs')
const {permits}=require('./core.cjs')
const {twitchClient}=require('./twitch.cjs')
const script=name=>fs.readFileSync(path.join(__dirname,name),'utf8')
function epg(store){
 let run,worker
 function stopDirect(){run?.child.kill();run=null}
 function stop(){stopDirect();worker?.terminate();worker=null}
 function community({ids,force}){
   if(!Array.isArray(ids)||ids.length>50000||ids.some(id=>typeof id!=='string'||id.length>512))throw Error('Invalid guide request.')
   worker?.terminate()
   return new Promise(resolve=>{
     const {Worker}=require('node:worker_threads')
     const task=worker=new Worker(path.join(__dirname,'community.cjs'),{workerData:{dialXMLTV:true,dir:store.dir,ids,force}})
     task.once('message',resolve)
     task.once('error',()=>resolve({}))
     task.once('exit',()=>{if(worker===task)worker=null;resolve({})})
   })
 }
 function start({revision,ids,force}){
   stopDirect()
   if(!Array.isArray(ids)||ids.length>50000||ids.some(id=>typeof id!=='string'||id.length>512))throw Error('Invalid guide request.')
   const child=spawn(process.execPath,['--max-old-space-size=512',path.join(__dirname,'EPG','grab.cjs')],{
     cwd:store.dir,windowsHide:true,env:{...process.env,ELECTRON_RUN_AS_NODE:'1'},stdio:['pipe','pipe','ignore']})
   const lines=readline.createInterface({input:child.stdout})
   child.stdin.on('error',()=>{})
   child.on('error',()=>lines.close())
   child.stdin.end(JSON.stringify({ids,force:!!force}))
   run={child,revision,lines:lines[Symbol.asyncIterator]()}
 }
 async function iptv(data){
   const {action,file,text,revision}=data
   if(action==='playlist'&&/^[a-z]{2}(?:_[a-z0-9_]+)?\.m3u$/.test(file)){
     if(typeof text==='string'&&text.length<=5000000)store.put('playlist-'+file,text)
     return store.get('playlist-'+file,'')
   }
   if(action==='cancel')return stop()
   if(action==='community')return community(data)
   if(action==='direct')start(data)
   if(action==='direct'||action==='next'){
     const current=run
     while(current&&current===run&&current.revision===revision){
       const line=await current.lines.next()
       if(line.done)break
       if(!line.value.startsWith('DIAL '))continue
       const event=JSON.parse(line.value.slice(5))
       return {events:[event],finished:!!event.complete,success:!!event.complete&&!event.failed}
     }
     return {finished:true,success:false,events:[]}
   }
   return 'unknown'
 }
 return {iptv,stop}
}
function liveListing(html,channel){
 let result=null
 for(const script of html.matchAll(/<script\b[^>]*type="application\/json"[^>]*>(.*?)<\/script>/gs)){
   let items
   try{items=JSON.parse(script[1]).items}catch{continue}
   if(!Array.isArray(items))continue
   if(!items.length)result={path:channel,key:''}
   for(const v of items){
     if(v?.object_type!=='video'||v.by?.relative_url?.toLowerCase()!==channel.toLowerCase())continue
     result={path:channel,key:''}
     if(!v.live||v.livestream_status!==2||v.visibility!=='public'||v.is_age_restricted||v.is_processing||v.live_placeholder||!Number.isSafeInteger(v.id))continue
     return {path:channel,key:'v'+v.id.toString(36),title:String(v.title).slice(0,300),started:Date.parse(v.live_streamed_on)/1000||0,stream:v.videos?.find(x=>x.type==='hls')?.url}
   }
 }
 return result
}
function providers(store,parent,session,BrowserWindow,prefs,WebContentsView){
 const {get,put}=store
 const guide=epg(store)
 let reader,importing=false
 function browser(kind,show){
   const window=new BrowserWindow({show,parent,width:970,height:720,autoHideMenuBar:true,webPreferences:{...prefs,partition:'persist:'+kind}})
   const wc=window.webContents
   wc.setWindowOpenHandler(()=>({action:'deny'}))
   for(const name of ['will-navigate','will-redirect'])wc.on(name,(e,url)=>{if(!permits(kind,url))e.preventDefault()})
   return window
 }
 async function rumble(op){
   const cached=get('rumble',{rows:[]})
   if(op==='cache')return cached
   if(op==='disconnect'){put('rumble',null);await session.fromPartition('persist:rumble').clearStorageData();return {}}
   if(op==='live'){
     const queue=cached.rows.map(c=>c.path).filter(p=>/^\/(c|user)\/[\w.-]+$/.test(p)),results=[]
     async function worker(){
       while(queue.length){
         const channel=queue.shift()
         try{
           const r=await fetch('https://rumble.com'+channel+'/livestreams',{signal:AbortSignal.timeout(15000),redirect:'error'})
           const live=r.ok&&liveListing(await r.text(),channel)
           if(live)results.push(live)
         }catch{}
       }
     }
     await Promise.all([worker(),worker(),worker()])
     return results
   }
   if(typeof op==='string'&&op.startsWith('stream:'))return ''
   if(!['connect','sync'].includes(op))throw Error('Unknown Rumble operation')
   if(importing)throw Error('Rumble sync is running.')
   importing=true
   try{
     const scriptText=script('Rumble.js')
     const result=await syncRumble({parent,WebContentsView,interactive:op==='connect',previous:cached.rows,script:scriptText,prefs})
     put('rumble',result)
     return result
   }finally{importing=false}
 }
 async function adultListings(op){
   if(op==='cancel:'){reader?.destroy();return}
   const slug=op.replace(/^(cached|delete):/,'')
   if(!/^[a-z0-9-]{1,80}$/.test(slug))throw Error('Invalid channel')
   const key='adult-'+slug
   if(op.startsWith('cached:'))return get(key,[])
   if(op.startsWith('delete:'))return put(key,null)
   const window=reader=browser('adult',false),wc=window.webContents
   try{
     const root='https://www.pornhub.com/channels/'+slug
     for(const first of [root+'/videos',root]){
       let url=first
       const rows=new Map()
       for(let i=1;i<=30&&url&&rows.size<300;i++){
         await wc.loadURL(url)
         const data=await wc.executeJavaScriptInIsolatedWorld(1003,[{code:'((expectedPage)=>{'+script('listings.js')+'\n})("'+i+'")'}])
         if(!data?.rows?.length){if(rows.size)throw Error('Incomplete channel');break}
         for(const v of data.rows)if(!rows.has(v.key)&&rows.size<300)rows.set(v.key,v)
         url=data.next
         if(url&&(!permits('adult',url)||![root,root+'/videos'].includes(url.split('?')[0])))break
       }
       if(rows.size){
         const out=[...rows.values()]
         out[0].updated=Math.floor(Date.now()/1000)
         put(key,out);return out
       }
     }
     return []
   }finally{if(!window.isDestroyed())window.destroy();if(reader===window)reader=null}
 }
 return {twitch:twitchClient(store),rumble,adultListings,...guide}
}
module.exports={providers,liveListing,epg}

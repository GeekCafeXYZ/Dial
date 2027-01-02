'use strict'
const fs=require('node:fs'),path=require('node:path')
function storage(dir,safe){
 fs.mkdirSync(dir,{recursive:true})
 const file=key=>{
   if(!/^[\w.-]+$/.test(key)||key.startsWith('.'))throw Error('Invalid key')
   return path.join(dir,key+'.json')
 }
 function get(key,fallback=null){
   try{return JSON.parse(fs.readFileSync(file(key),'utf8'))}catch{return fallback}
 }
 function put(key,value){
   const name=file(key)
   if(value===null){fs.rmSync(name,{force:true});return}
   fs.writeFileSync(name+'.tmp',JSON.stringify(value))
   fs.renameSync(name+'.tmp',name)
 }
 function read(key){
   const data=get('private-'+key)
   return data?JSON.parse(safe.decryptString(Buffer.from(data,'base64'))):null
 }
 function save(key,value){
   if(value===null)return put('private-'+key,null)
   if(!safe.isEncryptionAvailable())throw Error('System credential encryption unavailable.')
   put('private-'+key,safe.encryptString(JSON.stringify(value)).toString('base64'))
 }
 function clear(){
   for(const key of ['last','channels','live'])put(key,null)
 }
 return {get,put,save,read,clear,dir}
}
function persist(store,msg){
 if(typeof msg!=='string')return false
 if(msg.startsWith('[')){
   if(msg.length<=15000000)store.put('channels',JSON.parse(msg))
   return true
 }
 const i=msg.indexOf(':'),key=msg.slice(0,i),value=msg.slice(i+1)
 if(i<0||!['prefs','live','last','size','stations'].includes(key))return false
 if(value.length>2000000)throw Error('Guide data too large')
 store.put(key,['live','prefs'].includes(key)?JSON.parse(value):value)
 return true
}
function destination(data){
 if(typeof data==='string'){
   if(data==='youtubeTV')return ['tv','https://www.youtube.com/tv']
   if(/^creator:UC[\w-]{22}$/.test(data))return ['tv','https://www.youtube.com/tv#/browse?c='+data.slice(8)]
   if(data==='xbox')return ['xbox','https://www.xbox.com/remoteplay']
   if(/^adult:[a-z0-9-]{1,80}$/.test(data))return ['adultSite','https://www.pornhub.com/channels/'+data.slice(6)]
 }else if(data&&Number.isSafeInteger(data.seconds)&&data.seconds>=0){
   if(/^[\w-]{11}$/.test(data.video))return ['youtube','https://www.youtube.com/watch?v='+data.video+'&t='+data.seconds+'s']
   if(/^v[a-z0-9]{1,14}$/.test(data.rumble))return ['rumble','https://rumble.com/embed/'+data.rumble+'/?autoplay=2&start='+data.seconds]
   if(/^[\w-]{5,64}$/.test(data.adultKey||''))return ['adult','https://www.pornhub.com/embed/'+data.adultKey+'?autoplay=1']
 }
}
function bounds(layout,{width,height},zoom){
 if(layout.wide||!Array.isArray(layout.rect))return {x:0,y:0,width,height}
 if(layout.rect.length!==4||!layout.rect.every(Number.isFinite))throw Error('Bad preview rectangle')
 const [x,y,w,h]=layout.rect.map(n=>Math.round(n*zoom))
 return {x:Math.max(0,x),y:Math.max(0,y),width:Math.max(1,Math.min(w,width-x)),height:Math.max(1,Math.min(h,height-y))}
}
function permits(kind,raw){
 let u
 try{u=new URL(raw)}catch{return false}
 if(u.protocol!=='https:'||u.username||u.password||u.port)return false
 const hosts={youtube:['youtube.com','accounts.google.com','consent.google.com'],rumble:['rumble.com'],adult:['pornhub.com'],xbox:['xbox.com','xboxlive.com','microsoft.com','microsoftonline.com','live.com','msauth.net','msftauth.net','xboxservices.com']}
 return hosts[kind==='tv'?'youtube':kind==='adultSite'?'adult':kind]?.some(h=>u.hostname===h||u.hostname.endsWith('.'+h))===true
}
module.exports={storage,persist,destination,bounds,permits}

// Only the guide's IPTV loader and availability scan mark their anonymous
// requests. Follow the request ID across redirects, including extensionless
// playlists, encryption keys and segments hosted on a different CDN.
function iptvMediaRequests(wc){
 const active=new Set()
 const isGuide=d=>d.resourceType==='xhr'&&d.method==='GET'&&!wc.isDestroyed()&&
   d.frame===wc.mainFrame&&d.url.startsWith('https://')
 function before(d,done){
   if(!isGuide(d))return done({})
   const headers={...d.requestHeaders}
   const accept=Object.keys(headers).find(key=>key.toLowerCase()==='accept')
   if(headers[accept]!=='application/x-dial-iptv, */*'&&!active.has(d.id))return done({})
   active.add(d.id)
   if(accept)headers[accept]='*/*'
   for(const key of Object.keys(headers))if(/^(cookie|authorization)$/i.test(key))delete headers[key]
   done({requestHeaders:headers})
 }
 function received(d,done){
   if(!active.has(d.id)||!isGuide(d))return done({})
   const headers={...d.responseHeaders}
   for(const key of Object.keys(headers))if(/^access-control-allow-(origin|credentials)$/i.test(key))delete headers[key]
   headers['Access-Control-Allow-Origin']=['*']
   done({responseHeaders:headers})
 }
 function finish(d){active.delete(d.id)}
 return {before,received,finish}
}
module.exports.iptvMediaRequests=iptvMediaRequests

// Runs in an isolated WebKit world on Rumble's own subscriptions page.
// Only channel and programme metadata cross the bridge to Dial.
async function rumbleListings(previous){
 const origin='https://rumble.com',account='/account/channel/subscriptions'
 if(location.origin!==origin||location.pathname.replace(/\/$/,'')!==account)throw Error('Sign in to Rumble first.')
 const clean=x=>typeof x==='string'?x.trim().slice(0,300):''
 function channelPath(raw){
   try{
     const url=new URL(raw,origin)
     if(url.origin!==origin)return ''
     return url.pathname.match(/^\/(?:c|user)\/[\w.-]+(?=\/?$)/i)?.[0]||''
   }catch{return ''}
 }
 function image(raw){
   try{
     const u=new URL(raw)
     if(u.protocol==='https:'&&/(^|\.)rumble\.(com|cloud)$/.test(u.hostname))return u.href
   }catch{}
   return ''
 }
 async function get(path){
   const response=await fetch(origin+path,{credentials:'same-origin',signal:AbortSignal.timeout(16000)})
   if(!response.ok||new URL(response.url).origin!==origin)throw Error('Rumble did not return the requested page.')
   return response.text()
 }
 const parse=text=>new DOMParser().parseFromString(text,'text/html')
 const paths=new Set(),visited=new Set()
 let doc=document,page=account
 while(page){
   if(visited.has(page)||visited.size>=100)throw Error('Incomplete subscription list.')
   visited.add(page)
   const root=doc.querySelector('main,[role=main],#main-content')||doc.body
   const anchors=Array.from(root.querySelectorAll('a[href]')).filter(a=>!a.closest('header,nav,aside,footer'))
   for(const a of anchors){
     const path=channelPath(a.getAttribute('href'))
     if(path)paths.add(path)
   }
   for(const script of root.querySelectorAll('script[type="application/json"]')){
     try{
       for(const item of JSON.parse(script.textContent).items||[]){
         if(!item.followed&&item.object_type!=='channel')continue
         const path=channelPath(item.relative_url||item.url)
         if(path)paths.add(path)
       }
     }catch{}
   }
   page=''
   for(const a of doc.querySelectorAll('a[href]')){
     const url=new URL(a.getAttribute('href'),origin+account)
     if(url.origin!==origin||url.pathname.replace(/\/$/,'')!==account)continue
     const n=Number(url.searchParams.get('page'))
     if(n===visited.size+1||a.rel==='next'&&n>visited.size){page=url.pathname+url.search;break}
   }
   if(page)doc=parse(await get(page))
 }
 if(!paths.size)throw Error('No followed channels found. Your existing guide was kept.')
 const now=Date.now()/1000,old=new Map(previous.map(c=>[c.path,c]))
 async function read(path){
   let source
   try{source=parse(await get(path+'/videos'))}
   catch(error){
     if(!path.startsWith('/user/'))throw error
     source=parse(await get(path))
   }
   const canonical=channelPath(source.querySelector('meta[property="og:url"]')?.content?.replace(/\/videos\/?$/,''))
   const records=new Map()
   for(const script of source.querySelectorAll('script[type="application/json"]')){
     let data
     try{data=JSON.parse(script.textContent)}catch{continue}
     for(const v of Array.isArray(data?.items)?data.items:[]){
       const date=Math.floor(Date.parse(v.upload_date)/1000)
       if(v.object_type!=='video'||!Number.isSafeInteger(v.id)||v.id<1||!clean(v.title)||
          v.is_short||v.live||v.live_placeholder||v.is_processing||v.is_age_restricted||
          (v.visibility&&v.visibility!=='public')||!Number.isSafeInteger(v.duration)||
          v.duration<=0||v.duration>86400||!date||date>now)continue
       const owner=channelPath(v.by?.relative_url||v.by?.url)
       if(owner&&owner.toLowerCase()!==path.toLowerCase()&&owner!==canonical)continue
       const key='v'+v.id.toString(36)
       const stream=Array.isArray(v.videos)?v.videos.find(x=>x?.type==='hls'&&/^https:\/\/rumble\.com\/hls-vod\/[\w-]+\/playlist\.m3u8$/.test(x.url))?.url:null
       records.set(key,{key,title:clean(v.title),duration:v.duration,date,thumb:image(v.thumb),by:v.by,stream})
     }
   }
   const items=[...records.values()].sort((a,b)=>b.date-a.date).slice(0,30)
   if(!items.length){
     const name=clean(source.querySelector('meta[property="og:title"]')?.content)
     if(old.has(path)||!name||!canonical||canonical.toLowerCase()!==path.toLowerCase())return null
     return {path,name,icon:image(source.querySelector('meta[property="og:image"]')?.content),category:'Other',categories:{},videos:[]}
   }
   const last=old.get(path),votes=new Map(),categories={}
   for(const {key} of items.slice(0,3)){
     let category=last?.categories?.[key]
     if(!category){
       try{
         const html=await get('/embed/'+key+'/')
         const match=html.match(/"categories"\s*:\s*\[\s*("(?:[^"\\]|\\.)*")/)
         if(match)category=clean(JSON.parse(match[1]))
       }catch{}
     }
     if(category){
       categories[key]=category
       votes.set(category,(votes.get(category)||0)+1)
     }
   }
   const by=items[0].by
   return {path,name:clean(by?.name)||clean(source.querySelector('h1')?.textContent)||path.split('/').pop(),
     icon:image(by?.thumb)||image(source.querySelector('meta[property="og:image"]')?.content),
     category:[...votes].sort((a,b)=>b[1]-a[1])[0]?.[0]||last?.category||'Other',categories,
     videos:items.map(v=>['rb:'+v.key,v.title,v.duration,null,'rumble',v.date,null,v.thumb,v.stream||null])}
 }
 const queue=[...paths],results=new Map()
 let missed=0
 async function worker(){
   while(queue.length){
     const path=queue.shift()
     let row=null
     try{row=await read(path)}catch{}
     if(!row){missed++;row=old.get(path)}
     if(row)results.set(path,row)
   }
 }
 await Promise.all([worker(),worker(),worker()])
 if(missed===paths.size)throw Error('No playable Rumble uploads were returned. Your guide was kept.')
 const rows=[...paths].map(p=>results.get(p)).filter(Boolean)
 return {rows,missed,updated:Math.floor(now)}
}

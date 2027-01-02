'use strict'
const {parentPort,workerData}=require('node:worker_threads')
const fs=require('node:fs/promises'),path=require('node:path'),zlib=require('node:zlib')
const sax=require('sax')
const clean=s=>s.normalize('NFKD').toLowerCase().replace(/\s+(hd|sd)$/,'').replace(/[^a-z0-9]/g,'')
const canadian={
 CBRTDT:'CBC Calgary',CBXTDT:'CBC Edmonton',CBWTDT:'CBC Winnipeg',CBMTDT:'CBC Montreal',
 CBNTDT:'CBC St. John’s',CBHTDT:'CBC Halifax',CBOTDT:'CBC Ottawa',CBKTDT:'CBC Saskatchewan',
 CBLTDT:'CBC Toronto',CBUTDT:'CBC Vancouver',CBETDT:'CBC Television-Windsor 9',
 'NTV.ca':'NTV','CPACEnglish.ca':'[CPAC] Cable Public Affairs Channel','FightNetwork.ca':'The Fight Network',
 'LegislativeAssemblyofOntario.ca':'Ontario Legislature','PTCPunjabiCanada.ca':'PTC Punjabi TV',
 'StingrayRememberthe80s.ca':'Stingray Remember the ’80s','StingrayTikTokRadio.ca':'TikTok Radio on Stingray'
}
function canadianNames(ids){
 const names=new Map()
 for(const id of ids){
   const [base,feed='']=id.split('@')
   if(!base.endsWith('.ca'))continue
   const keys=[canadian[base]]
   if(/^[A-Z]{4,5}(DT|TV)$/.test(feed)){
     keys.push(feed,feed.slice(0,-2))
     if(base==='CBCTelevision.ca')keys.push(canadian[feed])
   }else keys.push(base.slice(0,-3))
   for(const key of keys.filter(Boolean)){
     const name=clean(key)
     if(!names.has(name))names.set(name,[])
     names.get(name).push(id)
   }
 }
 return names
}
function stamp(value){
 const m=/^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)\s*([+-]\d{4})?$/.exec(value)
 return m?Date.parse(m[1]+'-'+m[2]+'-'+m[3]+'T'+m[4]+':'+m[5]+':'+m[6]+(m[7]||'Z'))/1000:0
}
function parse(xml,source,ids,now){
 const parser=sax.parser(true),names=canadianNames(ids),matches=new Map(),icons={},rows=Object.create(null)
 let channel,programme,field='',text=''
 parser.onopentag=({name,attributes:a})=>{
   if(name==='channel')channel={id:a.id,names:[]}
   if(channel&&name==='icon'&&/^https:\/\/[^/]+\//.test(a.src)&&a.src.length<2048)channel.icon=a.src
   if(name==='programme'&&matches.has(a.channel)&&!source.startsWith('PlutoTV/')){
     const start=stamp(a.start),end=stamp(a.stop)
     if(start>0&&end>start&&end>now-3600&&start<now+604800)programme={start,end,ids:matches.get(a.channel),genres:[]}
   }
   if((channel&&name==='display-name')||(programme&&['title','desc','category'].includes(name))){field=name;text=''}
 }
 parser.ontext=parser.oncdata=value=>{if(field)text+=value.slice(0,1600-text.length)}
 parser.onclosetag=name=>{
   if(name===field){
     const value=text.trim()
     if(channel)channel.names.push(value)
     else if(name==='category'){if(programme.genres.length<6)programme.genres.push(value.slice(0,80))}
     else if(!programme[name])programme[name]=value
     field=''
   }
   if(name==='channel'&&channel){
     const key=source.startsWith('PlutoTV/')?source+'#'+channel.id:channel.id
     const found=source==='ca'?channel.names.map(n=>names.get(clean(n))).find(Boolean):ids.has(key)?[key]:null
     if(found){
       matches.set(channel.id,found)
       if(channel.icon)for(const id of found)icons[id]=channel.icon
     }
     channel=null
   }
   if(name==='programme'&&programme){
     const {start,end,title,desc,genres}=programme
     if(title)for(const id of programme.ids)(rows[id]??=[]).push([start,end,title.slice(0,300),genres,desc||''])
     programme=null
   }
 }
 parser.write(xml).close()
 for(const id in rows){
   let stop=0
   rows[id]=rows[id].sort((a,b)=>a[0]-b[0]).filter(row=>{
     if(row[0]<stop)return false
     stop=row[1];return true
   })
 }
 return {rows,icons}
}
async function readSource(source,url,ids,{dir,force}){
 const now=Math.floor(Date.now()/1000),file=path.join(dir,'xmltv-'+source.replace('/','-')+'.cache')
 const pluto=source.startsWith('PlutoTV/')
 const decode=bytes=>parse(zlib.gunzipSync(bytes,{maxOutputLength:96000000}).toString(),source,ids,now)
 const time=Math.floor((await fs.stat(file).catch(()=>null))?.mtimeMs/1000)||0
 if(!time||now-time>=(pluto?86400:14400)||(!pluto&&force)){
   try{
     const r=await fetch(url,{signal:AbortSignal.timeout(30000),redirect:'error'})
     if(!r.ok)throw Error('No XMLTV data')
     const chunks=[]
     let size=0
     for await(const chunk of r.body){
       if((size+=chunk.length)>96000000){throw Error('XMLTV too large')}
       chunks.push(chunk)
     }
     const raw=Buffer.concat(chunks)
     const bytes=raw[0]===31&&raw[1]===139?raw:zlib.gzipSync(raw,{level:1})
     const result=decode(bytes)
     await fs.writeFile(file+'.tmp',bytes,{mode:0o600})
     await fs.rename(file+'.tmp',file)
     return {...result,time:now}
   }catch{}
 }
 if(time&&now-time<604800)return {...decode(await fs.readFile(file)),time}
}
async function community(data){
 const ids=new Set(data.ids),sources=new Map()
 if([...ids].some(id=>id.split('@')[0].endsWith('.ca')))sources.set('ca','https://epg.pw/xmltv/epg_CA.xml.gz')
 if([...ids].some(id=>id.includes('@')))sources.set('atlas','https://broadcastatlas.com/guide.xml.gz')
 for(const id of ids)if(/^PlutoTV\/[a-z]{2}#[a-f0-9]{24}$/.test(id)){
   const source=id.split('#')[0]
   sources.set(source,'https://raw.githubusercontent.com/matthuisman/i.mjh.nz/master/'+source+'.xml')
 }
 const result={_icons:{},_updated:0}
 for(const [source,url] of sources){
   const item=await readSource(source,url,ids,data).catch(()=>null)
   if(!item)continue
   Object.assign(result._icons,item.icons)
   for(const [id,list] of Object.entries(item.rows)){
     if(!result[id]||list.some(([s,e])=>s<=Date.now()/1000&&e>Date.now()/1000))result[id]=list
     result._updated=Math.max(result._updated,item.time)
   }
 }
 return result
}
if(parentPort&&workerData?.dialXMLTV)community(workerData).then(data=>parentPort.postMessage(data))
module.exports={parse,community}

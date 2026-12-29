const {EPGGrabber,Channel}=require('epg-grabber')
const fs=require('node:fs'),path=require('node:path'),zlib=require('node:zlib')
const dayjs=require('dayjs')
dayjs.extend(require('dayjs/plugin/utc'))
const mapped=new Map(JSON.parse(zlib.gunzipSync(fs.readFileSync(path.join(__dirname,'channels.gz')))))
// The provider registry and XML channel index are compiled by scripts/epg/bundle.cjs.
// Never load scripts or provider URLs supplied by a playlist.
const grabber=new EPGGrabber({request:{timeout:12000},delay:350})
const emit=data=>process.stdout.write('DIAL '+JSON.stringify(data)+'\n')
const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms))
const byBase=new Map()
for(const id of mapped.keys()){
 const key=id.split('@')[0]
 byBase.set(key,byBase.has(key)?null:id)
}
function sources(id){
 const key=mapped.has(id)?id:!id.includes('@')?byBase.get(id):null
 const country=(id.split('@')[0].split('.').pop()||'').toLowerCase()
 function rank([site,site_id,lang,,file]){
   return (file.includes('_'+country+'.')||site_id.includes('/'+country+'#')?10:0)+
          (lang==='en'?5:0)+(site==='tvtv.us'?8:site==='plex.tv'?4:site==='i.mjh.nz'?-5:0)
 }
 const seen=new Set()
 return (mapped.get(key)||[]).slice().sort((a,b)=>rank(b)-rank(a)).filter(([site])=>{
   if(seen.has(site))return false
   seen.add(site);return true
 }).slice(0,3)
}
const unavailable=new Map()
async function fetchDay(id,source,date){
 const [site,site_id,lang,name]=source
 if((unavailable.get(site)||0)>=4)return []
 let timer
 try {
   const channel=new Channel({xmltv_id:id,site,site_id,lang,name})
   const config=providers[site]()
   const rows=await Promise.race([
     grabber.grab(channel,date,config,(_,err)=>{
       if(err)unavailable.set(site,(unavailable.get(site)||0)+1)
       else unavailable.delete(site)
     }),
     new Promise((_,reject)=>{timer=setTimeout(()=>reject(Error('timeout')),22000)})
   ])
   return rows.map(p=>[Math.floor(p.start/1000),Math.floor(p.stop/1000),String(p.titles?.[0]?.value||'').slice(0,300), (p.categories||[]).slice(0,6).map(g=>g.value).filter(Boolean),String(p.descriptions?.[0]?.value||'').trim().slice(0,1600)])
    .filter(([start,end,title])=>start>0&&end>start&&title)
 } catch {unavailable.set(site,(unavailable.get(site)||0)+1);return []}
 finally{clearTimeout(timer)}
}
// IPTV-ORG's i.mjh.nz adapter publishes a single XMLTV document per Pluto region.
// Match its native IDs even when the IP television playlist omits xmltv_id.
function regionalRows(xml,region,wanted,now){
 const parser=require('sax').parser(true)
 const rows=new Map()
 function stamp(text){
   const match=text?.match(/^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)\s*([+-]\d{4})?$/)
   if(!match)return 0
   const [,y,m,d,h,mi,s,z]=match
   return Date.parse(y+'-'+m+'-'+d+'T'+h+':'+mi+':'+s+(z||'Z'))/1000
 }
 let id='',start,end,title,description='',reading='',categories=[],genre=''
 parser.onopentag=({name,attributes:a})=>{
   if(name==='programme'){
     id=region+'#'+a.channel
     if(!wanted.has(id)){id='';return}
     start=stamp(a.start);end=stamp(a.stop);title='';description='';reading='';categories=[]
   }else if(name==='title'&&id&&!title)reading='title'
   else if(name==='desc'&&id&&!description)reading='desc'
   else if(name==='category'&&id&&categories.length<6){reading='category';genre=''}
 }
 parser.ontext=parser.oncdata=text=>{if(reading==='title')title+=text.slice(0,300);else if(reading==='desc')description+=text.slice(0,1600-description.length);else if(reading==='category')genre+=text.slice(0,80)}
 parser.onclosetag=name=>{
   if(name==='category'&&reading===name&&genre.trim())categories.push(genre.trim())
   if(name===reading)reading=''
   if(name==='programme'&&id){
     if(end>now-3600&&start>0&&start<now+7*86400&&end>start&&title.trim()){
       if(!rows.has(id))rows.set(id,[])
       rows.get(id).push([start,end,title.trim(),categories,description.trim()])
     }
     id=''
   }
 }
 parser.write(xml).close()
 return rows
}
async function regionalGuides(ids,cache,now,force,report){
 const regions=new Map()
 for(const id of ids){
   if(!/^PlutoTV\/[a-z]{2}#[a-f0-9]{24}$/.test(id))continue
   const region=id.split('#')[0]
   if(!regions.has(region))regions.set(region,new Set())
   regions.get(region).add(id)
 }
 for(const [region,wanted] of regions){
   let refresh=force
   for(const id of wanted){
     const old=cache.get(id)
     if(old?.rows.length)emit({id,rows:old.rows})
     if(!old||now-old.time>=3600||!old.rows.some(([s,e])=>s<=now&&e>now))refresh=true
   }
   if(!refresh)continue
   try{
     const {data}=await require('axios').get('https://raw.githubusercontent.com/matthuisman/i.mjh.nz/master/'+region+'.xml',
       {timeout:25000,responseType:'text',maxContentLength:96*1024*1024})
     report.updated=now
     for(const [id,rows] of regionalRows(data,region,wanted,now)){
       rows.sort((a,b)=>a[0]-b[0])
       cache.set(id,{time:now,rows})
       emit({id,rows})
     }
   }catch{report.failed=true}
 }
 return regions.size
}
async function run({ids,force}){
 const now=Math.floor(Date.now()/1000),today=dayjs.utc().startOf('day')
 const jobs=[],cache=new Map()
 try{
   for(const [id,entry] of JSON.parse(zlib.gunzipSync(fs.readFileSync('direct.gz')))){
     if(entry.time>now-7*86400){
       if(entry.rows.length&&entry.rows[0].length<5)entry.time=now-14401
       cache.set(id,entry)
     }
   }
 }catch{}
 function save(){
   const file='direct-'+process.pid+'.tmp'
   fs.writeFileSync(file,zlib.gzipSync(JSON.stringify([...cache])),{mode:0o600})
   fs.renameSync(file,'direct.gz')
 }
 let done=0,lastSave=Date.now()
 const unique=[...new Set(ids)]
 const report={updated:0,failed:false}
 if(await regionalGuides(unique,cache,now,force,report))save()
 for(const id of unique){
   const list=sources(id)
   if(!list.length)continue
   const old=cache.get(id)
   if(old?.rows.length)emit({id,rows:old.rows})
   if(!force&&old&&now-old.time<(old.rows.some(r=>r[1]>now)?14400:1200))continue
   jobs.push({id,list})
 }
 const total=jobs.length
 emit({done,total})
 // Check today's listings first. Limit requests to three providers at once.
 const busy=new Set()
 async function work(){
   while(jobs.length){
     const i=jobs.findIndex(j=>!busy.has(j.list[0][0]))
     if(i<0){await sleep(250);continue}
     const {id,list}=jobs.splice(i,1)[0]
     busy.add(list[0][0])
     const old=cache.get(id)?.rows||[]
     let rows=[]
     for(const source of list){
       rows=await fetchDay(id,source,today)
       if(!rows.length)continue
       emit({id,rows})
       for(let day=1;day<7;day++){
         const extra=await fetchDay(id,source,today.add(day,'day'))
         if(!extra.length)break
         rows.push(...extra)
       }
       break
     }
     if(rows.length)report.updated=now
     const merged=new Map()
     for(const r of [...old,...rows])if(r[1]>now-3600&&r[0]<now+7*86400)merged.set(r[0],r)
     const sorted=[...merged.values()].sort((a,b)=>a[0]-b[0])
     cache.set(id,{time:now,rows:sorted})
     busy.delete(list[0][0])
     emit({id,rows:sorted,done:++done,total})
     if(Date.now()-lastSave>10000){save();lastSave=Date.now()}
   }
 }
 await Promise.all([work(),work(),work()])
 save()
 emit({done,total,complete:true,...report})
}
if(require.main===module){
 const request=JSON.parse(fs.readFileSync(0,'utf8'))
 run(request).then(()=>process.stdout.write('',()=>process.exit(0))).catch(()=>process.exit(1))
}
module.exports={run,sources,grabber,fetchDay,regionalRows}

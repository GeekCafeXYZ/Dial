'use strict'
const fs=require('node:fs')
const binary=require('bplist-parser'),xml=require('plist')
const valid=(ok)=>{if(!ok)throw Error('Invalid Dial backup')}
const strings=a=>Array.isArray(a)&&a.every(v=>typeof v==='string')
const object=v=>v&&typeof v==='object'&&!Array.isArray(v)
function verify(rows){
 valid(Array.isArray(rows)&&Buffer.byteLength(JSON.stringify(rows))<=15000000)
 const seen=new Set()
 for(const c of rows){
   valid(object(c)&&/^UC[\w-]{22}$/.test(c.id)&&!seen.has(c.id)&&typeof c.name==='string'&&Array.isArray(c.videos))
   seen.add(c.id)
   valid(Object.keys(c).every(k=>['id','name','videos','icon','availability','regularSource','pendingGuide'].includes(k)))
   valid(!c.icon||typeof c.icon==='string'&&/^https:\/\//.test(c.icon))
   for(const v of c.videos)valid(Array.isArray(v)&&/^[\w-]{11}$/.test(v[0])&&typeof v[1]==='string'&&Number.isSafeInteger(v[2])&&v[2]>0&&[null,undefined,'page','age'].includes(v[4]))
 }
 return rows
}
function prefs(raw){
 valid(object(raw)&&JSON.stringify(raw).length<=2000000)
 const out={}
 for(const k of ['cc','categoryColours','adultEnabled','musicEnabled','ipAutoHide','ipHideMissing','twitchEnabled'])
   if(typeof raw[k]==='boolean')out[k]=raw[k]
 for(const k of ['hidden','ipSelected','ipHidden','dialOff'])if(strings(raw[k]))out[k]=raw[k]
 if(['direct','dial'].includes(raw.guideStyle))out.guideStyle=raw.guideStyle
 if(object(raw.ytCategories))out.ytCategories=Object.fromEntries(Object.entries(raw.ytCategories).filter(([k,v])=>/^UC[\w-]{22}$/.test(k)&&typeof v==='string'))
 if(Array.isArray(raw.adultRows))out.adultRows=raw.adultRows.filter(r=>r&&/^[a-z0-9-]{1,80}$/.test(r.slug)&&Number.isInteger(r.number)&&r.number>9000).map(({slug,number})=>({slug,number}))
 return out
}
function portable(store){
 const result={format:'dial-guide-2',channels:verify(store.get('channels',[])),prefs:prefs(store.get('prefs',{})),size:store.get('size','auto'),last:store.get('last','')}
 const filters=store.get('filters')
 if(filters)result.filters={paid:filters.paid===true,extra:String(filters.extra||'')}
 const rumble=store.get('rumble')
 if(rumble?.rows?.length)result.rumble=rumbleData(rumble)
 return result
}
function decode(data){
 valid(data.length<40000000)
 const text=data.toString('utf8').replace(/^\uFEFF/,'').trimStart()
 let v
 if(data.subarray(0,8).toString()==='bplist00')v=binary.parseBuffer(data)[0]
 else if(text.startsWith('<'))v=xml.parse(text)
 else v=JSON.parse(text)
 if(Array.isArray(v))v={channels:v}
 valid(object(v))
 const native=typeof v.channels==='string'||typeof v.guidePrefs==='string'
 const full=v.format==='dial-guide-2'
 valid(native||full||Array.isArray(v.channels))
 const result={}
 if(v.channels!=null)result.channels=verify(typeof v.channels==='string'?JSON.parse(v.channels):v.channels)
 if(native&&v.guidePrefs)result.prefs=prefs(JSON.parse(v.guidePrefs))
 if(full&&v.prefs)result.prefs=prefs(v.prefs)
 valid(result.channels?.length||result.prefs)
 const size=native?v.guideSize:v.size,last=native?v.lastChannel:v.last
 if(['auto','compact','large','extra'].includes(size))result.size=size
 if(typeof last==='string'&&last.length<=4096)result.last=last
 if(full&&object(v.filters))result.filters={paid:v.filters.paid===true,extra:String(v.filters.extra||'')}
 if(full&&v.rumble)result.rumble=rumbleData(v.rumble)
 return result
}
function rumbleData(v){
 valid(Array.isArray(v.rows)&&v.rows.every(r=>r&&/^\/(user|c)\/[\w.-]+$/.test(r.path)&&typeof r.name==='string'&&Array.isArray(r.videos)))
 const rows=v.rows.map(r=>{
   const videos=r.videos.map(video=>{
     valid(Array.isArray(video)&&/^rb:v[a-z0-9]+$/.test(video[0])&&typeof video[1]==='string'&&Number.isFinite(video[2])&&video[2]>0)
     // Stream URLs can expire and contain session-specific query parameters.
     return video.slice(0,8)
   })
   return {path:r.path,name:r.name,category:typeof r.category==='string'?r.category:'Other',
     icon:typeof r.icon==='string'&&r.icon.startsWith('https://')?r.icon:'',videos}
 })
 return {rows,updated:0}
}
function load(file){
 valid(fs.statSync(file).size<40000000)
 return decode(fs.readFileSync(file))
}
function apply(store,data){
 const entries=Object.entries(data)
 if(data.channels)entries.push(['live',null])
 const old=entries.map(([k])=>[k,store.get(k)])
 try{for(const [k,v] of entries)store.put(k,v)}
 catch(e){for(const [k,v] of old)store.put(k,v);throw e}
}
module.exports={portable,load,decode,apply,rumbleData}

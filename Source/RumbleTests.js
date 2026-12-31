const assert=require('node:assert/strict')
const vm=require('node:vm'),fs=require('node:fs')
const script=fs.readFileSync(__dirname+'/Rumble.js','utf8')
const origin='https://rumble.com',account='/account/channel/subscriptions'
const anchor=href=>({getAttribute:()=>href,closest:()=>false})
function page(links=[],items=[]){
 return {body:{querySelectorAll:key=>key==='a[href]'?links.map(anchor):[]},
   querySelector:()=>null,querySelectorAll:key=>key==='a[href]'?links.map(anchor):[{textContent:JSON.stringify({items})}]}
}
const first=page(['/c/One','/c/One','https://example.com/c/Fake',account+'?page=2'])
const second=page(['/user/Two'])
const item={videos:[{type:'hls',url:'https://rumble.com/hls-vod/sample_1-2/playlist.m3u8'}],id:1234,title:'Episode',duration:1800,object_type:'video',upload_date:'2026-01-01T00:00:00Z',by:{name:'One',relative_url:'/c/One'},visibility:'public'}
const data={
 [account+'?page=2']:second,
 '/c/One/videos':page([],[item,item,{...item,id:1,is_short:true},{...item,id:2,live:true},{...item,id:3,visibility:'private'},{...item,id:4},{...item,id:5}]),
 '/user/Two/videos':page([],[{...item,id:6,by:{name:'Two',relative_url:'/user/Two'}}]),
 '/embed/vya/':'{"categories":["Gaming"]}',
 '/embed/v4/':'{"categories":["News"]}',
 '/embed/v5/':'{"categories":["News"]}',
 '/embed/v6/':'{"categories":["Sports"]}'
}
let probes=0
const context={location:{origin,pathname:account},URL,AbortSignal,document:first,DOMParser:class{parseFromString(s){return s}},
 fetch:async url=>{
   assert.equal(new URL(url).origin,origin)
   const key=url.slice(origin.length)
   if(key.startsWith('/embed/'))probes++
   return {url,ok:!!data[key],text:async()=>data[key]}
 }}
vm.runInNewContext(script,context)
async function test(){
 const {rows}=await context.rumbleListings([])
 assert.equal(rows.length,2)
 assert.equal(rows[0].videos.length,3)
 assert.equal(rows[0].category,'News')
 assert.equal(rows[1].category,'Sports')
 assert.equal(rows[0].videos[0][0],'rb:vya')
 assert.equal(rows[0].videos[0][8],'https://rumble.com/hls-vod/sample_1-2/playlist.m3u8')
 assert.equal(probes,4)
 delete data['/user/Two/videos']
 const partial=await context.rumbleListings(rows)
 assert.equal(probes,4)
 assert.equal(partial.missed,1)
 assert.equal(partial.rows[1].name,'Two')
 delete data['/c/One/videos']
 await assert.rejects(context.rumbleListings(rows),/guide was kept/)
 context.document=page()
 await assert.rejects(context.rumbleListings(rows),/No followed/)
 context.location.origin='https://auth.rumble.com'
 await assert.rejects(context.rumbleListings([]),/Sign in/)
 console.log('PASS Rumble follows, pagination, upload filtering, categories, cache reuse and failed sync')
}
test().catch(error=>{console.error(error);process.exitCode=1})

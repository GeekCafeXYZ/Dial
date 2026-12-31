import JavaScriptCore
import Foundation
let source = try! String(contentsOfFile:"guide.html",encoding:.utf8).components(separatedBy:"<script>")[1].components(separatedBy:"</script>")[0]
let js=JSContext()!
js.exceptionHandler={_,e in print(e!.toString()!,e!.forProperty("stack")!.toString()!);exit(1)}
js.evaluateScript("""
let cinema=false,viewEvents=[];let nodes={},node=()=>({classList:{add(){},remove(){}},scrollIntoView(){},closest(){return null},querySelector:()=>null,children:[],querySelectorAll(){return []},append(){},style:{},replaceChildren(){},focus(){},showModal(){this.open=true},close(){this.open=false},value:''})
let document={body:{classList:{add(){},remove(){},toggle:(name,on)=>{cinema=on},contains:()=>cinema}},getElementById:id=>nodes[id]??(nodes[id]=node()),createElement:node,querySelectorAll:()=>[]}
let window={webkit:{messageHandlers:{lineup:{postMessage(){}}}}},setInterval=()=>{}
""" + "\n"+source+"\n"+#"""
function assert(v){if(!v)throw Error('failed test '+new Error().stack+' '+cinema+' '+viewEvents)}
assert(!shown)
restore([])
for(let c of channels)for(let t=1798000000;t<1798100000;t+=37){
 let v=at(c,t)
 assert(v.start<=t&&t<v.end&&at(c,v.end).start===v.end&&at(c,v.end-1).id===v.id)
}
assert(duration('PT1H2M3S')===3723&&duration('PT23S')===23&&duration('PT0S')===0)
assert(csv('Channel Id,Url,Title\r\nUCabcdefghijklmnopqrstuv,url,"One, two"')[0].name==='One, two')
let clock=shown.start+60;Date.now=()=>clock*1000
{
 const v={id:'dateExample',snippet:{title:'Recent',publishedAt:new Date((clock-604799)*1000).toISOString()}}
 for(const kind of [null,'page']){
 const c={id:'test',videos:[JSON.parse(JSON.stringify(videoRecord(v,900,kind)))]}
 const program=at(c,clock)
 assert(program.page===(kind==='page')&&program.published===clock-604799)
 let badge
 const slot={program,title:'Recent',firstElementChild:{prepend:b=>badge=b}}
 markRelease(slot,clock)
 assert(badge.textContent==='NEW'&&slot.title==='NEW · Recent'&&badgeChange===clock+1)
 assert(!isNewRelease(program.published,clock+1))
 }
 assert(isNewRelease(clock,clock)&&!isNewRelease(clock+1,clock)&&!isNewRelease(undefined,clock))
 assert(videoRecord({id:'unknown',snippet:{}},240).length===4)
}
{
 for(const published of [undefined,clock-604800,clock-30]){
   const badges=[]
   const slot={program:{ageRestricted:true,published,id:'ageTest'},title:'Show',
     querySelector:q=>badges.find(b=>'.'+b.className===q),firstElementChild:{prepend:b=>badges.unshift(b)}}
   markRelease(slot,clock)
   markRelease(slot,clock)
   assert(badges[0].className==='ageBadge'&&badges[0].textContent==='18+')
   assert(slot.title.startsWith('Age restricted (18+) · '))
   assert(badges.length===(published===clock-30?2:1))
   if(badges.length===2)assert(badges[1].textContent==='NEW')
 }
}
let last
ready=true;player={loadVideoById:v=>last=v,getCurrentTime:()=>20}
tune(0);assert(last.startSeconds===60)
$('restart').onclick();assert(last.startSeconds===0&&replay)
clock=shown.end+39;tick();assert(replay&&last.startSeconds===0)
$('live').onclick();assert(!replay&&last.startSeconds===39)
clock=shown.end;tick();assert(shown.start===clock&&last.startSeconds===0&&last.videoId===shown.id)
tune(1);assert(last.videoId===at(channels[1],clock).id)
"""#)
print("PASS schedule, CSV, durations, tune, restart, live, rollover, switch")
js.evaluateScript(#"""
let passed=false,stored=null,calls=0
window.webkit.messageHandlers.lineup.postMessage=s=>{if(s.startsWith('['))stored=JSON.parse(s)}
window.webkit.messageHandlers.account={postMessage:async m=>{
 if(m.op==='status')return true
 if(m.op==='logout')return true
 if(m.op!=='api')throw Error('bad op')
 const p=m.params
 switch(m.route){
 case 'subscriptions':
 assert(p.mine==='true');calls++
 return JSON.stringify({items:[{snippet:{title:'Name',resourceId:{channelId:p.pageToken?'two':'one'}}}],nextPageToken:p.pageToken?undefined:'next'})
 case 'channels':return JSON.stringify({items:p.id.split(',').map(id=>({id,snippet:{title:id},contentDetails:{relatedPlaylists:{uploads:id}}}))})
 case 'playlistItems':return JSON.stringify({items:[{contentDetails:{videoId:'abcdefghijk'}}]})
 case 'videos':return JSON.stringify({items:[{id:'abcdefghijk',snippet:{title:'show',liveBroadcastContent:'none'},status:{embeddable:true},contentDetails:{duration:'PT10M'}}]})
 }
}}
$('file').files=[]
active=false
connect('startup').then(async()=>{
 assert(signed&&calls===2&&stored.length===2&&saved[1].videos[0][2]===600)
 window.webkit.messageHandlers.account.postMessage=async m=>{if(m.op==='api')throw Error('expired');return false}
 active=true
 await sync(false,true)
 assert(!signed&&saved.length===2)
 await connect('logout')
 assert(!signed&&!saved.length&&channels===samples)
 passed=true
}).catch(e=>{passed=e.message+e.stack})
"""#)
let result=js.evaluateScript("passed")!.toString()!
print(result)
precondition(result=="true")
print("PASS mocked login status, pagination, automatic startup sync, expired access and logout")
js.evaluateScript(#"""
let config,runState=1
window.YT={Player:function(id,opts){
 config=opts
 this.loadVideoById=()=>{}
 this.getPlayerState=()=>runState
 this.pauseVideo=()=>{runState=2;opts.events.onStateChange({data:2})}
 this.playVideo=()=>{runState=1;opts.events.onStateChange({data:1})}
}}
let YT=window.YT
preview();setCinema(false);tune(0)
assert(config.playerVars.controls===0)
config.events.onReady()
config.events.onStateChange({data:1})
assert($('playToggle').textContent.includes('Pause'))
pausePad();assert(runState===2&&$('playToggle').textContent.includes('Play'))
pausePad();assert(runState===1)
tune(1);assert(config.playerVars.controls===0)
"""#)
print("PASS hidden player controls, play and pause, channel change")
js.evaluateScript(#"""
let originalPlayer=player
window.webkit.messageHandlers.lineup.postMessage=m=>viewEvents.push(m)
$('grid').getBoundingClientRect=()=>({top:0})
assert(!cinema)
watch(1)
assert(cinema&&player===originalPlayer&&viewEvents.at(-1)==='watching')
padAction('back')
assert(!cinema&&viewEvents.at(-1)==='guide'&&player===originalPlayer)
padAction('wide');assert(cinema)
padAction('next');assert(cinema&&index===2)
padAction('wide');assert(!cinema)
clock=shown.end;tick();assert(!cinema)
$('restart').onclick();assert(!cinema&&replay)
config.events.onError({data:100});assert(!cinema&&!pageOpen)
"""#)
print("PASS watch, controller back, resume, channel change, guide during rollover and error recovery")
js.evaluateScript(#"""
let loads=0
player.loadVideoById=()=>loads++
selectChannel(0);assert(index===0&&!cinema&&loads===1)
selectChannel(0);assert(cinema&&loads===1)
padAction('back');selectChannel(2);assert(!cinema&&index===2)
let loaded=false
player.getOptions=()=>loaded?['captions']:[]
player.loadModule=()=>loaded=true
player.unloadModule=()=>loaded=false
$('cc').click=$('cc').onclick
padAction('captions');assert(loaded&&cc)
padAction('captions');assert(!loaded&&!cc)
$('hide').onclick();assert(index===3&&!visible(channels[2]))
padChannel(-1);assert(index===1&&!cinema)
hiddenIds.clear()
signed=true;restore(samples.map(c=>({...c})))
let deletes=0,complete=false,requests=[],granted=false
window.webkit.messageHandlers.account.postMessage=async m=>{
 requests.push(m.op)
 if(m.op==='managementStatus')return granted
 if(m.op==='enableManagement'){granted=true;return true}
 if(m.op==='disableManagement'){granted=false;return true}
 assert(m.op==='unsubscribe'&&m.channel==='0')
 deletes++
 return deletes===2
}
async function testManagement(){
 await $('unsubscribe').onclick()
 assert(!requests.length&&!deletes)
 await $('permissionButton').onclick()
 assert(enabled&&deletes===0)
 await $('unsubscribe').onclick()
 assert(deletes===1&&saved.length===4&&channels.length===4)
 await $('unsubscribe').onclick()
 assert(deletes===2&&saved.length===3&&channels.length===3&&!channels.some(c=>c.id==='0'))
 assert(requests.filter(op=>op==='enableManagement').length===1)
 await $('permissionButton').onclick()
 assert(!enabled)
 complete=true
}
testManagement().catch(e=>{complete=e.message})
"""#)
precondition(js.evaluateScript("complete===true")!.toBool())
print("PASS two-step selection without reloading, CC, hide, channel skip, cancel and simulated unsubscribe")
js.evaluateScript(#"""
let checksDone=false
async function checkShorts(){
 const id='UCabcdefghijklmnopqrstuv',regular='UULFabcdefghijklmnopqrstuv'
 const c={id,name:'Mixed',videos:[['short','Clip',45],['limit','Vertical',180],['long','Episode',181]]}
 const original=JSON.stringify(c)
 restore([c,{id:'only',name:'Shorts only',videos:[['clip','Tiny',10]]}])
 assert(channels.filter(available).length===1&&channels[0].videos.length===1&&shown.id==='long')
 for(let t=0;t<1000;t+=15)assert(at(channels[0],t).id==='long')
 const result=await tvUploads(async(r,p)=>{assert(p.playlistId===regular);return {items:[{contentDetails:{videoId:'short'}}]}},c,'UUall')
 assert(result.length===1&&tvVideos(c).length===3)
 restore([c]);assert(saved[0].videos.length===3)
 const fallback=await tvUploads(async(r,p)=>{if(p.playlistId===regular)throw Error('playlistNotFound');return {items:[1]}},c,'UUall')
 assert(fallback.length===1&&tvVideos(c).length===1&&JSON.stringify(c)===original)
 restore([{id:'only',name:'Shorts only',videos:[['short','Clip',5]]}])
 assert(index===-1&&!active&&channels!==samples)
 checksDone=true
}
checkShorts().catch(e=>{checksDone=e.message})
"""#)
precondition(js.evaluateScript("checksDone===true")!.toBool())
print("PASS legacy cache, 180s boundary, regular videos playlist, fallback, Shorts-only guide and scheduling")
js.evaluateScript(#"""
const fixture=(id,genres)=>({name:id,id,videos:genres.map((g,i)=>[id+i,'regular video',600,g])})
hiddenIds.clear();category=allCategory
restore([fixture('news',['25']),fixture('sport',['17']),fixture('game',['20']),fixture('mixed',['17','17','20','20']),fixture('tech',['28']),fixture('hidden',['10'])])
hiddenIds.add('hidden');guide()
assert(category==='All Channels'&&channels.filter(inCategory).length===5)
let selectedBefore=index,programBefore=shown
padAction('next');assert(category==='News'&&channels.filter(inCategory).length===1)
padAction('next');assert(category==='Sports'&&channels.filter(inCategory).length===2)
padAction('next');assert(category==='Gaming'&&channels.filter(inCategory).length===2)
assert(index===selectedBefore&&shown===programBefore&&!cinema)
padAction('previous');assert(category==='Sports')
padAction('back');assert(category==='All Channels')
padAction('previous');assert(category==='Technology')
padAction('next');assert(category===allCategory)
switchCategory('Gaming')
selectChannel(2);selectChannel(2)
assert(cinema)
padAction('next');assert(index===3&&category==='Gaming')
padAction('back');assert(!cinema&&category==='Gaming')
assert(!categoryCounts().has('Music'))
"""#)
print("PASS guide categories, playback continuity, hidden channels, wraparound, fullscreen bumpers and return")
js.evaluateScript(#"""
guideReady=true
let livePass=false
async function testLive(){
 hiddenIds.clear();category=allCategory;signed=true
 const host=fixture('UCabcdefghijklmnopqrstuv',['20'])
 const event=(state='live')=>({id:'liveID',snippet:{title:'Live test',channelId:host.id,liveBroadcastContent:state},status:{embeddable:true},liveStreamingDetails:{actualStartTime:new Date((sec()-60)*1000).toISOString()}})
 const first=event()
 assert(!liveEntry(event('upcoming'),host)&&!liveEntry(event('none'),host))
 assert(!liveEntry({...first,status:{embeddable:false}},host))
 assert(!liveEntry({...first,liveStreamingDetails:{...first.liveStreamingDetails,actualEndTime:'done'}},host))
 let many=Array.from({length:105},(_,i)=>({...liveEntry(first,host),id:'live'+i,owner:'host'+i}))
 let initial=assignLive(many,[])
 assert(initial.length===83&&initial[0].number===17&&initial[82].number===99)
 assert(assignLive([many[1],many[1]],initial)[0].number===18)
 restore([host])
 assert(channelNumber(channels[15],15)==='100')
 let state='upcoming'
 window.webkit.messageHandlers.account.postMessage=async m=>{
 if(m.route==='playlistItems'){assert(m.params.playlistId==='UULVabcdefghijklmnopqrstuv');return JSON.stringify({items:[{contentDetails:{videoId:'liveID'}}]})}
 assert(m.route==='videos')
 return JSON.stringify({items:[event(state)]})
 }
 await discoverLive([host])
 assert(liveWatch.has('liveID')&&broadcasts.length===0)
 state='live';await pollLive()
 assert(channels[15].stream.id==='liveID'&&channelNumber(channels[15],15)==='17'&&channelNumber(channels[16],16)==='100')
 assert(index===16&&categoryCounts().get('Live now')===1)
 let loadedArgs;ready=true;player={loadVideoById:v=>loadedArgs=v}
 selectChannel(15);assert(loadedArgs.videoId==='liveID'&&!('startSeconds' in loadedArgs)&&!cinema&&$('restart').disabled)
 selectChannel(15);assert(cinema)
 state='none';await pollLive()
 assert(!cinema&&!broadcasts.length&&channels[index].id===host.id&&!liveWatch.size)
 livePass=true
}
testLive().catch(e=>{livePass=e.message+' '+e.stack})
"""#)
print(js.evaluateScript("livePass")!.toString()!)
precondition(js.evaluateScript("livePass===true")!.toBool())
print("PASS 83-slot cap, duplicate streams, numbering, upcoming to live to ended, tune at live edge, return to guide")
js.evaluateScript(#"""
let missingPass=false
async function testMissing(){
 for(const allowOld of [false,true]){
 const c={id:'UCO4rvxZ-bJ6uGDeSkMCmzEg',name:'Bay Area Buggs'}
 const request=async(route,p)=>route==='playlistItems'?{items:[{contentDetails:{videoId:p.pageToken||'recent'}}],nextPageToken:p.pageToken?undefined:'older'}:{items:[{id:p.id,snippet:{title:'Video',categoryId:'20',liveBroadcastContent:'none'},contentDetails:{duration:'PT21M'},status:{embeddable:allowOld&&p.id==='older'}}]}
 await populateChannel(request,c,'UU'+c.id.slice(2))
 category=allCategory
 assert(c.availability.checked===2&&c.availability.blocked===(allowOld?1:2))
 assert(rowMatches(c)&&available(c)===allowOld&&externalOnly(c)===!allowOld&&genres(c).includes('Gaming'))
 if(allowOld)assert(c.videos[0][0]==='older')
 hiddenIds.add(c.id);assert(!rowMatches(c));hiddenIds.delete(c.id)
 }
 missingPass=true
}
testMissing().catch(e=>{missingPass=e.message+' '+e.stack})
"""#)
print(js.evaluateScript("missingPass")!.toString()!)
precondition(js.evaluateScript("missingPass===true")!.toBool())
print("PASS blocked uploads, genre, hidden rows and older playable uploads")
js.evaluateScript(#"""
let pagePass=false
async function verifyPage(){
 const request=async route=>route==='playlistItems'?{items:[{contentDetails:{videoId:'abcdefghijk'}}]}:{items:[{id:'abcdefghijk',snippet:{title:'Video',categoryId:'20',liveBroadcastContent:'none'},contentDetails:{duration:'PT21M'},status:{embeddable:false}}]}
 const c={id:'UCO4rvxZ-bJ6uGDeSkMCmzEg',name:'Bay Area Buggs'}
 await populateChannel(request,c,'UU'+c.id.slice(2))
 const v=at(c,sec())
 assert(v.page&&v.id==='abcdefghijk'&&available(c)&&!externalOnly(c))
 const other={id:'UCO4rvxZ-bJ6uGDeSkMCmzEa',name:'Other'}
 await populateChannel(request,other,'UU'+other.id.slice(2))
 assert(available(other)&&at(other,sec()).page)
 const mixed=async route=>route==='playlistItems'?{items:['abcdefghijk','abcdefghijz'].map(videoId=>({contentDetails:{videoId}}))}:
 {items:['abcdefghijk','abcdefghijz'].map((id,i)=>({id,snippet:{title:id,categoryId:'20',liveBroadcastContent:'none'},
 contentDetails:{duration:'PT21M',contentRating:i?{ytRating:'ytAgeRestricted'}:{}},status:{embeddable:!i}}))}
 const both={id:c.id,name:'Mixed'}
 await populateChannel(mixed,both,'UU'+c.id.slice(2))
 assert(both.videos.length===2&&both.videos[1][4]==='age')
 const first=at(both,sec()),second=at(both,first.end)
 const restricted=first.ageRestricted?first:second
 assert(restricted.ageRestricted&&restricted.page&&first.page!==second.page)
 pagePass=true
}
verifyPage().catch(e=>{pagePass=String(e)})
"""#)
precondition(js.evaluateScript("pagePass===true")!.toBool())
print("PASS watch-page schedules for restricted channels")
js.evaluateScript(#"""
$('screen').getBoundingClientRect=()=>({left:0,top:0,width:1200,height:800})
for(const data of [101,150]){
 use([{name:'Test',id:'UCO4rvxZ-bJ6uGDeSkMCmzEg',videos:[['abcdefghijk','Check',900,'20']]}])
 tune(index)
 config.events.onError({data,target:{getVideoData:()=>({video_id:'other'})}})
 assert(!pageOpen)
 config.events.onError({data})
 assert(pageOpen&&!cinema&&shown.page)
 preview()
}
let testMessages=[]
window.webkit.messageHandlers.lineup.postMessage=m=>testMessages.push(m)
setCinema(false)
category=allCategory
use([{name:'Restricted',id:'UCO4rvxZ-bJ6uGDeSkMCmzEg',videos:[['abcdefghijk','Check',900,'20','age']]}])
selectChannel(index)
assert(!cinema&&pageOpen&&testMessages.some(m=>m.wide===false&&m.video===shown.id&&m.seconds===sec()-shown.start))
testMessages=[]
$('restart').onclick()
assert(testMessages.some(m=>m.video===shown.id&&m.seconds===0))
preview()
testMessages=[]
use([{name:'Watch page',id:'UCO4rvxZ-bJ6uGDeSkMCmzEg',videos:[['abcdefghijk','Check',900,'20','page']]}])
selectChannel(index)
assert(!cinema&&pageOpen&&testMessages.some(m=>m.wide===false&&m.video==='abcdefghijk'))
selectChannel(index)
assert(cinema&&pageOpen&&testMessages.at(-2).wide===true)
padAction('back')
assert(!cinema&&pageOpen&&testMessages.some(m=>m.wide===false))
selectChannel(index)
assert(cinema&&testMessages.filter(m=>m.video).length===1)
padAction('back')
assert(!cinema&&pageOpen&&testMessages.at(-2).wide===false)
$('restart').onclick();assert(!cinema&&pageOpen&&replay)
$('live').onclick();assert(!cinema&&pageOpen&&!replay)
clock=shown.end;tick();assert(!cinema&&pageOpen)
preview()
assert(!pageOpen)
"""#)
print("PASS orange channel preview, second selection fullscreen, back without reload, restart, go live and rollover")
js.evaluateScript(#"""
for(const state of [true,false]){
 signed=state;busy=state;buttons()
 assert($('accountButton').textContent==='Settings')
}
"""#)
print("PASS stable Settings label")
js.evaluateScript(#"""
broadcasts=[];category=allCategory
restore([fixture('test',['25'])])
assert(channels[0]===xboxChannel&&channelNumber(channels[0],0)==='02'&&channelNumber(channels[15],15)==='100')
assert(listed(xboxChannel)&&!available(xboxChannel))
switchCategory('Gaming');assert(listed(xboxChannel))
switchCategory('News');assert(!listed(xboxChannel))
switchCategory(allCategory)
let xboxEvents=[]
window.webkit.messageHandlers.lineup.postMessage=m=>xboxEvents.push(m)
selectChannel(0);selectChannel(0)
assert(xboxOpen&&xboxEvents.join(',')==='xbox')
let before=index;padAction('next');assert(index===before&&category===allCategory)
xboxReturned()
assert(!xboxOpen)
updateLive([])
assert(channels[0]===xboxChannel&&channels.filter(x=>x===xboxChannel).length===1)
"""#)
print("PASS Xbox 02, category routing, one launch per selection, controller isolation, return, live refresh")
js.evaluateScript(#"""
const originalConnect=connect
let quotaPass=false
async function testQuotaRecovery(){
 const first=Date.parse('2026-12-26T22:00:00Z')/1000
 assert(quotaReset(first)===Date.parse('2026-12-27T08:00:00Z')/1000)
 assert(quotaReset(Date.parse('2026-03-08T08:00:00Z')/1000)===Date.parse('2026-03-09T07:00:00Z')/1000)
 clock=first
 resetLive();hiddenIds.clear();category=allCategory;signed=true;active=false
 let calls=0,quota=true,cache=null,playlists=0
 const source=fixture('UCabcdefghijklmnopqrstuv',['20'])
 restore([source])
 window.webkit.messageHandlers.lineup.postMessage=s=>{if(s.startsWith('live:'))cache=JSON.parse(s.slice(5))}
 window.webkit.messageHandlers.account.postMessage=async m=>{
 if(m.op==='status')return true
 if(m.op!=='api')return false
 ++calls
 if(quota)throw Error('YouTube 403 · quotaExceeded')
 if(m.route==='playlistItems'){playlists++;return JSON.stringify({items:[{contentDetails:{videoId:'abcdefghijk'}}]})}
 assert(m.route==='videos')
 return JSON.stringify({items:[{id:'abcdefghijk',snippet:{title:'Live',channelId:source.id,liveBroadcastContent:'live'},status:{embeddable:true},liveStreamingDetails:{actualStartTime:new Date((clock-30)*1000).toISOString()}}]})
 }
 await connect('startup')
 assert(calls===3&&liveSources.length===1&&quotaUntil>sec()&&cache.quotaUntil===quotaUntil)
 await checkLive();assert(calls===5&&category===allCategory&&!categoryCounts().has('Live links'))
 resetLive();liveCache=cache;await connect('startup')
 assert(calls===7&&quotaUntil>sec()&&guideRetryAt>sec())
 clock=quotaUntil+2;quota=false
 await pollLive();assert(playlists===1&&broadcasts.length===1&&broadcasts[0].number===17)
 fullSyncAt=sec();saveLive();resetLive();liveCache=cache
 await connect('startup')
 assert(playlists===1&&broadcasts.length===1&&channels[15].stream.id==='abcdefghijk')
 clock+=130
 liveSources=[];await checkLive()
 assert(playlists===2&&!liveFailure&&$('notice').textContent.includes('1 live now'))
 quotaPass=true
}
testQuotaRecovery().catch(e=>{quotaPass=e.message+' '+e.stack})
"""#)
print(js.evaluateScript("quotaPass")!.toString()!)
precondition(js.evaluateScript("quotaPass===true")!.toBool())
print("PASS quota failure on startup, independent retries, Pacific reset, saved sources, cache restore, manual discovery")
js.evaluateScript(#"""
let independentPass=false
async function testIndependentLive(){
 resetLive();category=allCategory;active=false;hiddenIds.clear()
 const creators=Array.from({length:21},(_,i)=>fixture('UC'+String(i).padStart(22,'0'),['20']))
 restore(creators)
 let breakLater=false,seen=0
 window.webkit.messageHandlers.account.postMessage=async m=>{
 if(m.op==='status')return true
 if(m.op!=='api')return false
 if(m.route==='subscriptions'||m.route==='search')throw Error('YouTube 403 · quotaExceeded')
 if(m.route==='playlistItems'){
 if(++seen>20&&breakLater)throw Error('YouTube 403 · quotaExceeded')
 return JSON.stringify({items:[{contentDetails:{videoId:'abcdef12345'}}]})
 }
 return JSON.stringify({items:[{id:'abcdef12345',snippet:{title:'Live',channelId:creators[0].id,liveBroadcastContent:'live'},status:{embeddable:true},liveStreamingDetails:{actualStartTime:new Date((clock-30)*1000).toISOString()}}]})
 }
 await connect('startup')
 assert(quotaError($('status').textContent)&&!liveFailure&&!quotaUntil&&broadcasts.length===1)
 resetLive();restore(creators);breakLater=true;seen=0
 await checkLive()
 assert(!!quotaUntil&&broadcasts.length===1&&channels[15].number===17)
 assert(!categoryOrder.includes('Live links'))
 switchCategory(allCategory);stepCategory(1);assert(category===liveCategory&&listed(channels[15]))
 stepCategory(1);assert(category!=='Live links')
 switchCategory(allCategory)
 hiddenIds.add(creators[0].id);assert(!listed(creators[0]))
 independentPass=true
}
testIndependentLive().catch(e=>{independentPass=e.message+' '+e.stack})
"""#)
print(js.evaluateScript("independentPass")!.toString()!)
precondition(js.evaluateScript("independentPass===true")!.toBool())
print("PASS independent live discovery during guide quota errors, partial results, hidden creators and live category navigation")
js.evaluateScript(#"""
let fallbackPass=false
async function testLiveSearch(){
 resetLive();category=allCategory;active=false;hiddenIds.clear();signed=true
 const creators=Array.from({length:30},(_,i)=>fixture('UC'+String(i).padStart(22,'0'),['20']))
 creators[28].name='World News'
 creators[29].name='Test channel'
 restore(creators)
 let searched=[]
 window.webkit.messageHandlers.account.postMessage=async m=>{
 if(m.route!=='search')throw Error('YouTube 403 · quotaExceeded')
 const p=m.params
 assert(p.eventType==='live'&&p.type==='video'&&p.videoEmbeddable==='true')
 searched.push(p.channelId)
 return JSON.stringify({items:[{id:{videoId:'01234567890'},snippet:{title:'Not subscribed',channelId:'other',liveBroadcastContent:'live'}},{id:{videoId:'00000000000'},snippet:{title:'Upcoming',channelId:p.channelId,liveBroadcastContent:'upcoming'}},...(p.channelId===creators[28].id?[{id:{videoId:'abcdefghijk'},snippet:{title:'News',channelId:p.channelId,liveBroadcastContent:'live'}}]:[])]})
 }
 await discoverLive()
 assert(searched.length===24&&limitedSearch&&broadcasts.length===1&&channels[15].number===17&&channels[15].stream.name==='News')
 $('filter').value='Test channel';await checkLive()
 assert(searched.length===25&&searched[24]===creators[29].id&&broadcasts.length===1)
 await checkLive();assert(searched.length===25)
 searchState.used=100;clock+=61;await checkLive()
 assert(searched.length===25&&liveFailure&&broadcasts.length===1)
 fallbackPass=true
}
testLiveSearch().catch(e=>{fallbackPass=e.message+' '+e.stack})
"""#)
print(js.evaluateScript("fallbackPass")!.toString()!)
precondition(js.evaluateScript("fallbackPass===true")!.toBool())
print("PASS separate live search, channel identity, upcoming exclusion, targeted check, cache and daily cap")
js.evaluateScript(#"""
let tvPosts=[]
window.webkit.messageHandlers.lineup.postMessage=m=>tvPosts.push(m)
active=false;padUsing=false;padName=''
$('youtubeTV').onclick()
$('youtubeTV').onclick()
assert(tvOpen&&tvPosts.filter(m=>m==='youtubeTV').length===1)
let guideIndex=index
padAction('next');launchXbox()
assert(index===guideIndex&&!xboxOpen)
tvReturned()
assert(!tvOpen&&index===guideIndex)
"""#)
print("PASS YouTube TV launch, duplicate suppression, input isolation and guide return")
js.evaluateScript(#"""
limitedSearch=true;scanning=checking=false;liveFailure=''
channels=[];liveLabel()
assert($('liveScan').textContent==='Check live')
channels=[{id:'live:sample',owner:'UCsample',stream:{live:true}}]
liveLabel();assert($('liveScan').textContent==='● 1 live')
"""#)
let html=try! String(contentsOfFile:"guide.html",encoding:.utf8)
precondition(html.contains("Discover</button></header>") && html.components(separatedBy:"id=youtubeTV").count==2)
let header=html.components(separatedBy:"<header>")[1].components(separatedBy:"</header>")[0]
precondition(header.contains("Settings</button><button id=liveScan disabled>Check live</button><div class=bar "))
precondition(!header.contains("id=prev") && !header.contains("id=later"))
precondition(html.contains("header button,header #filter{height:38px}"))
for id in ["liveScan","filter","now"] {
 let pattern="id="+id+"(?=[ >])"
 precondition(header.range(of:pattern,options:.regularExpression) != nil)
 precondition(try! NSRegularExpression(pattern:pattern).numberOfMatches(in:html,range:NSRange(html.startIndex...,in:html))==1)
}
precondition(!html.contains("<h2>TV guide</h2>"))
print("PASS Discover, live count before divider, channel search and time controls")
js.evaluateScript(#"""
{
 const first={id:'UC'+'a'.repeat(22),name:'First',videos:[['aaaaaaaaaaa','A',600]]}
 const second={id:'UC'+'b'.repeat(22),name:'Second',videos:[['bbbbbbbbbbb','B',900]]}
 const list=[first,second],messages=[]
 window.webkit.messageHandlers.lineup.postMessage=m=>messages.push(m)
 connect=()=>{}
 broadcasts=[];submitting=false;padRow=null;tvOpen=xboxOpen=false
 boot(list)
 assert(!active)
 ready=true;player={loadVideoById:v=>last=v}
 selectChannel(channels.findIndex(c=>c.id===second.id))
 assert(messages.includes('last:'+second.id)&&$('source').hidden)
 const stream={id:'live:aaaaaaaaaaa',owner:first.id,name:'Live',number:17,stream:{id:'aaaaaaaaaaa',name:'Live',live:true,end:Infinity},videos:[['aaaaaaaaaaa','Live',0]]}
 broadcasts=[stream]
 channels=combineGuide(channels)
 selectChannel(15)
 selectChannel(0)
 assert(lastChannel===second.id&&messages.filter(m=>m.startsWith('last:')).length===1)
 xboxOpen=false
 ready=true;player={loadVideoById:v=>last=v}
 boot([second,first],{},null,lastChannel)
 assert(active&&index===16&&channels[index].id===second.id&&!replay&&last.videoId==='bbbbbbbbbbb'&&last.startSeconds===sec()-shown.start)
 for(const id of [stream.id,xboxChannel.id,'missing',second.id]){
  boot(list,{hidden:[second.id]},null,id)
  assert(!active)
 }
}
"""#)
print("PASS startup by ID, current guide time, hidden and absent channels, Xbox and live exclusions")
js.evaluateScript(#"""
{
 const creator={id:'UC'+'t'.repeat(22),name:'Sample creator',videos:[['aaaaaaaaaaa','Sample',900]]}
 const yt={id:'live:abcdef01234',owner:creator.id,name:'YouTube live',stream:{id:'abcdef01234',name:'Broadcast',live:true,start:sec()-60,end:Infinity},videos:[['abcdef01234','Broadcast',0]]}
 category=allCategory;hiddenIds.clear();broadcasts=[];padRow=null;setCinema(false)
 restore([creator]);updateLive([yt])
 const ytNumber=yt.number
 const tw=twitchRow({id:'123',name:'Streamer',login:'TestUser',icon:'https://example.org/a.png',title:'Live now',game:'Demo',started:new Date(Date.now()-30000).toISOString()})
 assert(tw.icon==='https://example.org/a.png')
 twitchRows=[tw];updateLive(broadcasts)
 assert(tw.number!==ytNumber&&yt.number===ytNumber&&broadcasts.length===1&&categoryCounts().get('Twitch')===1)
 assert(categoryCounts().get(liveCategory)===2&&channelNumber(creator,channels.length-1)==='100')
 switchCategory('Twitch');assert(listed(tw)&&!listed(yt))
 const previous=lastChannel
 let frame=null,create=document.createElement
 document.createElement=tag=>tag==='iframe'?(frame=node()):node()
 selectChannel(channels.indexOf(tw))
 assert(!cinema&&twPlaying&&frame.src.includes('player.twitch.tv/?parent=ca.dforward.dial')&&frame.src.includes('channel=testuser')&&$('unsubscribe').disabled&&$('restart').disabled)
 reportPlayback('twitch',true);assert($('playToggle').textContent==='Ⅱ Pause')
 reportPlayback('twitch',false);assert($('playToggle').textContent==='▶ Play')
 const original=frame
 onYouTubeIframeAPIReady();selectChannel(index)
 assert(cinema&&frame===original&&previous===lastChannel)
 padAction('back');assert(!cinema&&twPlaying&&frame===original)
 updateLive([]);assert(twPlaying&&channels[index]===tw&&frame===original)
 twitchRows=[];updateLive([yt])
 assert(!twPlaying&&category===allCategory&&channels.includes(yt))
 twitchRows=[tw];updateLive(broadcasts);selectChannel(channels.indexOf(tw));$('hide').onclick()
 assert(!twPlaying&&!listed(tw)&&hiddenRows().some(c=>c.id===tw.owner))
 document.createElement=create
}
"""#)
print("PASS mixed Twitch and YouTube live rows, numbering, fullscreen, player isolation, offline removal and hiding")
js.evaluateScript(#"""
{
 const one={id:'UC'+'a'.repeat(22),name:'First',videos:[['aaaaaaaaaaa','A',600]]}
 const two={id:'UC'+'b'.repeat(22),name:'Second',videos:[['bbbbbbbbbbb','B',900]]}
 const orange={id:'UC'+'c'.repeat(22),name:'Orange',videos:[['ccccccccccc','C',900,null,'page']]}
 const yt={id:'live:abcdef01234',owner:one.id,name:'Stream',stream:{id:'abcdef01234',name:'Broadcast',live:true,start:sec()-60,end:Infinity},videos:[['abcdef01234','Broadcast',0]]}
 const messages=[]
 window.webkit.messageHandlers.lineup.postMessage=m=>messages.push(m)
 hiddenIds.clear();twitchRows=[];broadcasts=[];tvOpen=xboxOpen=false
 category=allCategory;setCinema(false)
 restore([one,two,orange]);updateLive([yt])
 let load=null
 ready=true;player={loadVideoById:v=>load=v}
 category=liveCategory;$('filter').value='missing'
 assert(tuneNumber('101').includes('Second')&&category===allCategory&&!$('filter').value&&!cinema&&load.videoId==='bbbbbbbbbbb')
 const before=load
 assert(tuneNumber('101').includes('Second')&&load===before&&!cinema)
 assert(channels[numberIndex('999')].id===orange.id)
 assert(channels[numberIndex('57')].id===yt.id)
 assert(channels[numberIndex('59')].id===one.id)
 assert(tuneNumber('99').includes('First'))
 assert(tuneNumber('101').includes('Second'))
 const currentLoad=load
 hiddenIds.add(one.id);assert(tuneNumber('100').includes('Second')&&load===currentLoad);hiddenIds.clear()
 $('settings').open=true;assert(tuneNumber('100')===''&&load===currentLoad);$('settings').open=false
 document.activeElement={matches:()=>true};assert(tuneNumber('100')===''&&load===currentLoad);document.activeElement=null
 assert(channels[numberIndex('1')]===xboxChannel)
 setCinema(true)
 assert(tuneNumber('17').includes('Stream')&&cinema&&load.videoId===yt.stream.id)
 assert(tuneNumber('100').includes('First')&&cinema&&load.videoId==='aaaaaaaaaaa')
 assert(tuneNumber('102').includes('Orange')&&pageOpen&&cinema&&messages.some(m=>m.wide&&m.video==='ccccccccccc'))
 setCinema(false);assert(tuneNumber('102').includes('Orange')&&!cinema)
 assert(tuneNumber('02')===''&&xboxOpen&&messages.includes('xbox'))
}
"""#)
print("PASS direct channel tuning, filters, hidden and missing channels, editing, live slots, fullscreen, orange channels and Xbox")
js.evaluateScript(#"""
{
 tvOpen=xboxOpen=false;setCinema(false);hiddenIds.clear();broadcasts=[];twitchRows=[]
 const vid=(id,age,kind=null)=>[id,id,600,'20',kind,clock-age]
 const a={id:'UC'+'a'.repeat(22),name:'Alpha',videos:[vid('aaaaaaaaaaa',30),vid('bbbbbbbbbbb',week),vid('ccccccccccc',-3)]}
 const b={id:'UC'+'b'.repeat(22),name:'Beta',videos:[vid('ddddddddddd',20,'page'),vid('aaaaaaaaaaa',30)]}
 restore([a,b])
 assert(channels[1]===newChannel&&channelNumber(newChannel,1)==='03'&&channelNumber(channels[15],15)==='100')
 assert(newChannel.videos.length===2&&newChannel.videos[0][0]==='ddddddddddd'&&newChannel.videos[0][4]==='page')
 hiddenIds.add(b.id);rebuildNew();assert(newChannel.videos.length===1)
 ready=true;player={loadVideoById:v=>last=v}
 assert(tuneNumber('3').includes('Dial Recents')&&shown.creator==='Alpha'&&last.videoId==='aaaaaaaaaaa')
 assert(!$('hide').disabled&&$('unsubscribe').disabled&&lastChannel==='dial-new')
 ready=true;player={loadVideoById:v=>last=v}
 restore([a,b],lastChannel);assert(active&&index===1)
 clock+=4;tick();assert(newChannel.videos.length===2)
 clock+=week;tick();assert(!available(newChannel)&&listed(newChannel)&&index!==1)
}
"""#)
print("PASS Dial Recents date window, duplicate removal, hidden creators, orange listings, number tuning, resume and expiry")
js.evaluateScript(#"""
{
 const item=(id,age,categoryId,tags=[])=>videoRecord({id,snippet:{title:id,publishedAt:new Date((clock-age)*1000).toISOString(),categoryId,tags}},600)
 const station={id:'UC'+'c'.repeat(22),name:'News Network',videos:[
 item('newsOther01',5,'20',['newsletter']),item('newsVideo01',300,'25'),item('newsVideo02',60,'22',['News']),item('newsExpired',week,'25')]}
 const hidden={id:'UC'+'d'.repeat(22),name:'Hidden',videos:[item('hiddenNews1',1,'25')]}
 hiddenIds.add(hidden.id);restore(JSON.parse(JSON.stringify([station,hidden])))
 assert(channels[2]===newsChannel&&channelNumber(newsChannel,2)==='04'&&channelNumber(channels[15],15)==='100')
 assert(newsChannel.videos.map(v=>v[0]).join(',')==='newsVideo02,newsVideo01')
 assert(newChannel.videos.length===3&&newChannel.name==='Dial Recents')
 switchCategory('News');assert(listed(newsChannel)&&!listed(newChannel))
 ready=true;player={loadVideoById:v=>last=v}
 assert(tuneNumber('4').includes('Dial News')&&shown.creator==='News Network'&&last.videoId==='newsVideo02')
 assert(lastChannel==='dial-news'&&!$('hide').disabled&&$('unsubscribe').disabled)
 assert(at(newsChannel,shown.end).id==='newsVideo01')
 assert(assignLive([{owner:'x',id:'old',stream:{start:1}}],[{id:'old',number:14}])[0].number===17)
}
"""#)
print("PASS Dial News category, tags, recency, hidden channels, guide, direct tuning, playback order and live migration")
let stations = try! String(contentsOfFile:"ca_stingray.m3u",encoding:.utf8)
js.setObject(stations,forKeyedSubscript:"stationList" as NSString)
js.evaluateScript(#"""
{
 const rows=parseMusic(stationList)
 assert(rows.length===55&&rows[0].number===3000&&rows[54].number===3054)
 assert(new Set(rows.map(c=>c.name)).size===55&&new Set(rows.map(c=>c.id)).size===55)
 assert(parseMusic('#EXTM3U\r\n#EXTINF:-1,Unsafe\r\nhttps://lotus.stingray.com.invalid/test.m3u8').length===0)
 assert(parseMusic('#EXTM3U\n#EXTINF:-1,Unsafe\nfile:///tmp/test.m3u8').length===0)
 const host={id:'UC'+'m'.repeat(22),name:'Channel',videos:[['ordinaryvid','Ordinary',650,'20']]}
 hiddenIds.clear();broadcasts=[];twitchRows=[];padRow=null;category=allCategory;setCinema(false)
 musicRows=rows;restore([host])
 assert(liveRowCount()===0&&channelNumber(channels[15],15)==='100'&&categoryCounts().get('Music')===55)
 switchCategory('Music');assert(listed(rows[0])&&!listed(host))
 switchCategory(liveCategory);assert(!inCategory(rows[0])||category===allCategory)
 const oldCreate=document.createElement
 let stops=0
 document.createElement=tag=>tag!=='video'?node():Object.assign(node(),{
 play(){this.paused=false;this.onplaying();return Promise.resolve()},
 pause(){this.paused=true;this.onpause()},load(){stops++},remove(){},removeAttribute(){this.src=''}
 })
 assert(tuneNumber('3000').includes(rows[0].name)&&musicPlayer.src===rows[0].stream.url&&shown.music)
 assert($('unsubscribe').hidden&&$('restart').disabled&&$('cc').disabled&&!cinema)
 const first=musicPlayer;pausePad();assert(first.paused);pausePad();assert(!first.paused)
 selectChannel(index);assert(cinema&&musicPlayer===first)
 onYouTubeIframeAPIReady();assert(musicPlayer===first)
 assert(tuneNumber('3054').includes(rows[54].name)&&cinema&&stops===1&&!first.src)
 first.onerror();assert(musicPlayer&&active)
 updateLive([]);assert(channels[index]===rows[54]&&channels.length===71)
 musicPlayer.onerror();assert(!musicPlayer&&!active&&!cinema&&$('notice').textContent.includes('unavailable'))
 selectChannel(index);assert(musicPlayer)
 $('hide').onclick();assert(!musicPlayer&&!listed(rows[54])&&hiddenRows().some(c=>c===rows[54]))
 document.createElement=oldCreate
}
"""#)
print("PASS 55 music stations, safe URL parsing, category, numbering, player isolation, pause, fullscreen, cleanup, error and hide")
js.evaluateScript(#"""
{
 let prefs
 window.webkit.messageHandlers.lineup.postMessage=s=>{if(typeof s==='string'&&s.startsWith('prefs:'))prefs=JSON.parse(s.slice(6))}
 const host={id:'UC'+'p'.repeat(22),name:'Other music',videos:[['ytMusicTest','Sample',600,'10']]}
 const openGuide=p=>boot([host],p,null,'','auto',stationList)
 openGuide({hidden:[musicRows[1].id]})
 assert(musicEnabled&&$('musicState').textContent==='On'&&categoryCounts().get('Music')===55)
 const previous=channels[index]
 $('musicToggle').onclick()
 assert(!prefs.musicEnabled&&!channels.some(c=>c.music)&&channels[index]===previous&&categoryCounts().get('Music')===1)
 openGuide(prefs);updateLive([])
 assert(!musicEnabled&&$('musicState').textContent==='Off'&&channels[numberIndex('3000')].id===host.id)
 $('musicToggle').onclick()
 assert(prefs.musicEnabled&&channels.filter(c=>c.music).length===55&&!visible(musicRows[1]))
 let stopped=false
 index=channels.indexOf(musicRows[0]);shown=channels[index].stream;active=true
 musicPlayer={pause(){stopped=true},removeAttribute(){},load(){},remove(){}}
 $('musicToggle').onclick()
 assert(stopped&&!musicPlayer&&!active&&channels[index].id===host.id&&!channels.some(c=>c.music))
}
"""#)
print("PASS Stingray switch, saved preferences, channel hiding, other music, active stream cleanup and guide return")
js.evaluateScript(#"""
{
 let prefs
 window.webkit.messageHandlers.lineup.postMessage=s=>{if(typeof s==='string'&&s.startsWith('prefs:'))prefs=JSON.parse(s.slice(6))}
 const t=twitchRow({id:'abc',login:'streamer',name:'Streamer',title:'Example',started:new Date(Date.now()).toISOString()})
 twConnected=true;twitchRows=[t];updateLive([])
 const musicBefore=musicEnabled
 assert(channels.includes(t))
 $('twToggle').onclick()
 assert(!prefs.twitchEnabled&&twConnected&&!channels.includes(t)&&musicBefore===prefs.musicEnabled)
 boot(saved,prefs)
 assert(!twitchEnabled&&$('twState').textContent==='Off')
 $('twToggle').onclick()
 assert(twitchEnabled&&prefs.twitchEnabled&&$('twState').textContent==='On')
 $('twManage').onclick();assert($('twSettings').open)
 padAction('back');assert(!$('twSettings').open)
}
"""#)
precondition(html.contains("Streamed from IPTV-ORG.") && !html.contains("<details id=twSettings>"))
print("PASS Twitch controls, guide removal, login retention, controller back and independent preferences")
let twitchCard = html.components(separatedBy:"<section id=twitchCard")[1].components(separatedBy:"</section>")[0]
precondition(twitchCard.contains("id=twToggle") && twitchCard.components(separatedBy:"id=twToggle")[1].contains("id=twManage"))
precondition(html.components(separatedBy:"id=twManage>").count==2)
js.evaluateScript(#"""
{
 const before=hiddenRows().length
 hiddenIds.add('twitch:exampletest')
 hiddenList()
 assert($('hiddenTotal').textContent===String(before+1))
 hiddenIds.delete('twitch:exampletest');refreshTools()
 assert($('hiddenTotal').textContent===String(before))
}
"""#)
print("PASS grouped Twitch controls and Hidden Channels count")
js.evaluateScript(#"""
{
 const fakeRow=()=>{
  const button={classList:{toggle(k,v){this[k]=v}}}
  const slot={classList:{toggle(k,v){this[k]=v}},program:{start:clock-30,end:clock+120}}
  return {firstElementChild:button,querySelectorAll(){return [slot]},slot}
 }
 const old=fakeRow(),next=fakeRow()
 const before=renderedGuide
 before.rows=new Map([[0,old],[1,next]]);before.selected=0
 const previous=index;index=1
 updateSelection()
 assert(renderedGuide===before&&next.slot.classList.chosen&&old.slot.classList.current&&!old.firstElementChild.classList.chosen)
 index=previous
}
"""#)
print("PASS tuning changes two rows without rebuilding the guide")

js.evaluateScript(#"""
{
 let cached='',step=0
 function checkRefresh(ok){step++;if(!ok)throw Error('Refresh step '+step+' '+[index,padRow,channels[index]?.name,musicRows.length])}
 window.webkit.messageHandlers.lineup.postMessage=s=>{if(s.startsWith('stations:'))cached=s.slice(9)}
 const host={id:'UC'+'p'.repeat(22),name:'Host',videos:[['ytMusicTest','Sample',600,'10']]}
 const playlist='#EXTM3U\n#EXTINF:-1,First\nhttps://lotus.stingray.com/a.m3u8'
 const extra='\n#EXTINF:-1,Second\nhttps://lotus.stingray.com/b.m3u8'
 boot([host],{musicEnabled:false},null,'','auto',stationList)
 applyMusicDirectory(playlist)
 checkRefresh(!cached&&!channels.some(c=>c.music))
 $('musicToggle').onclick()
 applyMusicDirectory(playlist)
 checkRefresh(cached===playlist&&musicRows.length===1)
 const a=musicRows[0]
 index=padRow=channels.indexOf(a);shown=a.stream;active=true
 $('settings').open=true
 let stopped=false
 const playing=musicPlayer={pause(){stopped=true},removeAttribute(){},load(){},remove(){}}
 applyMusicDirectory('#EXTM3U'+extra+playlist.slice(7))
 checkRefresh(channels[index].id===a.id&&channels[index].number===3001&&padRow===index&&musicPlayer===playing&&!stopped)
 applyMusicDirectory('<html>error</html>')
 checkRefresh(musicRows.length===2&&musicPlayer===playing)
 applyMusicDirectory('#EXTM3U'+extra)
 checkRefresh(stopped&&!musicPlayer&&channels[index].name==='Second')
}
"""#)
print("PASS disabled directory, cached lineup, active station reorder, invalid feed and station removal")
js.evaluateScript(#"""
{
 $('settings').open=false
 boot([{id:'UC'+'n'.repeat(22),name:'Normal',videos:[['sampleVideo','News',600]]}],{musicEnabled:false},null,'','auto',stationList)
 assert(ipSelected.length===0&&!channels.some(c=>c.iptv)&&ipFiles.includes('ca.m3u')&&!ipFiles.includes('ca_stingray.m3u'))
 assert(!ipFile('../ca.m3u'))
 const raw='#EXTM3U\n#EXTINF:-1 tvg-id="Example.ca@SD",Example (720p)\nhttps://cdn.example.com/live.m3u8\n#EXTINF:-1,Unsafe\nfile:///bad.m3u8'
 const stations=parseIPTV(raw,'ca.m3u')
 assert(stations.length===1&&stations[0].tvg==='Example.ca@SD')
 ipSelected=['ca.m3u'];ipLists.set('ca.m3u',stations.concat(parseIPTV(raw.replace('live.m3u8','backup.m3u8'),'ca.m3u')));applyIPTV()
 const c=ipRows[0]
 assert(categoryCounts().get('IPTV')===1&&c.number===4000&&liveRowCount()===0)
 switchCategory('IPTV');assert(listed(c))
 c.schedule=[[sec()-60,sec()+300,'Current show'],[sec()+300,sec()+900,'Following show']]
 const old=document.createElement
 document.createElement=tag=>tag!=='video'?node():Object.assign(node(),{
 play(){return Promise.resolve()},pause(){},load(){},remove(){},removeAttribute(){}})
 assert(tuneNumber('4000').includes('Example')&&musicPlayer.src===c.stream.url&&shown.iptv)
 musicPlayer.onerror();assert(musicPlayer.src.endsWith('backup.m3u8'))
 assert($('title').textContent==='Current show'&&$('next').textContent.includes('Following show'))
 assert($('unsubscribe').hidden&&$('restart').disabled)
 $('musicToggle').onclick();assert(channels[index]===c)
 selectChannel(index);assert(cinema)
 ipSelected=[];applyIPTV()
 assert(!cinema&&!musicPlayer&&!channels.some(c=>c.iptv))
 document.createElement=old
}
"""#)
print("PASS IPTV defaults, playlist selection, filtering, time slots, tuning, fullscreen and removal")
js.evaluateScript(#"""
{
 const logos=indexLogos([
  {channel:'Sample.ca',feed:null,in_use:true,url:'https://cdn.example.org/generic.png'},
  {channel:'Sample.ca',feed:'HD',in_use:true,url:'https://cdn.example.org/hd.png'},
  {channel:'Sample.ca',feed:'HD',in_use:false,url:'https://cdn.example.org/old.png'},
  {channel:'Sample.ca',feed:'HD',in_use:true,url:'file:///private.png'}
 ])
 const exact=logoChoices({tvg:'Sample.ca@HD'},logos)
 assert(exact.length===2&&exact[0].endsWith('hd.png')&&exact[1].endsWith('generic.png'))
 assert(logoChoices({tvg:'Sample.ca@SD'},logos)[0]===exact[1])
 assert(!logoChoices({tvg:'Unknown.ca'},logos).length)
 assert(logoChoices({name:'Sample Channel [Geo-blocked]',file:'ca.m3u'},logos)[0]===exact[1])
 assert(!logoChoices({name:'Sample',file:'us.m3u'},logos).length)
 assert(parseMusic(stationList)[0].tvg==='QelloConcertsbyStingray.ca@SD')
 const entry=parseIPTV('#EXTM3U\n#EXTINF:-1 tvg-logo="https://cdn.example.org/local.png",Local\nhttps://cdn.example.org/live.m3u8','ca.m3u')[0]
 assert(logoChoices(entry,logos)[0].endsWith('local.png'))
}
"""#)
print("PASS IPTV and Stingray logos, feed matching, HTTPS filtering and fallbacks")
js.evaluateScript(#"""
{
 const t=sec()
 const direct=[[t,t+600,'Provider'],[t+1200,t+1800,'Direct next']]
 const fallback=[[t-900,t-100,'Previous'],[t,t+900,'Duplicate'],[t+600,t+1200,'Gap'],[t+7*86400,t+8*86400,'Too late']]
 const result=combineListings(direct,fallback)
 assert(result.map(r=>r[2]).join('|')==='Previous|Provider|Gap|Direct next')
 const row={schedule:[]}
 ipGuideRun={revision:ipRevision,byID:new Map([['a',row]]),timer:1}
 ipGuideEvent(ipRevision-1,{id:'a',rows:direct})
 assert(!row.schedule.length)
 ipGuideEvent(ipRevision,{id:'a',rows:direct,total:3,done:2})
 assert(row.schedule.length===2&&$('ipProgress').max===3&&$('ipProgress').value===2)
 ipGuideRun=null
}
"""#)
print("PASS guide priority, seven-day window, progress and stale download rejection")
js.evaluateScript(#"""
{
 const oldCreate=document.createElement
 document.createElement=tag=>tag!=='video'?node():Object.assign(node(),{
   play(){return Promise.resolve()},pause(){},load(){},remove(){},removeAttribute(){}})
 const file='ca_pluto.m3u',url='https://jmp2.uk/plu-62e925bc68d18a00077bb990.m3u8'
 const raw='#EXTM3U\n#EXTINF:-1 tvg-id="",48 Hours\n'+url+'\n#EXTINF:-1 tvg-id="Second.ca@SD",Second\nhttps://cdn.example.org/second.m3u8'
 const list=parseIPTV(raw,file),key='iptv:PlutoTV/ca#62e925bc68d18a00077bb990'
 const messages=[]
 window.webkit.messageHandlers.lineup.postMessage=s=>messages.push(s)
 assert(list[0].resumeKey===key&&list[1].resumeKey==='iptv:Second.ca@SD')
 ipSelected=[file];ipLists.set(file,list);applyIPTV()
 selectChannel(channels.indexOf(ipRows[0]))
 assert(messages.includes('last:'+key)&&musicPlayer.src===url)
 closeMusic();ipRows=[];ipLists.clear();ipSelected=[]
 boot([],{musicEnabled:false},null,key)
 assert(!active)
 ipSelected=[file];pendingIPResume=key
 ipLists.set(file,[list[1],list[0]])
 applyIPTV();resumeIPTV()
 assert(active&&musicPlayer.src===url&&channels[index].number===4001&&!pendingIPResume)
 pendingIPResume=key
 selectChannel(channels.indexOf(ipRows[0]));resumeIPTV()
 assert(shown.name==='Second'&&lastChannel==='iptv:Second.ca@SD')
 closeMusic();active=false;lastChannel=pendingIPResume=key;hiddenIds.add(list[0].id)
 resumeIPTV();assert(!active&&!pendingIPResume)
 hiddenIds.clear()
 document.createElement=oldCreate
}
"""#)
print("PASS IPTV saved station, delayed resume after reorder, user override, hidden station and Pluto native ID")
js.evaluateScript(#"""
{
 const create=document.createElement
 document.createElement=tag=>tag!=='video'?node():Object.assign(node(),{
   play(){return Promise.resolve()},pause(){},load(){},remove(){},removeAttribute(){}})
 let timeout,stored
 window.setTimeout=(fn,ms)=>{assert(ms===20000);timeout=fn;return 42}
 window.clearTimeout=n=>{assert(n===42);timeout=null}
 window.webkit.messageHandlers.lineup.postMessage=s=>{if(typeof s==='string'&&s.startsWith('prefs:'))stored=JSON.parse(s.slice(6))}
 const c=ipRows[0],i=channels.indexOf(c)
 c.stream.urls=['https://example.org/a.m3u8','https://example.org/b.m3u8']
 assert(!ipAutoHide)
 tune(i);musicPlayer.onerror();musicPlayer.onerror();assert(visible(c))
 $('ipHideToggle').onclick();assert(ipAutoHide&&stored.ipAutoHide)
 tune(i);musicPlayer.onerror();assert(visible(c)&&musicPlayer.src.endsWith('/b.m3u8'))
 musicPlayer.onplaying();assert(!timeout);musicPlayer.onerror();assert(visible(c))
 tune(i);const stale=timeout;tune(i);stale();assert(musicPlayer.src.endsWith('/a.m3u8'))
 window.navigator={onLine:false}
 timeout();timeout();assert(visible(c))
 window.navigator.onLine=true
 tune(i);timeout();timeout()
 assert(!visible(c)&&!lastChannel&&hiddenRows().includes(c)&&stored.ipHidden.includes(c.resumeKey))
 const box=$('hiddenList'),buttons=[]
 box.append=b=>buttons.push(b)
 hiddenList();buttons.find(b=>b.textContent.includes(c.name)).onclick()
 assert(visible(c)&&stored.ipHidden.length===0)
 tune(i);musicPlayer.onerror();musicPlayer.onerror();assert(!visible(c))
 const other=ipRows[1];hiddenIds.add(other.id)
 $('ipHideToggle').onclick();assert(visible(c)&&!visible(other)&&!ipAutoHide)
 hiddenIds.clear()
 document.createElement=create
}
"""#)
print("PASS IPTV auto-hide opt-in, fallback feeds, timeout, offline and stale errors, manual restore and toggle off")
js.evaluateScript(#"""
let batchesPassed=false
async function testPages(){
 const current=ipRows[0],i=channels.indexOf(current),t=sec()
 let fire=null
 globalThis.setTimeout=fn=>{fire=fn;return 1}
 globalThis.clearTimeout=()=>{fire=null}
 current.schedule=[]
 const track={children:[],append(b){this.children.push(b)},replaceChildren(){this.children=[]}}
 renderedGuide={channels,rows:new Map([[i,{querySelector:()=>track}]])}
 const run=ipGuideRun={revision:ipRevision,dirty:new Set(),byID:new Map([[current.id,current]])}
 const mock={async postMessage(request){
   if(request.action==='direct')return {events:[{id:current.id,rows:[[t-3600,t+3600,'First']]}],finished:false}
   fire()
   assert(track.children[0].program.name==='First')
   return {events:[{id:current.id,rows:[[t-3600,t+3600,'Updated']]}],finished:true,success:true}
 }}
 const ok=await collectIPListings(mock,run,[current.id],false)
 assert(ok&&track.children[0].program.name==='Updated'&&!run.timer)
 batchesPassed=true
}
testPages().catch(e=>{batchesPassed=e.toString()+' '+e.stack})
"""#)
guard js.evaluateScript("batchesPassed===true")!.toBool() else { print(js.evaluateScript("String(batchesPassed)")!.toString()!);exit(1) }
print("PASS incremental EPG track redraw before completion and final page flush")
js.evaluateScript(#"""
let scanPassed=false
async function testAutoScan(){
 const mk=(id,urls)=>({id:'iptv:'+id,name:id,iptv:true,stream:{urls},schedule:[],videos:[]})
 const broken=mk('failed',['bad','bad2']),backup=mk('backup',['bad','good']),unknown=mk('unknown',['error']),manual=mk('manual',['good'])
 const originals=ipRows
 ipRows=[broken,backup,unknown,manual]
 let calls=[],recover=false,paint
 window.setTimeout=fn=>{paint=fn;return 5}
 window.clearTimeout=()=>{paint=null}
 hiddenIds.add(manual.id)
 ipHidden.clear();ipAutoHide=false
 window.webkit.messageHandlers.iptv={async postMessage(m){
   if(m.action==='stopScan')return true
   calls.push(m.url)
   return recover||m.url==='good'?'available':m.url==='error'?'unknown':'unavailable'
 }}
 await scanIPTV();assert(!calls.length)
 ipAutoHide=true
 await scanIPTV()
 assert(ipHidden.size===1&&!visible(broken)&&visible(backup)&&visible(unknown))
 assert(calls.length===5&&calls.includes('good')&&!visible(manual))
 assert($('ipScanStatus').textContent.includes('1 auto-hidden'))
 recover=true
 await scanIPTV()
 assert(visible(broken)&&!visible(manual)&&!ipHidden.size)
 window.navigator.onLine=false
 calls=[];await scanIPTV();assert(!calls.length)
 window.navigator.onLine=true
 let finish
 ipRows=[broken]
 window.webkit.messageHandlers.iptv.postMessage=m=>m.action==='probe'?new Promise(r=>finish=r):Promise.resolve(true)
 const pending=scanIPTV()
 $('ipHideToggle').onclick();finish('unavailable');await pending
 assert(!ipAutoHide&&visible(broken)&&!ipHidden.size)
 hiddenIds.clear();ipRows=originals
 scanPassed=true
}
testAutoScan().catch(e=>{scanPassed=e.toString()+' '+e.stack})
"""#)
guard js.evaluateScript("scanPassed===true")!.toBool() else { print(js.evaluateScript("String(scanPassed)")!.toString()!);exit(1) }
print("PASS background station checks, backup success, offline, recovery, manual hides and cancellation")
js.evaluateScript(#"""
{
 const row=(name,tvg='',schedule=[])=>({name,tvg,id:'iptv:'+name,iptv:true,stream:{},videos:[],schedule})
 const sports=row('Sports test','Example.ca@HD'),news=row('Global News BC'),other=row('Unknown station')
 const kids=row('Junior TV','Kids.ca@SD')
 const series=row('Shows','',[ [sec(),sec()+600,'Episode 1',['Series','Comedy']] ])
 ipCatalog={'Example.ca':['sports','sports'],'Kids.ca':['kids','animation']}
 channels=[sports,news,kids,other,series]
 hiddenIds.clear();ipHidden.clear();category=allCategory
 assert(categoryCounts().get('IPTV')===5&&categoryCounts().get('Sports')===1)
 assert(genres(news)[0]==='News'&&genres(other)[0]==='Other')
 assert(genres(series).includes('TV Series')&&genres(series).includes('Comedy'))
 assert(genres(kids).includes('Animation')&&genres(kids).includes('Kids'))
 category='Animation';assert(inCategory(kids)&&!inCategory(sports)&&guideGenre(kids)==='Animation')
 category='IPTV';assert(channels.every(inCategory))
 hiddenIds.add(kids.id);assert(!categoryCounts().has('Animation')&&categoryCounts().get('IPTV')===4)
 hiddenIds.clear()
 let prefs
 window.webkit.messageHandlers.lineup.postMessage=s=>{if(s.startsWith('prefs:'))prefs=JSON.parse(s.slice(6))}
 categoryColours=true;$('categoryColours').onclick()
 assert(!prefs.categoryColours&&$('colourState').textContent==='Off'&&category==='IPTV')
 assert(categoryOrder.every(c=>/^#[0-9a-f]{6}$/i.test(categoryPalette[c])))
 assert(new Set(Object.values(categoryPalette)).size===categoryOrder.length)
 const before=categoryCounts().get('Music')
 other.schedule=[[sec(),sec()+600,'Live',['Music']]]
 const r=ipGuideRun={revision:ipRevision,dirty:new Set([other])}
 ipGuidePaint(r)
 assert(!before&&categoryCounts().get('Music')===1&&inCategory(other))
 ipGuideRun=null
}
"""#)
print("PASS IPTV station and EPG genres, multiple categories, hidden counts, unique colours, preference and live recategorization")

precondition(!html.contains(".colourGuide .row .station::before"))
precondition(html.contains(".colourGuide #categoryTabs button::before") && html.contains(".colourGuide .row:not(.watchRow) .slot"))
precondition(html.contains("<span>Colour categories</span>") && html.contains(".settingRow strong,#categoryColours>span:first-child"))
precondition(html.contains("id=ipManage><span>IPTV-ORG") && !source.contains("'IPTV-ORG'"))
print("PASS IPTV guide labels, Settings attribution, matching preference typography and no station bar")
js.evaluateScript(#"""
let versionChecks=false
async function checkVersion(){
 const t=sec(),sub={name:'Channel',id:'UCdemo',videos:[['video','Game',100,20]]}
 let stored
 window.webkit.messageHandlers.lineup.postMessage=s=>{if(s.startsWith('prefs:'))stored=JSON.parse(s.slice(6))}
 channels=saved=[sub];category=allCategory;index=0
 const original=genres(sub).join()
 ytSet(sub.id,'News')
 assert(stored.ytCategories[sub.id]==='News'&&guideGenre(sub)==='News'&&categoryCounts().get('News')===1)
 ytSet(sub.id,'')
 assert(!stored.ytCategories[sub.id]&&genres(sub).join()===original)
 const station=id=>({id,name:id,tvg:id,iptv:true,stream:{},videos:[],schedule:[]})
 const a=station('one'),b=station('two')
 ipRows=[a,b];channels=[sub,a,b];ipSelected=['ca.m3u'];ipLastUpdate=0;ipReady=false;ipHideMissing=false
 $('ipGuideToggle').onclick()
 assert(stored.ipHideMissing&&visible(b))
 let finish
 window.webkit.messageHandlers.iptv={postMessage:m=>{
   assert(m.force)
   if(m.action==='community')return new Promise(resolve=>finish=resolve)
   return Promise.resolve({finished:true,success:true,events:[{id:a.id,rows:[[t-60,t+600,'Show']]},{complete:true,updated:t}]})
 }}
 $('ipProgress').removeAttribute=()=>{}
 const rev=++ipRevision
 const download=loadIPGuides([a.id,b.id],rev,true)
 await Promise.resolve()
 assert(visible(b)&&!ipLastUpdate)
 finish({two:[[t+30,t+500,'Next']]})
 const result=await download
 ipFinished(rev-1,true,t)
 assert(visible(b)&&!ipLastUpdate)
 ipFinished(rev,result.ok,result.updated)
 assert(!visible(b)&&visible(a)&&stored.ipLastUpdate===t&&!hiddenRows().includes(b))
 ipFilter(t+30);assert(visible(b))
 ipFinished(rev,false,t+60)
 assert(visible(b)&&ipLastUpdate===t&&!ipReady)
 ipFinished(rev,true,t)
 $('ipGuideToggle').onclick()
 assert(visible(b)&&!stored.ipHideMissing)
 versionChecks=true
}
checkVersion().catch(e=>{versionChecks=String(e)+' '+e.stack})
"""#)
guard js.evaluateScript("versionChecks===true")!.toBool() else {print(js.evaluateScript("String(versionChecks)")!.toString()!);exit(1)}
print("PASS local category overrides, automatic reset, manual guide download, delayed and stale results, schedule filtering, return, timestamp and failure recovery")
precondition(html.contains(".station:is(.padFocus,:focus-visible)::after{border:3px solid #fff") &&
             html.contains("--logo-corners:var(--guide-radius) 0 0 var(--guide-radius)") &&
             html.contains("clip-path:inset(0 round var(--logo-corners))") &&
             html.contains(".stationPhoto,.stationLogo{display:block;border-radius:inherit;"))
print("PASS channel photos and filtered logos share the guide’s left corner mask")
precondition(html.contains(".avatar.hasLogo{background:linear-gradient") && html.contains(".stationLogo{opacity:1;filter:drop-shadow"))
precondition(html.contains("#youtubeCard #ytManage") && html.contains("#ytManage::after"))
js.evaluateScript(#"""
let renewalChecks=false
async function checkRenewal(){
 let calls=0
 twitchEnabled=twConnected=true;twBusy=twReconnect=twClientIssue=false;twTimer=null
 window.webkit.messageHandlers.twitch={postMessage:async m=>{
   calls++
   if(m.op==='poll')return {connected:true}
   if(calls===1)return {reconnect:true,clientIssue:true}
   return {name:'Test',streams:[]}
 }}
 await twitchAction('live')
 assert(!$('twReconnect').hidden&&$('twRefresh').hidden&&!$('twForm').hidden&&$('twStart').hidden)
 await twitchAction('live')
 assert(calls===1)
 await twitchAction('poll')
 assert(calls===3&&!twReconnect&&!twClientIssue&&$('twReconnect').hidden&&!$('twRefresh').hidden&&$('twForm').hidden)
 renewalChecks=true
}
checkRenewal().catch(e=>{renewalChecks=String(e)+' '+e.stack})
"""#)
guard js.evaluateScript("renewalChecks===true")!.toBool() else {print(js.evaluateScript("String(renewalChecks)")!.toString()!);exit(1)}
print("PASS logo contrast, shared YouTube settings styles, Twitch reconnect, paused retries and recovery")
js.evaluateScript(#"""
{
 const ids=['22','20','1','2','28','26','10','17','27','24','19','15']
 const names=['Blogs','Gaming','Film','Auto','Tech','H&S','Music','Sports','Docs','Entertainment','Travel','Pets']
 const fixture={id:'UC'+'q'.repeat(22),name:'Test Creator',videos:[]}
 for(const id of ids){
   fixture.videos.push(['older'+id,'Older',600,id,null,sec()-week+1],['new'+id,'New',600,id,null,sec()-5])
 }
 fixture.videos.push(['expired','Expired',600,'22',null,sec()-week],['future','Future',600,'22',null,sec()+50])
 const other={id:'UC'+'r'.repeat(22),name:'Other',videos:[fixture.videos[0]]}
 let prefs,loaded
 window.webkit.messageHandlers.lineup.postMessage=s=>{if(typeof s==='string'&&s.startsWith('prefs:'))prefs=JSON.parse(s.slice(6))}
 broadcasts=[];twitchRows=[];ipRows=[];connect=()=>{}
 window.fetch=null;window.webkit.messageHandlers.twitch=null
 const list=$('dialList')
 list.append=function(b){this.children.push(b)}
 list.replaceChildren=function(){this.children=[]}
 boot([fixture,other],{musicEnabled:false,twitchEnabled:false})
 assert(list.children.length===14&&dialOff.size===0&&$('dialTotal').textContent==='14 of 14')
 const positions=new Set()
 for(let i=0;i<ids.length;i++){
   const c=channels[i+3],n=i+5
   assert(c.name==='Dial '+names[i]&&Number(channelNumber(c,i+3))===n)
   assert(c.videos.map(v=>v[0]).join(',')==='new'+ids[i]+',older'+ids[i])
   assert(at(c,sec()).creator===fixture.name&&at(c,sec()).id==='new'+ids[i])
   const a=node();dialLogo(a,c);positions.add(a.style.backgroundImage||a.style.backgroundPosition)
   category=videoGenres[ids[i]]
   assert(listed(c)&&guideGenre(c)===category&&categoryCounts().has(category))
 }
 assert(positions.size===12)
 for(const mix of dialChannels.slice(-3)){
   category=allCategory;ready=true;player={loadVideoById:v=>loaded=v}
   assert(tuneNumber(String(mix.number)).includes(mix.name)&&channels[index]===mix&&lastChannel===mix.id)
   assert(loaded.videoId===mix.videos[0][0])
   boot([fixture,other],{musicEnabled:false,twitchEnabled:false},null,mix.id)
   assert(channels[index]===mix&&active)
 }
 category=allCategory;ready=true;player={loadVideoById:v=>loaded=v}
 assert(tuneNumber('05').includes('Dial Blogs')&&loaded.videoId==='new22'&&lastChannel==='dial-blogs')
 list.children[1].onclick()
 assert(channels[index].name==='Dial Blogs'&&active&&prefs.dialOff[0]==='dial-news')
 list.children[2].onclick()
 assert(!channels.includes(dialChannels[2])&&channels[numberIndex('5')].number===6&&!lastChannel)
 boot([fixture,other],prefs)
 assert(!channels.includes(newsChannel)&&!channels.includes(dialChannels[2])&&dialOff.size===2)
 for(const [i,c] of dialChannels.entries())if(!dialOff.has(c.id))list.children[i].onclick()
 assert(channels.length===3&&channelNumber(channels[1],1)==='100'&&$('dialTotal').textContent==='0 of 14')
 list.children[10].onclick()
 assert(channelNumber(channels[1],1)==='13'&&channelNumber(channels[2],2)==='100')
 ready=true;player={loadVideoById:v=>loaded=v}
 boot([fixture,other],prefs,null,'dial-docs')
 assert(channels[index].name==='Dial Docs'&&active&&loaded.videoId==='new27')
}
"""#)
print("PASS 12 themed mixes, logos, categories, 7-day cutoffs, channel 05, saved individual switches, stable numbering and Docs resume")
precondition(!html.contains("Open Settings to sync"))
js.evaluateScript(#"""
{
 const c=channels[index]
 assert(c.id==='dial-docs')
 const i=index
 const now=at(c,sec()),future=at(c,now.end)
 clock=now.start+32
 preview()
 setCinema(false)
 selectChannel(i)
 let loads=[]
 player.loadVideoById=v=>loads.push(v)
 player.getVideoData=()=>({video_id:shown.id})
 config.events.onReady()
 assert(!replay&&loads[0].videoId===now.id&&loads[0].startSeconds===32)
 videoRecord({id:future.id,snippet:{title:future.name,description:'Creator notes'}},600)
 selectChannel(i,future)
 assert($('showInfo').open&&$('infoText').textContent==='Creator notes'&&!cinema&&loads.length===1)
 padAction('back')
 assert(!$('showInfo').open&&numberBlocked()===false)
 selectChannel(i)
 assert(cinema&&loads.length===1)
 setCinema(false)
 $('restart').onclick()
 assert(replay&&loads.at(-1).videoId===now.id&&loads.at(-1).startSeconds===0)
 clock=now.end+32
 config.events.onStateChange({data:0})
 assert(!replay&&loads.at(-1).videoId===future.id&&loads.at(-1).startSeconds===32)
 let prefs
 window.webkit.messageHandlers.lineup.postMessage=s=>{if(typeof s==='string'&&s.startsWith('prefs:'))prefs=JSON.parse(s.slice(6))}
 assert(!$('hide').disabled)
 $('hide').onclick()
 assert(!channels.includes(c)&&prefs.dialOff.includes(c.id)&&!prefs.hidden.includes(c.id)&&lastChannel==='')
 assert($('dialTotal').textContent==='0 of 14'&&$('notice').textContent.includes('Settings → Dial Channels'))
 $('dialList').children[10].onclick()
 assert(channels.includes(c)&&!prefs.dialOff.includes(c.id)&&channelNumber(c,channels.indexOf(c))==='13')
 const regular=channels.findIndex(x=>x.name==='Test Creator')
 const next=at(channels[regular],at(channels[regular],sec()).start-1)
 selectChannel(regular,next)
 assert(replay&&shown.id===next.id)
}
"""#)
print("PASS Dial live-only selections, fullscreen, restart, return to schedule, shared hide switch, restoration and regular VOD")
js.evaluateScript(#"""
let popupChecks=false
async function checkPopups(){
 const previous=shown,selected=index
 const programme={name:'Future',id:'abcdefghijk',start:sec()+60,end:sec()+960}
 let finish,requests=0
 signed=true;quotaUntil=0
 window.webkit.messageHandlers.account={postMessage:m=>{
   assert(m.route==='videos'&&m.params.id===programme.id)
   requests++
   return new Promise(r=>finish=r)
 }}
 const pending=selectChannel(index,programme)
 assert($('showInfo').open&&numberBlocked()&&$('infoTitle').textContent==='Future')
 padAction('down');assert($('infoBody').scrollTop>0)
 padAction('back')
 const track={children:[],append(b){this.children.push(b)}}
 base=sec()-30
 const station={name:'Example TV',iptv:true,schedule:[[sec()+120,sec()+7320,'Evening show',['News'],'A & B <live>']]}
 ipTrack(track,station,index,sec())
 track.children[1].onclick()
 assert($('showInfo').open&&$('infoTitle').textContent==='Evening show'&&$('infoMeta').textContent.includes('News'))
 assert($('infoTime').textContent.includes('120 min'))
 finish(JSON.stringify({items:[{id:programme.id,snippet:{description:'From YouTube',channelTitle:'Creator'}}]}))
 await pending
 assert($('infoText').textContent==='A & B <live>'&&shown===previous&&index===selected)
 padAction('select')
 await selectChannel(index,programme)
 assert(requests===1&&$('infoText').textContent==='From YouTube'&&$('infoMeta').textContent.includes('Creator'))
 $('infoClose').onclick()
 signed=false
 await selectChannel(index,{...programme,id:'missing'})
 assert($('infoText').textContent.includes('No YouTube description')&&shown===previous&&index===selected)
 $('infoClose').onclick()
 popupChecks=true
}
checkPopups().catch(e=>{popupChecks=String(e)+' '+e.stack})
"""#)
guard js.evaluateScript("popupChecks===true")!.toBool() else {print(js.evaluateScript("String(popupChecks)")!.toString()!);exit(1)}
print("PASS future YouTube and IPTV popup, delayed response, cached description, full airtime, controller dismissal and uninterrupted playback")
js.evaluateScript(#"""
{
 const owner='UC'+'q'.repeat(22),creator={name:'Creator',id:owner,videos:[['video000001','One',600]]}
 const posts=[]
 window.webkit.messageHandlers.lineup.postMessage=m=>posts.push(m)
 window.webkit.messageHandlers.twitch=null;window.fetch=null
 boot([creator],{musicEnabled:false,twitchEnabled:false})
 assert(!adultEnabled&&adultRows.length===0&&!$('creator').hidden)
 assert(!creatorID(newsChannel)&&!creatorID(xboxChannel)&&creatorID({owner,stream:{}})===owner)
 ready=true;player={loadVideoById(){}}
 padAction('dialer')
 assert($('dialer').open&&numberBlocked())
 padAction('select');padAction('up');padAction('right')
 padAction('select');padAction('select')
 assert(dialInput==='100')
 padAction('right');padAction('select')
 assert(!$('dialer').open&&channels[index].id===owner&&active&&!cinema)
 setCinema(true);padAction('dialer');dialPress('3');padAction('live')
 assert($('dialer').open&&cinema)
 padAction('restart');assert(!dialInput)
 for(const key of '99')dialPress(key)
 padAction('live')
 assert(!$('dialer').open&&cinema&&channels[index].id===owner)
 setCinema(false)
 $('creator').onclick()
 assert(tvOpen&&posts.at(-1)==='creator:'+owner)
 tvReturned()
 assert(!adultSlug('https://example.com/channels/test')&&!adultSlug('../bad'))
 assert(adultSlug('https://www.pornhub.com/channels/test-name/')==='test-name')
 $('adultToggle').onclick()
 for(const name of ['Test Name','test-name','Another']){
   $('adultName').value=name;$('adultAdd').onclick()
 }
 assert(adultRows.length===2&&listed(adultRows[0])&&channels.filter(c=>c.adult).length===2)
 assert(!available(adultRows[0])&&liveRowCount()===0&&channelNumber(channels[index],index)==='100')
 const state=JSON.parse(posts.filter(m=>m.startsWith('prefs:')).at(-1).slice(6))
 boot([creator],state)
 assert(adultRows.length===2&&adultRows[0].number===9001&&adultRows[1].number===9002)
 assert(tuneNumber('9001')==='Listings unavailable'&&!tvOpen)
 openAdult(adultRows[0])
 assert(tvOpen&&posts.at(-1)==='adult:test-name')
 tvReturned()
 $('adultToggle').onclick()
 assert(!channels.some(c=>c.adult)&&!channels[numberIndex('9001')]?.adult)
 $('adultToggle').onclick()
 assert(channels.filter(c=>c.adult).length===2)
 padAction('dialer');padAction('back');assert(!$('dialer').open)
}
"""#)
print("PASS controller number pad, guide and fullscreen tuning, channel navigation, opt-in channel shortcuts, persistence and isolation")
js.evaluateScript(#"""
let adultChecks=false
async function testScheduledChannels(){
 const summary={getClientRects:()=>[{}],contains:item=>item===summary}
 const card={tagName:'DETAILS',open:false,querySelector:()=>summary}
 summary.parentElement=card
 const row={parentElement:{parentElement:card},getClientRects:()=>[{}]}
 assert(padItemVisible(summary)&&!padItemVisible(row))
 card.open=true;assert(padItemVisible(row))
 let posts=[]
 window.webkit.messageHandlers.lineup.postMessage=m=>posts.push(m)
 const many=Array.from({length:340},(_,i)=>({key:'item_'+i,title:'Show '+i,seconds:60+i}))
 const large=adultVideos(many)
 assert(large.length===300&&large[299][0]==='ph:item_299')
 const station={...adultRow('example',9001),videos:large,anchor:clock}
 let end=clock
 for(const video of large){
   assert(at(station,end).id===video[0])
   end+=video[2]
   assert(at(station,end-1).end===end)
 }
 assert(at(station,end).id===large[0][0]&&at(station,clock-1).id===large[299][0])
 const rows=[{key:'sampleA',title:'First',seconds:600,icon:'https://ei.phncdn.com/example.jpg'},{key:'sampleB',title:'Second',seconds:1200}]
 assert(adultVideos([...rows,rows[0],{key:'bad/url',title:'Bad',seconds:1},{key:'other',title:'Bad',seconds:-5}]).length===2)
 window.webkit.messageHandlers.adultListings={postMessage:async()=>rows}
 await refreshAdult()
 const c=adultRows[0]
 assert(available(c)&&listed(c)&&c.videos.length===2)
 assert(c.icon===rows[0].icon)
 const slot=at(c,sec())
 clock=slot.start+45
 assert(tuneNumber('9001').includes('Test Name')&&active&&shown.adult&&pageOpen&&!replay&&!tvOpen)
 let badge
 const cell={program:slot,title:'Example',firstElementChild:{prepend:b=>badge=b}}
 markRelease(cell,clock)
 assert(badge.textContent==='ADULT'&&badge.className==='adultBadge')
 reportPlayback('adult',true);assert($('playToggle').textContent==='Ⅱ Pause')
 reportPlayback('youtube',false);assert($('playToggle').textContent==='Ⅱ Pause')
 reportPlayback('adult',false);assert($('playToggle').textContent==='▶ Play')
 const requests=()=>posts.filter(x=>x.adultKey)
 assert(requests().at(-1).seconds===45&&requests().at(-1).adultKey===slot.id.slice(3))
 assert(!posts.some(m=>m.video)&&!lastChannel&&$('unsubscribe').hidden)
 assert($('hide').textContent==='Delete Channel'&&['cc','live','restart','playToggle'].every(id=>!$(id).hidden))
 pausePad()
 assert(posts.at(-1).toggleAdult&&pageOpen)
 selectChannel(index)
 assert(cinema&&requests().length===1)
 setCinema(false)
 const next=at(c,slot.end)
 await selectChannel(index,next)
 assert($('showInfo').open&&$('infoMeta').textContent.includes('18+')&&requests().length===1)
 $('infoClose').onclick()
 $('restart').onclick()
 assert(replay&&requests().at(-1).seconds===0)
 $('live').onclick()
 assert(!replay&&requests().at(-1).seconds===45)
 clock=slot.end;tick()
 assert(requests().at(-1).adultKey===next.id.slice(3)&&requests().at(-1).seconds===0)
 window.webkit.messageHandlers.adultListings.postMessage=async()=>[]
 await refreshAdult()
 assert(c.videos.length===2)
 let finish
 window.webkit.messageHandlers.adultListings.postMessage=s=>s==='cancel:'?Promise.resolve([]):new Promise(r=>finish=r)
 const loading=refreshAdult()
 $('adultToggle').onclick()
 finish([{key:'late1',title:'Stale',seconds:600}])
 await loading
 assert(!pageOpen&&!channels.includes(c)&&!adultEnabled&&!adultReading&&c.videos.length===2)
 assert(!posts.some(m=>typeof m==='string'&&m.startsWith('prefs:')&&m.includes('sampleA')))
 window.webkit.messageHandlers.adultListings.postMessage=async()=>rows
 $('adultToggle').onclick()
 await refreshAdult()
 tuneNumber('9001')
 $('hide').onclick()
 assert(!pageOpen&&!channels.includes(c)&&!adultRows.some(item=>item.id===c.id)&&!hiddenIds.has(c.id))
 assert(adultRows.length===1&&$('hide').textContent==='Hide channel'&&!$('playToggle').hidden)
 const savedTime=clock
 let fetched=0,cached=0
 window.webkit.messageHandlers.adultListings.postMessage=async name=>{
   if(name.startsWith('cached:')){cached++;return [{...many[0],updated:savedTime},...many.slice(1)]}
   fetched++;return rows
 }
 boot([],{adultEnabled:true,adultRows:[{slug:'cached-channel',number:9001}],twitchEnabled:false,musicEnabled:false},null,'','auto','',{},'1.0.17')
 await Promise.resolve()
 assert($('appVersion').textContent==='Version 1.0.17')
 assert(cached===1&&!fetched&&adultRows[0].videos.length===300)
 clock=savedTime+week-1
 await refreshAdult(false)
 assert(fetched===0)
 clock++
 await refreshAdult(false)
 assert(fetched===1&&adultRows[0].videos.length===2)
 await refreshAdult()
 assert(fetched===2)
 clock=savedTime
 adultChecks=true
}
testScheduledChannels().catch(e=>{adultChecks=String(e)+' '+e.stack})
"""#)
guard js.evaluateScript("adultChecks===true")!.toBool() else {print(js.evaluateScript("String(adultChecks)")!.toString()!);exit(1)}
print("PASS scheduled adult channel metadata, offset, preview, fullscreen, future info, restart, live, rollover, isolation, failure and cancellation")
js.evaluateScript(#"""
let partialGuidePass=false
async function checkPartialGuide(){
 connect=originalConnect
 resetLive();signed=true;active=false;armed=null;category=allCategory
 hiddenIds.clear();adultEnabled=false;musicEnabled=false;ipRows=[];twitchRows=[]
 restore([fixture('s22',['20'])])
 $('settings').showModal()
 const stored=[],reads=[]
 let limit=true
 window.webkit.messageHandlers.lineup.postMessage=s=>{if(typeof s==='string'&&s.startsWith('['))stored.push(JSON.parse(s))}
 window.webkit.messageHandlers.account.postMessage=async m=>{
   if(m.op==='status')return true
   const p=m.params
   if(m.route==='subscriptions')return JSON.stringify({items:Array.from({length:23},(_,i)=>({snippet:{title:'Creator',resourceId:{channelId:'s'+i}}}))})
   if(m.route==='channels')return JSON.stringify({items:p.id.split(',').map(id=>({id,snippet:{title:id},contentDetails:{relatedPlaylists:{uploads:id}}}))})
   if(m.route==='playlistItems'){
     reads.push(p.playlistId)
     if(limit&&p.playlistId==='s21')throw Error('YouTube 403 · quotaExceeded')
     return JSON.stringify({items:[{contentDetails:{videoId:'abcdefghijk'}}]})
   }
   if(m.route==='videos')return JSON.stringify({items:[{id:'abcdefghijk',snippet:{title:'show',liveBroadcastContent:'none'},status:{embeddable:true},contentDetails:{duration:'PT10M'}}]})
   throw Error('unexpected API')
 }
 await sync(false,true)
 assert(stored[0].filter(c=>!c.pendingGuide).length===20)
 const interrupted=stored[stored.length-1]
 assert(interrupted.length===23&&interrupted.filter(c=>c.pendingGuide).length===2)
 assert(interrupted[22].videos[0][1]==='regular video')
 assert(channels.some(c=>c.id==='s20'&&available(c))&&$('settings').open)
 assert(guideRetryAt>sec()&&!fullSyncAt&&$('status').textContent.includes('21 of 23'))
 restore(interrupted)
 limit=false;reads.length=0
 await retryGuide()
 assert(reads.length===0)
 clock=guideRetryAt+1
 await retryGuide()
 if(reads.join(',')!=='s21,s22'||fullSyncAt!==sec()||guideRetryAt)throw Error(JSON.stringify({reads,fullSyncAt,now:sec(),guideRetryAt,busy,signed,submitting,changingPermission,msg:$('status').textContent}))
 assert(saved.length===23&&saved.every(c=>!c.pendingGuide&&c.videos[0][1]==='show'))
 partialGuidePass=true
}
checkPartialGuide().catch(e=>partialGuidePass=String(e)+' '+e.stack)
"""#)
guard js.evaluateScript("partialGuidePass===true")!.toBool() else {print(js.evaluateScript("String(partialGuidePass)")!.toString()!);exit(1)}
print("PASS checkpoint after 20, quota interruption after 21, open guide, previous listings, restart and pending-only resume")
js.evaluateScript(#"""
let endedPass=false
async function testEnded(){
 resetLive();hiddenIds.clear();signed=true;active=false
 const creator=fixture('UCabcdefghijklmnopqrstuv',['20'])
 restore([creator])
 const archived='archive0001',pending='pending0001',fresh='newlive0001',unknown='unknown0001'
 let state,round=0,checked=[]
 window.webkit.messageHandlers.lineup.postMessage=s=>{
 if(typeof s==='string'&&s.startsWith('live:'))state=JSON.parse(s.slice(5))
 }
 window.webkit.messageHandlers.account.postMessage=async m=>{
 if(m.op!=='api')return false
 if(m.route==='playlistItems')return JSON.stringify({items:[archived,pending,unknown,...(round?[fresh]:[])].map(videoId=>({contentDetails:{videoId}}))})
 const ids=m.params.id.split(',')
 checked.push(...ids)
 return JSON.stringify({items:ids.filter(id=>id!==unknown).map(id=>({
 id,snippet:{title:id,channelId:creator.id,liveBroadcastContent:id===archived?'none':round?'live':'upcoming'},
 status:{embeddable:true},liveStreamingDetails:id===archived?{actualEndTime:new Date((clock-300)*1000).toISOString()}:round?{actualStartTime:new Date((clock-30)*1000).toISOString()}:{}
 }))})
 }
 await discoverLive([creator])
 assert(checked.includes(archived)&&liveWatch.has(pending)&&!broadcasts.length)
 resetLive();assert(!endedLive.size)
 liveCache=state;restoreLive();round++;checked=[]
 await discoverLive([creator])
 assert(!checked.includes(archived)&&[fresh,pending,unknown].every(id=>checked.includes(id)))
 assert(liveWatch.has(fresh)&&liveWatch.has(pending)&&broadcasts.length===1)
 clock+=7*86400;checked=[]
 await discoverLive([creator])
 assert(checked.includes(archived))
 endedPass=true
}
testEnded().catch(e=>endedPass=String(e)+' '+e.stack)
"""#)
guard js.evaluateScript("endedPass===true")!.toBool() else {print(js.evaluateScript("String(endedPass)")!.toString()!);exit(1)}
print("PASS ended broadcast cache, restart, account reset, expiry and rechecking upcoming, missing and new streams")
js.evaluateScript(#"""
let missingPlaylistPass=false
async function testMissingLive(){
 resetLive();hiddenIds.clear();signed=true;active=false
 const creator=fixture('UCabcdefghijklmnopqrstuv',['20'])
 restore([creator])
 let state,calls=0,reason='YouTube 404 · playlistNotFound'
 window.webkit.messageHandlers.lineup.postMessage=s=>{
 if(typeof s==='string'&&s.startsWith('live:'))state=JSON.parse(s.slice(5))
 }
 window.webkit.messageHandlers.account.postMessage=async m=>{
 if(m.op!=='api')return false
 if(m.route==='playlistItems'){
 calls++
 if(reason)throw Error(reason)
 return JSON.stringify({items:[{contentDetails:{videoId:'newlive0001'}}]})
 }
 return JSON.stringify({items:[{id:'newlive0001',snippet:{title:'Live',channelId:creator.id,liveBroadcastContent:'live'},status:{embeddable:true},liveStreamingDetails:{actualStartTime:new Date((clock-30)*1000).toISOString()}}]})
 }
 const scan=()=>discoverLive([creator])
 await scan();clock+=7200;await scan()
 assert(calls===2)
 resetLive();assert(!missingLive.size)
 liveCache=state;restoreLive()
 clock+=21599;await scan();assert(calls===2)
 clock++;await scan();assert(calls===3)
 await checkLive();assert(calls===4)
 reason='YouTube 403 · playlistItemsNotAccessible'
 await checkLive();await scan();await scan()
 assert(calls===7&&!missingLive.size)
 reason='YouTube 404 · playlistNotFound'
 await scan();await scan();await scan();assert(calls===9)
 reason='';await checkLive()
 assert(calls===10&&!missingLive.size&&broadcasts.length===1)
 reason='YouTube 404 · playlistNotFound'
 await scan();await scan();await scan()
 assert(calls===13&&broadcasts.length===1)
 missingPlaylistPass=true
}
testMissingLive().catch(e=>missingPlaylistPass=String(e)+' '+e.stack)
"""#)
guard js.evaluateScript("missingPlaylistPass===true")!.toBool() else {print(js.evaluateScript("String(missingPlaylistPass)")!.toString()!);exit(1)}
print("PASS missing live playlists, six-hour expiry, restart, reset, manual bypass, permission errors, recovery and active streams")

js.evaluateScript(#"""
{
 const list=[{id:'UCabcdefghijklmnopqrstuv',name:'Style test',videos:[['abcdefghijk','Programme',1800]]}]
 const prefs={musicEnabled:false,twitchEnabled:false}
 let savedStyle
 window.webkit.messageHandlers.lineup.postMessage=m=>{
   if(typeof m==='string'&&m.startsWith('prefs:'))savedStyle=JSON.parse(m.slice(6)).guideStyle
 }
 connect=()=>{}
 boot(list,prefs)
 assert(!directGuide&&guideWidth()===3600&&guideStep()===900)
 const previous=shown,selected=index
 $('styleDirect').onclick()
 assert(directGuide&&guideWidth()===5400&&guideStep()===1800&&savedStyle==='direct')
 assert(previous===shown&&selected===index)
 const cell=node()
 positionSlot(cell,base+2700,base+5400)
 assert(cell.style.left==='50%'&&cell.style.width==='calc(50% - 1px)')
 $('styleDial').onclick()
 assert(savedStyle==='dial'&&!directGuide&&previous===shown)
 boot(list,{...prefs,guideStyle:'direct'})
 assert(directGuide)
 boot(list,{...prefs,guideStyle:'unknown'})
 assert(!directGuide)
}
"""#)
print("PASS guide style default, switch without retuning, saved choice, 90-minute grid and fallback")

js.evaluateScript(#"""
for(const [width,height] of [[870,650],[1280,720],[1920,1080],[2048,1152],[3440,1440],[3840,2160]]){
 const [compact,auto,large,extra]=['compact','auto','large','extra'].map(choice=>directMetrics(width,height,choice))
 assert(compact.unit<auto.unit&&auto.unit<large.unit&&large.unit<extra.unit)
 assert(compact.rows===7&&auto.rows===6&&large.rows===6&&extra.rows===5)
 for(const choice of sizeChoices){
   const m=directMetrics(width,height,choice)
   for(const zoom of [1,1.5,2,3]){
     const scaled=directMetrics(width/zoom,height/zoom,choice)
     assert(Math.abs(m.unit-scaled.unit*zoom)<0.001)
   }
 }
}
"""#)
print("PASS Shaw Direct sizing across presets, TV and window dimensions, and WebKit zoom")

js.evaluateScript(#"""
{
 const source={id:'rb:/c/example',name:'Example',rumble:true,genre:rumbleGenre('News'),
 videos:[['rb:vabc','Daily news',1200,null,'rumble',sec()-7200],['rb:vxyz','The interview',1500,null,'rumble',sec()-3600]]}
 const before=rumbleRows
 rumbleRows=[source]
 channels=combineGuide(combineGuide(channels))
 const i=channels.indexOf(source)
 assert(i>=0&&channels.filter(c=>c.rumble).length===1)
 assert(categoryCounts().get('Rumble')===1&&!ytChoices.includes('Rumble'))
 category='Rumble';assert(listed(source))
 category='News';assert(listed(source))
 category='Sports';assert(!listed(source))
 category=allCategory
 const v=at(source,sec())
 assert(v.rumble&&v.page&&v.start<=sec()&&v.end>sec())
 assert(at(source,v.end).id!==v.id&&resumable(source))
 assert(rumbleGenre('Science & Technology')==='Technology')
 assert(rumbleGenre('Politics')==='Politics'&&categoryOrder.includes('Politics'))
 assert(rumbleGenre('')==='Other')
 source.path='/c/example'
 const now=sec(),record={path:source.path,key:'v1234',title:'On air',started:now-1800}
 rumbleLiveRows=rumbleBroadcasts([record],now)
 channels=combineGuide(combineGuide(channels))
 const live=channels.find(c=>c.id==='rb-live:v1234')
 assert(live&&available(live)&&!resumable(live)&&live.number>=firstLive&&live.number<=99)
 assert(at(live,now).live&&at(live,now).rumble&&categoryCounts().get('Rumble')===2)
 for(const label of ['Rumble',liveCategory,'News',allCategory]){
   category=label;assert(listed(live))
 }
 hiddenIds.add(source.id);assert(!listed(live));hiddenIds.delete(source.id)
 assert(rumbleBroadcasts([],now+120).length===1&&rumbleBroadcasts([],now+610).length===0)
 rumbleLiveRows=rumbleBroadcasts([{path:source.path,key:''}],now+121)
 channels=combineGuide(channels)
 assert(!channels.some(c=>c.id===live.id)&&channels.includes(source))
 rumbleRows=before
}
"""#)
print("PASS Rumble guide refresh, filters, programme boundaries, resume eligibility and categories")

js.evaluateScript(#"""
{
 const oldGuide=renderedGuide,oldIndex=index,oldRedraw=redrawAt
 let reads=0
 const cell=(start,end)=>({program:{start,end},classList:{toggle(k,v){this[k]=v}}})
 const row=(channel,end,position)=>{
   const slots=[cell(0,end),cell(end,end+60)]
   return {channel,position,track:{nextChange:end},slots,querySelectorAll(){reads++;return slots}}
 }
 const navigation=Array.from({length:750},(_,i)=>row(i+10,i===20?10:40,i))
 renderedGuide={navigation,rows:new Map(navigation.map(r=>[r.channel,r]))}
 index=30
 assert(padRows()===navigation&&padRows()[renderedGuide.rows.get(index).position].channel===index)
 advanceGuide(10)
 assert(reads===1&&redrawAt===40)
 const [expired,current]=navigation[20].slots
 assert(!expired.classList.chosen&&!expired.classList.current&&current.classList.chosen&&!current.classList.current)
 advanceGuide(39)
 assert(reads===1)
 advanceGuide(40)
 assert(reads===750&&redrawAt===70&&navigation[0].slots[1].classList.current)
 renderedGuide=oldGuide;index=oldIndex;redrawAt=oldRedraw
}
"""#)
print("PASS 750-row controller order, staggered programme transitions and selected highlight")

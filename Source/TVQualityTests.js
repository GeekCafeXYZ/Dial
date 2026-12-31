const assert=require('node:assert/strict')
const vm=require('node:vm')
const js=require('node:fs').readFileSync(process.argv[2]||__dirname+'/TVQuality.js','utf8')
function fixture(height,scale=1,hostname='www.youtube.com',pathname='/tv'){
 const events={},requests=[],timers=[]
 const player={
  getAvailableQualityLevels:()=>player.levels,
  setPlaybackQualityRange:(low,high)=>requests.push([low,high]),
  levels:['hd2160','hd1440','hd1080','hd720','auto']
 }
 const video={tagName:'VIDEO',parentElement:player,videoWidth:1280,videoHeight:720,isConnected:true}
 const document={addEventListener:(k,f)=>events[k]=f,querySelectorAll:()=>[video],querySelector:()=>video}
 const window={screen:Object.create({get width(){return 1280},get height(){return 720}})}
 vm.runInNewContext(js,{document,window,location:{hostname,pathname},innerHeight:height,innerWidth:height*16/9,devicePixelRatio:scale,setTimeout:f=>timers.push(f)})
 const fire=type=>events[type]({type,target:video})
 return {fire,player,events,video,requests,window,flush:()=>timers.splice(0).forEach(f=>f())}
}
for(const [height,scale,target] of [[720,1,'hd1080'],[1080,1,'hd1080'],[1440,1,'hd1440'],[1080,2,'hd2160']]){
 const f=fixture(height,scale)
 assert.equal(f.window.screen.height,height)
 assert.equal(f.window.screen.width,height*16/9)
 f.fire('playing');f.flush()
 assert.deepEqual(f.requests,[[target,target]])
 assert.match(f.window.dialTVResolution(),/^1280 × 720/)
 f.fire('playing');f.flush()
 assert.equal(f.requests.length,1)
}
const f=fixture(1080)
f.player.levels=['hd720','auto']
f.fire('playing');f.flush()
assert.equal(f.requests.length,0)
assert.match(f.window.dialTVResolution(),/No 1080p/)
f.fire('loadstart');f.fire('playing')
f.player.levels=['hd1080','hd720']
f.flush()
assert.equal(f.requests.length,1)
f.video.videoHeight=1080;f.video.videoWidth=1920
assert.match(f.window.dialTVResolution(),/^1920 × 1080/)
f.fire('loadstart');f.fire('playing');f.flush()
assert.equal(f.requests.length,1)
for(const [host,path] of [['accounts.google.com','/tv'],['www.youtube.com','/watch']])
 assert.deepEqual(fixture(720,1,host,path).events,{})
console.log('PASS YouTube TV resolution selection, 720p-only fallback, reported dimensions, manual changes and origin restrictions')

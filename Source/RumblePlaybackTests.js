const assert=require('node:assert/strict'),vm=require('node:vm')
const html=require('node:fs').readFileSync(process.argv[2]||__dirname+'/guide.html','utf8')
const code=html.slice(html.indexOf('async function playRumble()'),html.indexOf('function playMusic()'))
const url='https://rumble.com/hls-vod/sample_1-2/playlist.m3u8'
function fixture(replay=false,source=url){
 const ui={screen:{replaceChildren(){}},notice:{},cc:{},playToggle:{}}
 const video={paused:true,currentTime:0,load(){},pause(){this.paused=true},
    play(){this.paused=false;this.onplaying();return Promise.resolve()}}
 const c={generation:0,ready:false,player:null,musicPlayer:null,replay,index:2,shown:{id:'rb:v123',start:50,len:400,rumbleURL:source},
   closePage(){},openPage(){c.fallback=true;c.musicPlayer=null},tune(i){c.tuned=i},
   $:i=>ui[i],el:()=>video,sec:()=>120,setTimeout:fn=>fn,clearTimeout(){},
   window:{webkit:{messageHandlers:{rumble:{postMessage:async key=>{assert.equal(key,'stream:v123');return url}}}}}}
 vm.runInNewContext(code,c)
 return {c,video,ui}
}
async function run(){
 for(const replay of [true,false]){
   const {c,video,ui}=fixture(replay)
   await c.playRumble()
   assert.equal(video.src,url)
   video.onloadedmetadata()
   assert.equal(video.currentTime,replay?0:70)
   assert(!video.paused&&ui.playToggle.textContent.includes('Pause'))
   video.toggleRumble();assert(video.paused)
   video.toggleRumble();assert(!video.paused)
   if(replay){video.onended();assert.equal(c.tuned,2)}
   else{video.onerror();assert(c.fallback)}
 }
 const live=fixture(false,'https://rumble.com/live-hls-dvr/sample_1-2/playlist.m3u8')
 live.c.shown.live=true
 await live.c.playRumble()
 live.video.onloadedmetadata()
 assert.equal(live.video.currentTime,0)
 assert(!live.video.paused)
 const missing=fixture(false,null)
 missing.c.shown.live=true
 await missing.c.playRumble()
 assert(missing.c.fallback&&!missing.video.src)
 const cached=fixture(false,null)
 await cached.c.playRumble()
 assert.equal(cached.video.src,url)
 const switched=fixture(false,null)
 const pending=switched.c.playRumble()
 switched.c.generation++
 await pending
 assert(!switched.video.src&&!switched.c.fallback)
 const invalid=fixture(false,'https://example.com/playlist.m3u8')
 await invalid.c.playRumble()
 assert(invalid.c.fallback&&!invalid.video.src)
 console.log('PASS Rumble simulated media start, scheduled offset, restart, pause, resume, channel change and fallback')
}
run().catch(error=>{console.error(error);process.exitCode=1})

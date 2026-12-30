const assert=require('node:assert/strict')
const fs=require('node:fs')
const vm=require('node:vm')
const source=fs.readFileSync(__dirname+'/main.swift','utf8')
const raw=source.split('private func observePlayback')[1].split('"""')[1]
function fixture(twitch,origin){
  const code=raw.replace(/\\\(twitch \? "([^"]+)" : "([^"]+)"\)/g,(_,a,b)=>twitch?a:b)
  const events={},messages=[]
  const window={webkit:{messageHandlers:{mediaState:{postMessage:value=>messages.push(value)}}}}
  const video={tagName:'VIDEO',paused:true,muted:true,volume:0.35,readyState:1}
  const document={querySelector:()=>video,addEventListener:(name,fn)=>events[name]=fn}
  vm.runInNewContext(code,{window,top:twitch?{}:window,location:{origin},document})
  return {events,video,document,messages}
}
const {events,video,document,messages}=fixture(true,'https://player.twitch.tv')
assert.equal(video.volume,1)
assert.equal(video.muted,false)
Object.assign(video,{volume:.4,muted:true,readyState:4,paused:false})
events.playing({target:video})
assert.equal(video.volume,1)
assert.equal(video.muted,false)
assert.equal(messages.at(-1),true)
video.volume=.2
video.muted=true
events.playing({target:video})
assert.equal(video.volume,.2)
assert.equal(video.muted,true)
const replacement={...video}
document.querySelector=()=>replacement
events.playing({target:replacement})
assert.equal(replacement.volume,1)
assert.equal(replacement.muted,false)
for(const other of [fixture(false,'https://www.youtube.com'),fixture(true,'https://example.org')]){
  assert.equal(other.video.volume,.35)
  assert.equal(other.video.muted,true)
}
console.log('PASS Twitch feed volume, manual changes, replacement player and other sources')

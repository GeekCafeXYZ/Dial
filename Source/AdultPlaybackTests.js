const assert = require('node:assert/strict')
const vm = require('node:vm')
const fs = require('node:fs')
const source = fs.readFileSync(__dirname + '/AdultPlayback.js','utf8')
const host = fs.readFileSync(__dirname + '/main.swift','utf8')
assert.match(host,/adultPlayer \? \.page : \.defaultClient/)
assert.match(host,/embed\/".*autoplay=1/)

function fixture(pathname='/embed/test') {
  const events = {}
  const state = {time:0,video:null,window:{}}
  const context = {
    location:{pathname},window:state.window,performance:{now:()=>state.time},
    setInterval(fn){state.tick=()=>{state.time+=500;fn()}},
    document:{
      createElement(){return {}},
      head:{appendChild(style){state.css=style.textContent}},
      addEventListener(name,fn){events[name]=fn},
      querySelector(selector){assert.match(selector,/^#player /);return state.video}
    }
  }
  vm.runInNewContext(source+'(45,600)',context)
  state.events=events
  return state
}
async function test(){
  assert.equal(fixture('/verify').css,undefined)
  const f=fixture()
  for(const name of ['mgp_controls','mgp_topBar','mgp_play','mgp_qualitiesMenu'])
    assert.ok(f.css.includes('.'+name))
  f.tick()
  let calls=0
  const video={controls:true,paused:true,readyState:0,currentTime:0,duration:NaN}
  let isolated=false
  const root={toggleAttribute(name,value){assert.equal(name,'data-dial-feature');isolated=value},
    removeAttribute(){isolated=false}}
  video.closest=()=>root
  f.video=video
  f.window.MGP={players:{player:{
    play(){
      calls++
      if(calls===1)return Promise.reject(Error('initializing'))
      video.currentSrc='blob:test'
      video.paused=false
    },
    pause(){video.paused=true}
  }}}
  f.tick()
  assert.equal(calls,1)
  assert.equal(video.controls,false)
  for(let i=0;i<5;i++)f.tick()
  assert.equal(calls,2)
  video.readyState=3
  video.duration=30
  f.events.playing()
  assert.equal(video.currentTime,0)
  assert.equal(isolated,false)
  video.duration=600
  f.events.durationchange()
  assert.equal(video.currentTime,45)
  video.currentTime=55
  f.tick()
  assert.equal(video.currentTime,55)
  await f.window.dialTogglePlayback()
  for(let i=0;i<300;i++)f.tick()
  f.events.pause()
  assert.equal(isolated,true)
  assert.equal(video.paused,true)
  await f.window.dialTogglePlayback()
  assert.equal(video.paused,false)
  assert.equal(calls,3)
  for(let i=0;i<260;i++){video.currentTime+=0.5;f.tick()}
  assert.equal(calls,3)
  video.paused=true
  for(let i=0;i<6;i++)f.tick()
  assert.equal(calls,4)
  assert.equal(video.paused,false)
  assert.equal(video.currentTime,185)
  for(let i=0;i<20;i++)f.tick()
  assert.equal(calls,5)
  video.ended=true
  video.paused=true
  for(let i=0;i<160;i++)f.tick()
  assert.equal(calls,5)
  f.events.error({target:video})
  assert.equal(isolated,false)
  const native=fixture()
  native.video={paused:true,src:'blob:test',play(){this.paused=false}}
  native.tick()
  assert.equal(native.video.paused,false)
  console.log('PASS provider startup without a source, retry, controls, offset, manual pause, late pause, stall recovery, ended video, native fallback and verification isolation')
}
test().catch(e=>{console.error(e);process.exitCode=1})

const assert = require('node:assert/strict')
const vm = require('node:vm')
const source = require('node:fs').readFileSync(__dirname + '/AdultPlayback.js','utf8')
let tick, metadata, calls = 0, styled = false
const video = {controls:true, paused:true, querySelector:()=>null,
  setAttribute(){styled=true},readyState:0,duration:NaN,currentTime:0,
  play() { return ++calls === 1 ? Promise.reject(Error('loading')) : Promise.resolve() }}
const context = {
  location:{pathname:'/embed/test'},
  setInterval(fn){tick=fn},
  MutationObserver:class {observe(){}},
  document:{
    documentElement:{setAttribute(){}},
    createElement(){return {}},
    head:{appendChild(){}},
    addEventListener(name,fn){if(name==='loadedmetadata')metadata=fn},
    querySelector(){return video}
  }
}
async function test(){
  vm.runInNewContext(source+'(45,600)',context)
  tick()
  assert.equal(calls,0)
  assert.equal(styled,false)
  video.src='blob:test'
  tick()
  assert.equal(calls,1)
  await new Promise(resolve=>setImmediate(resolve))
  tick()
  assert.equal(calls,2)
  video.readyState=2
  video.paused=false
  video.duration=30
  metadata()
  assert.equal(video.currentTime,0)
  video.duration=600
  metadata()
  assert.equal(video.currentTime,45)
  video.currentTime=55
  tick()
  assert.equal(video.currentTime,55)
  assert.equal(calls,2)
  assert.equal(styled,true)
  video.paused=true
  await new Promise(resolve=>setImmediate(resolve))
  tick()
  assert.equal(calls,2)
  console.log('PASS delayed source, autoplay retry, provider styling after start, scheduled seek and manual pause')
}
test().catch(e=>{console.error(e);process.exitCode=1})

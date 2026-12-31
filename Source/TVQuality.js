// Only the living-room player. Do not touch Google sign-in or guide embeds.
(()=>{
 if(location.hostname!=='www.youtube.com'||!/^\/tv(?:\/|$)/.test(location.pathname))return
 // WebKit can leave screen dimensions in Mac points after pageZoom expands
 // the TV viewport. Never report a screen smaller than that viewport.
 const screen=window.screen
 if(screen){
   for(const key of ['width','height']){
     const original=Object.getOwnPropertyDescriptor(Object.getPrototypeOf(screen),key)?.get
     if(!original)continue
     try{
       Object.defineProperty(screen,key,{configurable:true,get(){
         return Math.max(original.call(screen),key==='width'?innerWidth:innerHeight)
       }})
     }catch{}
   }
 }
 const levels={hd1080:1080,hd1440:1440,hd2160:2160}
 const sessions=new WeakMap()
 function playerFor(video){
   for(let node=video;node;node=node.parentElement){
     if(typeof node.getAvailableQualityLevels==='function')return node
   }
   return document.querySelector('#movie_player, .html5-video-player')
 }
 function inspect(video){
   const player=playerFor(video)
   let available=[],id=''
   try{
     available=player?.getAvailableQualityLevels?.()||[]
     id=player?.getVideoData?.()?.video_id||''
   }catch{}
   const choices=Object.keys(levels).filter(key=>available.includes(key))
   // Prefer the display's resolution, with Full HD as the starting target.
   const pixels=Math.max(1080,Math.round(Math.min(innerHeight,innerWidth*9/16)*devicePixelRatio))
   const target=choices.filter(key=>levels[key]<=pixels).pop()||choices[0]
   return {player,target,id,choices}
 }
 function consider(video,state){
   if(sessions.get(video)!==state||!video.isConnected||video.paused||video.ended)return
   const {player,target,id}=inspect(video)
   if(!target||!player?.setPlaybackQualityRange||player.classList?.contains('ad-showing'))return
   if(state.requested&&state.id===id)return
   if(Math.min(video.videoHeight,video.videoWidth)>=levels[target])return
   try{
     player.setPlaybackQualityRange(target,target)
     state.requested=true
     state.id=id
   }catch{}
 }
 function start(event){
   const video=event.target
   if(video.tagName!=='VIDEO')return
   const previous=sessions.get(video)
   if(previous&&event.type==='playing'&&previous.started)return
   const state={started:event.type==='playing'}
   sessions.set(video,state)
   if(!state.started)return
   // The quality list is sometimes populated after playback starts.
   for(const delay of [500,2200,6000])setTimeout(()=>consider(video,state),delay)
 }
 document.addEventListener('loadstart',start,true)
 document.addEventListener('playing',start,true)
 window.dialTVResolution=()=>{
   const video=Array.from(document.querySelectorAll('video')).find(v=>v.videoWidth&&!v.paused)
      ||document.querySelector('video')
   const {choices,player}=inspect(video)
   const size=video?.videoWidth?video.videoWidth+' × '+video.videoHeight:'No video playing'
   let label=''
   try{
     if(player?.getAvailableQualityLevels?.()?.length)
       label=choices.length?' · Available: '+choices.map(k=>levels[k]+'p').join(', '):' · No 1080p or 4K option reported'
   }catch{}
   return size+label
 }
})()

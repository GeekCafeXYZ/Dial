const {contextBridge,ipcRenderer}=require('electron')
if(process.isMainFrame){
 const handlers={}
 for(const name of ['lineup','account','rumble','twitch','adultListings','iptv']){
   handlers[name]={postMessage:async payload=>{
     const result=await ipcRenderer.invoke('dial',name,payload)
     if(result?.error)throw Error(result.error)
     return result?.value
   }}
 }
 contextBridge.exposeInMainWorld('webkit',{messageHandlers:handlers})
 contextBridge.exposeInMainWorld('dialEvents',callback=>{
   ipcRenderer.on('dial-event',(_,name,value)=>callback(name,value))
 })
}

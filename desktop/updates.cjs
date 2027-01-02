'use strict'
const {app,dialog,shell}=require('electron')
const fs=require('node:fs'),path=require('node:path')
const releases='https://github.com/GeekCafeXYZ/Dial/releases'
function updates(win){
 // Only installer builds with a configured update feed can self-update.
 if(!app.isPackaged||!fs.existsSync(path.join(process.resourcesPath,'app-update.yml')))return ()=>shell.openExternal(releases)
 const {autoUpdater:u}=require('electron-updater')
 u.autoDownload=false
 u.autoInstallOnAppQuit=false
 u.allowDowngrade=false
 u.on('error',()=>{}) // The operations below report the rejected promise once.
 let checking=false,remindAfter=0
 async function check(manual=true){
   if(checking||win.isDestroyed()||(!manual&&Date.now()<remindAfter))return
   let installing=false
   checking=true
   try{
     const result=await u.checkForUpdates()
     if(!result?.isUpdateAvailable){
       if(manual)await dialog.showMessageBox(win,{message:'Dial is up to date.'})
       return
     }
     const answer=await dialog.showMessageBox(win,{message:'Dial '+result.updateInfo.version+' is available',detail:'Dial will restart after downloading the update.',buttons:['Update and restart','Remind me later'],defaultId:1,cancelId:1})
     if(answer.response!==0){remindAfter=Date.now()+86400000;return}
     installing=true
     win.setProgressBar(2)
     await u.downloadUpdate()
     u.quitAndInstall(false,true)
   }catch{
     if(!win.isDestroyed()&&(manual||installing))await dialog.showMessageBox(win,{message:'Could not update Dial. Try again later.'})
   }finally{
     if(!win.isDestroyed())win.setProgressBar(-1)
     checking=false
   }
 }
 setTimeout(()=>check(false),30000).unref()
 setInterval(()=>check(false),6*3600000).unref()
 return check
}
module.exports={updates}

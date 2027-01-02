'use strict'
const http=require('node:http')
const {randomBytes,createHash}=require('node:crypto')
const {readFile}=require('node:fs/promises')
const google='https://oauth2.googleapis.com/token'
const api='https://youtube.googleapis.com/youtube/v3/'
const allowed=new Set(['subscriptions','channels','playlistItems','videos','search'])
const nonce=()=>randomBytes(32).toString('base64url')
function authorization(client,scope,open){
 const state=nonce(),verifier=nonce()
 let rejectFlow,redirect,timer,settled=false
 const server=http.createServer()
 function finish(fn,value){
   if(settled)return
   settled=true
   clearTimeout(timer)
   server.close()
   fn(value)
 }
 const promise=new Promise((resolve,reject)=>{
   rejectFlow=reject
   timer=setTimeout(()=>finish(reject,Error('Sign-in timed out.')),300000)
   server.on('error',err=>finish(reject,err))
   server.on('request',(req,res)=>{
     let url
     try{url=new URL(req.url,redirect)}catch{res.writeHead(400);res.end();return}
     if(req.method!=='GET'||req.headers.host!==new URL(redirect).host||url.pathname!=='/'||url.searchParams.get('state')!==state){
       res.writeHead(400);res.end();return
     }
     const code=url.searchParams.get('code')
     res.writeHead(200,{'Content-Type':'text/plain','Cache-Control':'no-store'})
     res.end('Return to Dial to continue.')
     if(!code)return finish(reject,Error('Sign-in cancelled.'))
     finish(resolve,{code,code_verifier:verifier,redirect_uri:redirect,grant_type:'authorization_code'})
   })
   server.listen(0,'127.0.0.1',()=>{
     if(settled)return
     redirect='http://127.0.0.1:'+server.address().port+'/'
     const params=new URLSearchParams({client_id:client.client_id,scope,redirect_uri:redirect,state,
       response_type:'code',access_type:'offline',prompt:'consent',code_challenge_method:'S256',
       code_challenge:createHash('sha256').update(verifier).digest('base64url')})
     Promise.resolve().then(()=>open('https://accounts.google.com/o/oauth2/v2/auth?'+params)).catch(()=>finish(reject,Error('Could not open Google. Check your default browser and try again.')))
   })
 })
 return {promise,cancel:()=>finish(rejectFlow,Error('Sign-in cancelled.'))}
}
async function form(url,fields){
 const response=await fetch(url,{method:'POST',body:new URLSearchParams(fields),redirect:'error',signal:AbortSignal.timeout(30000)})
 const data=await response.json()
 if(!response.ok){
   const error=Error(data.error_description||data.message||data.error||'Sign-in failed')
   error.code=data.error||data.message
   error.status=response.status
   throw error
 }
 return data
}
function createAccount({read,save,open,dialog,win,clear}){
 let flow
 const refresh=new Map(),tokens={}
 async function exchange(key,args){
   const client=read('client')
   if(!client)throw Error('Select your Google Desktop client JSON in Google setup on this computer.')
   let result
   try{result=await form(google,{...client,...args})}
   catch(e){
     if(e.code==='invalid_grant'&&args.refresh_token&&read(key)===args.refresh_token){
       save(key,null);delete tokens[key]
       throw Error('Google access expired. Sign in again to reconnect.')
     }
     if(e.code==='invalid_client')throw Error('Google rejected this client. Choose a new Desktop app JSON in developer setup.')
     throw e
   }
   if(!result.access_token)throw Error('Google did not provide access.')
   return {access:result.access_token,expires:Date.now()+result.expires_in*1000,refresh:result.refresh_token||args.refresh_token}
 }
 async function token(key){
   if(tokens[key]?.expires>Date.now()+60000)return tokens[key].access
   const refresh_token=read(key)
   if(!refresh_token)throw Error('Sign in with Google first.')
   if(!refresh.has(key))refresh.set(key,exchange(key,{grant_type:'refresh_token',refresh_token}).finally(()=>refresh.delete(key)))
   const fresh=await refresh.get(key)
   if(read(key)!==refresh_token)throw Error('Account changed.')
   tokens[key]=fresh
   return fresh.access
 }
 async function request(route,params,key='google',method='GET'){
   if(!allowed.has(route))throw Error('Unsupported YouTube request.')
   const query=new URLSearchParams(Object.entries(params).filter(([,v])=>v!=null&&v!==''))
   const response=await fetch(api+route+'?'+query,{method,headers:{Authorization:'Bearer '+await token(key)},redirect:'error',signal:AbortSignal.timeout(30000)})
   if(!response.ok){
     if(response.status===401)delete tokens[key]
     const body=await response.json().catch(()=>({}))
     throw Error('YouTube '+response.status+' · '+(body.error?.errors?.[0]?.reason||response.statusText))
   }
   return response.text()
 }
 function reset(){
   for(const key of ['google','manage']){delete tokens[key];save(key,null)}
   clear()
 }
 async function configure(){
   const choice=await dialog.showOpenDialog(win,{title:'Select Google Desktop OAuth client',filters:[{name:'Google Client',extensions:['json']}],properties:['openFile']})
   if(choice.canceled)throw Error('Setup cancelled.')
   let config
   try{config=JSON.parse((await readFile(choice.filePaths[0],'utf8')).replace(/^\uFEFF/,''))}
   catch{throw Error('Cannot read this file. Select the original Desktop app JSON from Google Cloud.')}
   const {client_id,client_secret}=config?.installed||{}
   if(!/^[\w-]+\.apps\.googleusercontent\.com$/.test(client_id)||typeof client_secret!=='string'||!client_secret)throw Error('Choose a Google Desktop application JSON file.')
   save('client',{client_id,client_secret})
 }
 return async function account({op,route,params,channel}){
   if(op==='cancel'){flow?.cancel();return}
   if(op==='configured')return !!read('client')
   if(op==='status')return !!read('google')
   if(op==='managementStatus')return !!read('manage')
   if(op==='api')return request(route,params)
   if(flow)throw Error('Sign-in in progress.')
   if(op==='logout'){reset();return}
   if(op==='configure')return configure()
   if(op==='disableManagement'){delete tokens.manage;save('manage',null);return}
   if(op==='login'||op==='enableManagement'){
     if(!read('client'))throw Error('Complete Google setup first. Choose the Desktop app JSON from Google Cloud.')
     const write=op==='enableManagement',key=write?'manage':'google'
     const scope='https://www.googleapis.com/auth/youtube.'+(write?'force-ssl':'readonly')
     flow=authorization(read('client'),scope,open)
     try{
       const result=await exchange(key,await flow.promise)
       if(!result.refresh)throw Error('Offline access was not granted.')
       save(key,result.refresh)
       tokens[key]=result
       if(!write){delete tokens.manage;save('manage',null);clear()}
       if(win.isMinimized?.())win.restore()
       win.show?.();win.focus()
       return true
     }finally{flow=null}
   }
   if(op==='unsubscribe'&&/^UC[\w-]{22}$/.test(channel)){
     const lookup=async key=>JSON.parse(await request('subscriptions',{part:'snippet',mine:true,forChannelId:channel},key)).items?.[0]
     const a=await lookup('google'),b=await lookup('manage')
     if(!a?.id||a.id!==b?.id||a.snippet.resourceId.channelId!==channel)throw Error('Select the same YouTube account for both permissions.')
     const answer=await dialog.showMessageBox(win,{message:'Unsubscribe from '+a.snippet.title+' on YouTube?',buttons:['Cancel','Unsubscribe'],cancelId:0,defaultId:0})
     if(answer.response!==1)return false
     await request('subscriptions',{id:a.id},'manage','DELETE')
     return true
   }
   throw Error('Unsupported account operation.')
 }
}
module.exports={authorization,form,createAccount}

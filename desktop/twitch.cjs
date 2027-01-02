'use strict'
const {form}=require('./account.cjs')
const auth='https://id.twitch.tv/oauth2/',scopes='user:read:follows user:read:subscriptions'
function twitchClient({get,put,read,save}){
 let pending,renewal,validation,valid,unsaved
 function remember(login){
   // Twitch rotates single-use credentials. Keep the replacement for a retry
   // if the OS key store is briefly unavailable while the machine wakes.
   unsaved=login
   save('twitch',login)
   unsaved=null
 }
 async function validate(login,force=false){
   if(!force&&valid?.access===login.access&&valid.until>Date.now())return valid
   if(validation?.access===login.access)return validation.promise
   const task={access:login.access}
   task.promise=(async()=>{
     const res=await fetch(auth+'validate',{headers:{Authorization:'OAuth '+login.access},redirect:'error',signal:AbortSignal.timeout(18000)})
     if(res.status===401)return null
     if(!res.ok)throw Error('Twitch session check failed. Dial will retry automatically.')
     const data=await res.json()
     if(!data.client_id||!Array.isArray(data.scopes))throw Error('Incomplete Twitch session check. Retrying automatically.')
     const seconds=Number(data.expires_in)
     const until=Date.now()+1000*Math.min(3480,seconds>0?seconds:60)
     valid={access:login.access,until,client:data.client_id,scopes:data.scopes}
     return valid
   })().finally(()=>{if(validation===task)validation=null})
   validation=task
   return task.promise
 }
 function store(client,data){
   const login={client,access:data.access_token,refresh:data.refresh_token,expires:Date.now()+1000*data.expires_in}
   if(!login.access)throw Error('Twitch sign-in failed.')
   remember(login)
   valid=null
   return login
 }
 return async ({op,client,paid,extra})=>{
   if(op==='disconnect'){pending=valid=unsaved=null;save('twitch',null);put('filters',null);return}
   if(unsaved)remember(unsaved)
   let login=read('twitch')
   if(op==='status')return {connected:!!login,client:login?.client||'',paid:false,extra:'',...get('filters',{})}
   if(op==='cancel'){pending=null;return}
   if(op==='start'){
     pending=null
     if(typeof client!=='string'||!/^[a-zA-Z0-9]{10,64}$/.test(client))throw Error('Enter your public Twitch Client ID.')
     const res=await form(auth+'device',{client_id:client,scopes})
     if(!res.device_code||!res.user_code||!(res.expires_in>0))throw Error('Twitch did not return an activation code. Try again.')
     pending={until:Date.now()+1000*res.expires_in,fields:{client_id:client,device_code:res.device_code,scopes,grant_type:'urn:ietf:params:oauth:grant-type:device_code'}}
     return {code:res.user_code,interval:Math.max(5,Number(res.interval)||5)}
   }
   if(op==='poll'){
     const attempt=pending
     if(!attempt||Date.now()>=attempt.until){pending=null;throw Error('Twitch code expired. Connect again for a new code.')}
     let result
     try{result=await form(auth+'token',attempt.fields)}
     catch(e){
       if(pending!==attempt)throw Error('Twitch sign-in cancelled.')
       const reason=String(e.code||e.message).toLowerCase()
       if(reason==='authorization_pending'||reason==='slow_down')return {slow:reason==='slow_down'}
       if(e.status>=500||e.status===429||e.name==='TimeoutError'||e instanceof TypeError)return {slow:true,retrying:true}
       pending=null
       if(/invalid device code|expired_token|expired device code/.test(reason))throw Error('Twitch code expired. Connect again for a new code.')
       if(/access_denied|authorization_declined/.test(reason))throw Error('Twitch approval declined. Connect again to retry.')
       throw e
     }
     if(pending!==attempt)throw Error('Twitch sign-in cancelled.')
     pending=null
     store(attempt.fields.client_id,result)
     return {connected:true}
   }
   if(op!=='live'||!login)throw Error('Connect Twitch first.')
   async function refresh(){
     const current=read('twitch')
     if(!current||current.client!==login.client)throw Error('Twitch account changed.')
     if(current.access!==login.access){login=current;return}
     if(!current.refresh)throw Error('Invalid refresh token')
     if(!renewal){
       renewal=(async()=>{
         const data=await form(auth+'token',{grant_type:'refresh_token',client_id:current.client,refresh_token:current.refresh})
         const saved=read('twitch')
         if(saved?.access!==current.access||saved.refresh!==current.refresh)throw Error('Twitch account changed.')
         return store(current.client,{...data,refresh_token:data.refresh_token||current.refresh})
       })().finally(()=>{renewal=null})
     }
     login=await renewal
   }
   async function ensureSession(force=false){
     let info=await validate(login,force)
     if(!info){
       await refresh()
       info=await validate(login)
       if(!info)throw Error('Twitch has not accepted the renewed session yet. Retrying automatically.')
     }
     if(info.client!==login.client)throw Error('Invalid client')
     if(!info.scopes.includes('user:read:follows'))throw Error('Missing follows permission')
     if(paid&&!info.scopes.includes('user:read:subscriptions'))throw Error('Missing paid permission')
   }
   async function call(route,params=[],retry=true){
     const res=await fetch('https://api.twitch.tv/helix/'+route+'?'+new URLSearchParams(params),{
       headers:{'Client-Id':login.client,Authorization:'Bearer '+login.access},signal:AbortSignal.timeout(18000)})
     if(res.status===401&&retry){
       // A Helix endpoint may reject a request even if the session is valid.
       await ensureSession(true)
       return call(route,params,false)
     }
     if(res.status===401)throw Error('Twitch rejected this request. Your sign-in was kept. Retrying automatically.')
     if(res.status===404&&route==='subscriptions/user')return {data:[]}
     if(!res.ok)throw Error('Twitch HTTP '+res.status)
     return res.json()
   }
   try{
     await ensureSession()
     const user=(await call('users')).data[0],rows=new Map()
     let after
     do{
       const page=await call('streams/followed',{user_id:user.id,first:100,...(after?{after}:{})})
       for(const s of page.data){
         if(paid&&!(await call('subscriptions/user',{user_id:user.id,broadcaster_id:s.user_id})).data.length)continue
         rows.set(s.user_id,s)
       }
       after=page.pagination?.cursor
     }while(after&&rows.size<100)
     const names=String(extra||'').split(/[,\s]+/).filter(n=>/^\w{1,25}$/.test(n)).slice(0,100)
     if(names.length)for(const s of (await call('streams',names.map(n=>['user_login',n]))).data)rows.set(s.user_id,s)
     const ids=[...rows.keys()].slice(0,100)
     const icons=new Map(ids.length?(await call('users',ids.map(id=>['id',id]))).data.map(u=>[u.id,u.profile_image_url]):[])
     put('filters',{extra,paid})
     return {name:user.display_name,streams:ids.map(id=>{
       const s=rows.get(id)
       return {id:s.id,name:s.user_name,login:s.user_login,title:s.title,started:s.started_at,game:s.game_name,icon:icons.get(id)}
     })}
   }catch(e){
     if(e.message==='Missing paid permission')return {reconnect:true,permission:true}
     if(/invalid refresh token|invalid_grant|missing follows permission/i.test(e.message+' '+(e.code||'')))return {reconnect:true}
     if(/invalid client|client secret|invalid_client/i.test(e.message))return {reconnect:true,clientIssue:true}
     throw e
   }
 }
}
module.exports={twitchClient}

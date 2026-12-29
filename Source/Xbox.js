// Runs in an isolated WebKit content world. Never inspect Microsoft sign-in pages.
(()=>{
 if(location.protocol!=='https:'||!['www.xbox.com','xbox.com','play.xbox.com'].includes(location.hostname))return
 const sessions=window.webkit.messageHandlers.consoleChoice
 const clean=s=>(s||'').replace(/\s+/g,' ').trim()
 const label=e=>clean(e.getAttribute('aria-label')||e.innerText)
 const visible=e=>e.getClientRects().length&&!e.disabled&&e.getAttribute('aria-disabled')!=='true'&&!e.closest('[inert],[aria-hidden="true"]')
 const route=()=>/\/(?:remote-?play|consoles|remote-management)(?:\/|$)/i.test(location.pathname)
 function candidates(){
  if(!route()||document.querySelector('video,[aria-modal="true"]'))return []
  const result=[]
  for(const el of document.querySelectorAll('button,[role="button"],a[href]')){
   if(!visible(el)||el.closest('header,nav,footer'))continue
   const text=label(el)
   const card=el.closest('[class*="ConsoleCard" i],[class*="ConsoleItem" i],[data-testid*="console" i],li,[role="listitem"],article')
   const target=card||el.parentElement
   const title=target?.querySelector('[class*="consoleName" i],[data-testid*="console-name" i],h2,h3,h4,[role="heading"]')
   const named=text.match(/^(?:connect to|remote play (?:on|from)) (.+)$/i)
   const direct=/^(?:connect|remote play|play remotely|start remote play|connect to console)$/i.test(text)
   const tile=card===el&&/console/i.test(el.className+' '+el.getAttribute('data-testid'))
   if(!direct&&!named&&!tile)continue
   if(!card&&!named&&!title&&!/^connect$/i.test(text))continue
   if(/^(?:sign in|learn more|manage|settings|enable|set up|add |remove|turn off)/i.test(text))continue
   const name=clean(named?.[1]||title?.innerText||(tile?text.split(/\b(?:standby|on|off|online|offline|available|connected|connect)\b/i)[0]:''))
   if(name.length>100||/^(?:devices|your consoles|my consoles|consoles|xbox remote play|remote play)$/i.test(name)&&!direct)continue
   result.push({el,name})
  }
  return result.filter(a=>!result.some(b=>b!==a&&a.el.contains(b.el)))
 }
 let stopped=false,last='',stable=0
 function stop(){stopped=true;clearInterval(timer)}
 const timer=setInterval(()=>{
  if(stopped||document.hidden)return
  const choices=candidates()
  if(!choices.length){stable=0;return}
  const key=JSON.stringify(choices.map(x=>x.name))
  if(last!==key){last=key;stable=0;return}
  if(++stable<3)return
  const matches=choices.filter(x=>x.name&&x.name===preferred)
  const target=matches.length===1?matches[0]:choices.length===1&&!preferred?choices[0]:null
  if(!target)return
  stop()
  target.el.click()
 },700)
 document.addEventListener('click',e=>{
  if(!e.isTrusted||!route())return
  const choice=candidates().find(x=>x.el.contains(e.target))
  if(choice){
   stop()
   if(choice.name)sessions.postMessage(choice.name)
  }
 },true)
})()

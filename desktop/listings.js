
    const current=new URL(location.href)
    if((current.searchParams.get('page')||'1')!==expectedPage)return null
    const seen=new Set(),out=[]
    const avatar=document.querySelector('.previewAvatarPicture img, img.jcrop-preview, .channelAvatar img, .channelLogo img')
    let icon=''
    for(const src of [avatar?.getAttribute('data-src'),avatar?.getAttribute('data-original'),avatar?.getAttribute('src')]){
      if(!src)continue
      try{
        const url=new URL(src,location.href)
        if(url.protocol==='https:'&&url.hostname.endsWith('.phncdn.com')&&!url.username&&!url.password&&!url.port&&url.href.length<2048){
          icon=url.href;break
        }
      }catch{}
    }
    for(const a of document.querySelectorAll('a[href*="view_video.php?"]')){
      let link
      try{link=new URL(a.href,location.href)}catch{continue}
      const key=link.searchParams.get('viewkey')
      if(link.origin!==location.origin||!key||!/^[A-Za-z0-9_-]{5,64}$/.test(key)||seen.has(key))continue
      const card=a.closest('li.videoBox,li.pcVideoListItem,[data-video-vkey],.videoBox,li')
      if(!card||card.closest('aside,.adContainer,.sponsored,.recommendedVideos,.relatedVideos'))continue
      // The thumbnail often contains only the clock, even when it has a title attribute.
      const titleLink=card.querySelector('.title a, a.title, .videoTitle a, a.gtm-event-thumb-click, .title')
      const image=a.querySelector('img')
      const title=[titleLink?.textContent,titleLink?.getAttribute('title'),titleLink?.getAttribute('data-title'),
        a.getAttribute('title'),a.getAttribute('data-title'),image?.getAttribute('alt'),image?.getAttribute('title'),
        card.getAttribute('data-video-title'),a.getAttribute('aria-label')]
        .map(value=>(value||'').replace(/\s+/g,' ').trim())
        .find(value=>value&&!/^(?:\d{1,2}:)?\d{1,3}:[0-5]\d$/.test(value))
      const time=card.querySelector('.duration,.videoDuration,[data-duration],time')
      const raw=(time?.getAttribute('data-duration')||time?.textContent||'').trim()
      const stamp=raw.match(/\b(?:\d{1,2}:)?\d{1,3}:[0-5]\d\b/)
      const seconds=stamp?stamp[0].split(':').reduce((n,x)=>n*60+Number(x),0):Number(raw)
      if(!title||!Number.isInteger(seconds)||seconds<1||seconds>86400)continue
      seen.add(key);out.push({key,title:title.slice(0,240),seconds})
      if(out.length>=300)break
    }
    if(out.length&&icon)out[0].icon=icon
    let next=''
    for(const a of document.querySelectorAll('a[rel="next"],.pagination3 a,.pagination a,.page_next a,a[href*="page="]')){
      try{
        const url=new URL(a.href,location.href)
        if(url.origin===current.origin &&
           url.pathname.replace(/\/videos$/,'')===current.pathname.replace(/\/videos$/,'') &&
           url.searchParams.get('page')===String(Number(expectedPage)+1)){
          next=url.href;break
        }
      }catch{}
    }
    return {rows:out,next}
    
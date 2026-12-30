const assert=require('node:assert/strict')
const fs=require('node:fs')
const source=fs.readFileSync(__dirname+'/AdultListings.swift','utf8')
const script=source.split('static let extract = #"""')[1].split('"""#')[0]
const extract=new Function('document','location','expectedPage',script)
const origin='https://example.org',path='/channels/demo/videos'
function page(n){
  const location=new URL(origin+path+'?page='+n)
  const entries=Array.from({length:40},(_,i)=>{
    const id=(n-1)*39+i
    const card={
      closest:()=>null,
      getAttribute:()=>null,
      querySelector:selector=>selector.startsWith('.duration')?
        {textContent:'01:30',getAttribute:()=>null}:{textContent:'Show '+id,getAttribute:()=>null}
    }
    return {href:origin+'/view_video.php?viewkey=sample_'+id,closest:()=>card,
      querySelector:()=>null,getAttribute:()=>null}
  })
  const links=['https://other.example/'+path+'?page=2',origin+'/channels/elsewhere/videos?page=2',
    origin+path+'?page='+(n+1)].map(href=>({href}))
  const document={querySelector:()=>null,querySelectorAll:s=>s.includes('view_video.php')?entries:links}
  assert.equal(extract(document,location,String(n+1)),null)
  return extract(document,location,String(n))
}
for(let n=1;n<=8;n++){
  const result=page(n)
  assert.equal(result.rows.length,40)
  assert.equal(result.rows[0].seconds,90)
  assert.equal(result.next,origin+path+'?page='+(n+1))
}
console.log('PASS listing pagination, stale documents, channel boundaries and duration parsing')

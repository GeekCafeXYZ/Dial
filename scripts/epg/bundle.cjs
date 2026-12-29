// Run from .build. Only pinned provider code is compiled into the application.
const fs=require('node:fs'), path=require('node:path'), zlib=require('node:zlib')
const esbuild=require(path.resolve('tools/node_modules/esbuild'))
const {xml2js}=require(path.resolve('epg/node_modules/xml-js'))
const out=process.argv[2]
const loaders=[], channels=new Map()
for(const site of fs.readdirSync('epg/sites').sort()){
 const dir='epg/sites/'+site, file=dir+'/'+site+'.config.js'
 if(!fs.existsSync(file))continue
 const code=fs.readFileSync(file,'utf8')
 if(/eval\s*\(|new Function|execSync|child_process|awswaf|require\(['"]vm|__dirname|readFileSync|rejectUnauthorized:\s*false/.test(code))continue
 loaders.push(JSON.stringify(site)+':()=>require('+JSON.stringify('./'+file)+')')
 for(const name of fs.readdirSync(dir).filter(n=>n.endsWith('.channels.xml')).sort()){
   const root=xml2js(fs.readFileSync(dir+'/'+name,'utf8'),{compact:true})
   for(const entry of [].concat(root.channels?.channel||[])){
     const {xmltv_id:id,site_id,lang}=entry._attributes||{}
     if(!id||!site_id)continue
     if(!channels.has(id))channels.set(id,[])
     channels.get(id).push([site,site_id,lang,entry._text||id,name])
   }
 }
}
fs.writeFileSync(out+'/channels.gz',zlib.gzipSync(JSON.stringify([...channels])))
const input='const providers={'+loaders.join(',')+'};\n'+fs.readFileSync('../Source/EPG.cjs','utf8')
const result=esbuild.buildSync({stdin:{contents:input,resolveDir:process.cwd()},platform:'node',
 nodePaths:[path.resolve('epg/node_modules')],format:'cjs',target:'node22',bundle:true,
 legalComments:'eof',outfile:out+'/grab.cjs',metafile:true})
const notices=new Set()
for(const file of Object.keys(result.metafile.inputs)){
 if(!file.includes('node_modules/'))continue
 let dir=path.dirname(file)
 while(!fs.existsSync(dir+'/package.json')&&dir!=='.')dir=path.dirname(dir)
 while(dir!=='.'){
   const license=fs.readdirSync(dir).find(n=>/^licen[sc]e(\.md|\.txt)?$/i.test(n))
   if(license){notices.add(dir+'\n'+fs.readFileSync(dir+'/'+license,'utf8'));break}
   dir=path.dirname(dir)
 }
}
fs.writeFileSync(out+'/ThirdParty.txt',[...notices].join('\n\n'))
console.log(loaders.length+' provider configurations, '+channels.size+' mapped IDs')

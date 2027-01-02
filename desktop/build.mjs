import fs from 'node:fs'
import path from 'node:path'
import {createHash} from 'node:crypto'
import {fileURLToPath} from 'node:url'
import {execFileSync} from 'node:child_process'
import {unzipSync,zipSync} from 'fflate'
import * as PE from 'pe-library'
import {Resource,Data} from 'resedit'
import {buildSync} from 'esbuild'
import ico from 'png-to-ico'
process.chdir(fileURLToPath(new URL('.',import.meta.url)))
const cache=path.resolve('../.build/desktop'),out=path.join(cache,'app')
const source=path.resolve(process.env.DIAL_SOURCE||'../Source')
const read=file=>fs.readFileSync(file,'utf8')
const {version}=JSON.parse(read('package.json'))
fs.rmSync(out,{recursive:true,force:true})
const assets={}
function write(file,data){
 const dest=path.join(out,file)
 fs.mkdirSync(path.dirname(dest),{recursive:true})
 assets['resources/app/'+file]=Buffer.from(data)
 fs.writeFileSync(dest,data)
}
const copy=(from,to=path.basename(from))=>write(to,fs.readFileSync(from))
for(const file of ['main.cjs','rumble-session.cjs','guide.html','watch.css','listings.js','Rumble.js','preload.cjs','platform.js','account.cjs','providers.cjs','twitch.cjs','core.cjs'])copy(file)
for(const file of ['Dial.png','DialChannels.png','AdultPlayback.js','TVQuality.js','Xbox.js','XboxPlayback.js','ca_stingray.m3u'])copy(path.join(source,file))
copy('node_modules/hls.js/dist/hls.min.js')
copy('node_modules/hls.js/LICENSE','HLS-LICENSE.txt')
write('package.json',JSON.stringify({name:'dial',productName:'Dial',version,main:'main.cjs',description:'Dial TV guide',author:'GeekCafeXYZ'}))
copy('node_modules/sax/LICENSE.md','XMLTV-SAX-LICENSE.md')
for(const name of ['backup','updates','community']){
 const result=buildSync({entryPoints:[name+'.cjs'],platform:'node',target:'node22',bundle:true,external:['electron'],write:false,legalComments:'inline'})
 write(name+'.cjs',result.outputFiles[0].contents)
}
const shared=path.resolve('../Dial.app/Contents/Resources')
let epg=path.join(shared,'EPG')
if(!fs.existsSync(path.join(epg,'grab.cjs'))){
 epg=path.join(cache,'EPG')
 const build=path.resolve('../.build'),tools=path.join(build,'tools'),providers=path.join(build,'epg')
 fs.mkdirSync(tools,{recursive:true})
 fs.mkdirSync(epg,{recursive:true})
 const run=(cwd,exe,...args)=>execFileSync(exe,args,{cwd,stdio:'inherit'})
 const rev=read('../scripts/epg/build.sh').match(/^rev=([a-f0-9]{40})/m)[1]
 if(!fs.existsSync(path.join(providers,'.git'))){
   run(build,'git','init','epg')
   run(providers,'git','fetch','--depth','1','https://github.com/iptv-org/epg.git',rev)
   run(providers,'git','checkout','--detach','FETCH_HEAD')
 }
 if(execFileSync('git',['rev-parse','HEAD'],{cwd:providers,encoding:'utf8'}).trim()!==rev)throw Error('Wrong EPG revision')
 run(providers,'git','diff','--exit-code','HEAD','--')
 for(const file of ['package.json','package-lock.json'])fs.copyFileSync('../scripts/epg/'+file,path.join(tools,file))
 for(const dir of [tools,providers])run(dir,process.execPath,process.env.npm_execpath,'ci','--ignore-scripts','--no-audit','--no-fund')
 run(build,process.execPath,'../scripts/epg/bundle.cjs',epg)
 fs.copyFileSync(path.join(providers,'LICENSE'),path.join(epg,'IPTV-ORG-LICENSE.txt'))
}
for(const file of ['grab.cjs','channels.gz','ThirdParty.txt','IPTV-ORG-LICENSE.txt'])copy(path.join(epg,file),'EPG/'+file)
if(fs.existsSync(path.join(shared,'categories.json')))copy(path.join(shared,'categories.json'))
else{
 const channels=await (await fetch('https://iptv-org.github.io/api/channels.json')).json()
 write('categories.json',JSON.stringify(Object.fromEntries(channels.filter(c=>c.id&&c.categories?.length).map(c=>[c.id,c.categories]))))
}
if(!process.argv.includes('--app-only')){
 const runtime=path.join(cache,'electron.zip')
 if(!fs.existsSync(runtime)){
   const r=await fetch('https://github.com/electron/electron/releases/download/v45.8.3/electron-v45.8.3-win32-x64.zip')
   if(!r.ok)throw Error('Electron download failed')
   fs.writeFileSync(runtime,new Uint8Array(await r.arrayBuffer()))
 }
 const bytes=fs.readFileSync(runtime)
 if(createHash('sha256').update(bytes).digest('hex')!=='ecd177071a451c969516cc945187ea1c9dcd5c95804c852081e8d36a994c7600')throw Error('Unexpected Electron archive')
 const files=unzipSync(bytes)
 const exe=PE.NtExecutable.from(files['electron.exe'],{ignoreCert:true})
 const res=PE.NtExecutableResource.from(exe)
 const icons=Data.IconFile.from(await ico(path.join(source,'Dial.png')))
 Resource.IconGroupEntry.replaceIconsForResource(res.entries,1,1033,icons.icons.map(i=>i.data))
 const info=Resource.VersionInfo.fromEntries(res.entries)[0]
 info.setStringValues({lang:1033,codepage:1200},{CompanyName:'GeekCafeXYZ',ProductName:'Dial',FileDescription:'Dial TV Guide',OriginalFilename:'Dial.exe',InternalName:'Dial'})
 info.setFileVersion(...version.split('-')[0].split('.').map(Number),0,1033)
 info.setProductVersion(...version.split('-')[0].split('.').map(Number),0,1033)
 info.outputToResourceEntries(res.entries)
 res.outputResource(exe)
 files['Dial.exe']=new Uint8Array(exe.generate())
 delete files['electron.exe']
 delete files['resources/default_app.asar']
 files['START-HERE.txt']=fs.readFileSync('START-HERE.txt')
 const archive=zipSync({Dial:{...files,...assets}},{level:5})
 const dest=path.join(cache,'Dial-'+version+'-Windows-x64.zip')
 fs.writeFileSync(dest,archive)
 console.log(dest,archive.length,createHash('sha256').update(archive).digest('hex'))
}

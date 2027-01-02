import {build,Platform,Arch} from 'electron-builder'
import {execFileSync} from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('.',import.meta.url)))
const root=path.resolve('../.build/desktop')
const app=path.join(root,'app')
const mac=process.platform==='darwin'
const preview=process.argv.includes('--preview')
const {version}=JSON.parse(fs.readFileSync(path.join(app,'package.json')))
const output=path.join(root,preview?'preview':'release')
if(preview&&!mac)throw Error('Use npm run build for the portable Windows package.')
const config={
 appId:'ca.geekcafe.dial.desktop',productName:'Dial',electronVersion:'45.8.3',
 directories:{output},asar:false,npmRebuild:false,
 artifactName:'Dial-${version}-${os}-${arch}.${ext}',
 publish:preview?null:{provider:'github',owner:'GeekCafeXYZ',repo:'Dial',channel:version.includes('-')?'beta':'latest'},
 forceCodeSigning:!preview,
 mac:{icon:path.resolve('../Source/Dial.icns'),category:'public.app-category.entertainment',
      ...(preview?{identity:null}:{hardenedRuntime:true,notarize:true})},
 win:{icon:path.resolve('../Source/Dial.png')},
 nsis:{oneClick:false,allowToChangeInstallationDirectory:true}
}
if(process.env.DIAL_ELECTRON_DIST)config.electronDist=path.resolve(process.env.DIAL_ELECTRON_DIST)
const targets=mac?Platform.MAC.createTarget(preview?['dir']:['zip','dmg'],Arch[process.arch]):Platform.WINDOWS.createTarget(['nsis'],Arch.x64)
await build({projectDir:app,targets,config,publish:'never'})
if(preview){
 const bundle=path.join(output,process.arch==='arm64'?'mac-arm64':'mac','Dial.app')
 execFileSync('codesign',['--force','--deep','--sign','-',bundle])
 execFileSync('codesign',['--verify','--deep','--strict',bundle])
 const dest=path.join(root,'Dial-'+version+'-macOS-'+process.arch+'.zip')
 execFileSync('ditto',['-c','-k','--sequesterRsrc','--keepParent',bundle,dest])
 console.log(dest)
}

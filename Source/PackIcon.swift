import Cocoa
let folder=URL(fileURLWithPath:CommandLine.arguments[1])
func size(_ n:Int)->Data{
 var v=UInt32(n).bigEndian
 return withUnsafeBytes(of:&v){Data($0)}
}
var bytes=Data()
for (n,lo,hi) in [(16,"icp4","ic11"),(32,"icp5","ic12"),(128,"ic07","ic13"),(256,"ic08","ic14"),(512,"ic09","ic10")] {
 for (suffix,key) in [("",lo),("@2x",hi)] {
  let png=try Data(contentsOf:folder.appendingPathComponent("icon_\(n)x\(n)\(suffix).png"))
  bytes.append(Data(key.utf8));bytes.append(size(8+png.count));bytes.append(png)
 }
}
let icns=Data("icns".utf8)+size(bytes.count+8)+bytes
let image=NSImage(data:icns)!
print(image.representations.map{$0.pixelsWide})
precondition(image.representations.contains{$0.pixelsWide==1024})
try icns.write(to:URL(fileURLWithPath:"Dial.icns"))

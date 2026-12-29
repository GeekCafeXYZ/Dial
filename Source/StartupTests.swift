import Foundation
@main struct Check {
 static func main() throws {
    let keys=["refresh","client","twitch.device.v1"]
    var disk=Dictionary(uniqueKeysWithValues:keys.map{($0,Data($0.utf8))})
    let before=disk
    var reads=0,deny=true
    func make()->StartupVault {
        StartupVault(read:{reads+=1;return disk[$0]},write:{if deny {throw Problem("Denied")};disk[$0]=$1})
    }
    let first=make()
    do{_=try first.get("refresh");fatalError()}catch{}
    precondition(before==disk)
    deny=false
    for key in keys {let data=try first.get(key);precondition(data==before[key])}
    precondition(disk.count==1)
    reads=0
    let second=make()
    for _ in 0..<500 {for key in keys {let data=try second.get(key);precondition(data==before[key])}}
    precondition(reads==1)
    try second.put("refresh",nil)
    let third=make()
    let removed=try third.get("refresh"),kept=try third.get("twitch.device.v1")
    precondition(removed==nil&&kept==before["twitch.device.v1"])
    do{try first.put("client",Data("new".utf8));fatalError()}catch{}
    let intact=try make().get("client")
    precondition(intact==before["client"])
    print("PASS simulated migration, failed copy, 1500 session accesses with one read, independent logout")
 }
}

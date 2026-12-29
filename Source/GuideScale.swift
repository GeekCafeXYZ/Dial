import Foundation

enum GuideScale:String,CaseIterable {
    case auto,compact,large,extra
    func zoom(in size:CGSize,external:Bool)->CGFloat {
        let target:CGFloat
        switch self {
        case .auto: target = external ? 1280 : 1600
        case .compact: target = 1600
        case .large: target = 1280
        case .extra: target = 1120
        }
        // Use logical points so a Retina panel isn't magnified twice.
        return max(1,min(size.width/target,size.height/(target*9/16),5))
    }
}

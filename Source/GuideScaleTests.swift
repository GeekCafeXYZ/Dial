import Foundation
@main struct GuideScaleTests {
    static func main(){
        func scale(_ w:Int,_ h:Int,_ mode:GuideScale = .auto,_ external:Bool = true)->CGFloat{
            mode.zoom(in:CGSize(width:CGFloat(w),height:CGFloat(h)),external:external)
        }
        precondition(scale(2560,1440)==2 && scale(3840,2160)==3)
        precondition(scale(1512,949,.auto,false)==1 && scale(870,650)==1)
        precondition(scale(1920,1080)==1.5 && scale(3440,1440)==2)
        precondition(scale(2560,1440,.compact)<2 && scale(2560,1440,.extra)>2)
        precondition(scale(1280,720,.extra)>1 && scale(870,650,.extra)==1)
        print("PASS TV scaling, laptop, narrow and ultrawide windows, compact and extra-large presets")
    }
}

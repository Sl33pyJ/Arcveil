// Renders the public UI with sample data. Does not connect sources or read media.
import AppKit
import SwiftUI
import ImageIO
import UniformTypeIdentifiers
@main struct Showcase {
 @MainActor static func main() throws {
    let app=NSApplication.shared;app.setActivationPolicy(.accessory);app.finishLaunching()
    UserDefaults.standard.setVolatileDomain(["palette":"Ember","cards":false,"compact":false,"tintStrength":0.55,"useCustomInk":false,"mediaWidget":true,"showOutputSources":true,"hiddenSources":[],"animate":true,"bloom":true,"monkeyTheme":"","customInk":"","soundTunings":try Data(contentsOf:URL(fileURLWithPath:"Tests/Fixtures/tuning-library.json"))],forName:UserDefaults.argumentDomain)
    let mixer=Mixer();mixer.preview=true;mixer.selected=["browser","music"];mixer.output="MacBook Pro Speakers";mixer.spatialBypass=false
    mixer.apps=[Source(id:"browser",name:"Safari",processes:[1],icon:NSImage(systemSymbolName:"safari.fill",accessibilityDescription:nil)),Source(id:"music",name:"Music",processes:[2],icon:NSImage(systemSymbolName:"music.note",accessibilityDescription:nil))]
    mixer.mixes=["browser":Mix(mode:0,volume:0.64),"music":Mix(mode:2,volume:0.48)]
    mixer.levels=["browser":0.18,"music":0.7]
    MediaModel.shared.current=Playing(id:"music",name:"Music",title:"Evening Signals",artist:"Arcveil demo",playing:true)
    let budget=PanelBudget();budget.height=720
    func snapshot<V:View>(_ view:V)->CGImage {
        let host=NSHostingView(rootView:view.environment(\.colorScheme,.dark))
        let size=host.fittingSize
        let window=NSWindow(contentRect:NSRect(origin:CGPoint(x:-10000,y:0),size:size),styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false;window.backgroundColor = .clear;window.isOpaque=false;window.contentView=host
        window.orderBack(nil)
        RunLoop.main.run(until:Date().addingTimeInterval(0.06))
        host.layoutSubtreeIfNeeded()
        let rep=host.bitmapImageRepForCachingDisplay(in:host.bounds)!
        host.cacheDisplay(in:host.bounds,to:rep);window.orderOut(nil)
        return rep.cgImage!
    }
    func png<V:View>(_ view:V,_ name:String)->CGImage {
        let image=snapshot(view)
        try! NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"Art/"+name+".png"))
        return image
    }
    func panel(_ settings:Bool=false,_ page:Int=0,_ expanded:String?=nil)->some View {
        Panel(budget:budget,mixer:mixer,expanded:expanded,settings:settings,page:page)
            .background(LinearGradient(colors:[Color(red:0.15,green:0.12,blue:0.11),Color(red:0.055,green:0.065,blue:0.08)],startPoint:.topLeading,endPoint:.bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius:22))
    }
    let home=png(panel(),"Preview")
    _=png(panel(true),"Appearance")
    _=png(panel(true,1),"AudioSettings")
    _=png(panel(true,3),"Updates")
    budget.height=1080
    _=png(panel(false,0,"music"),"Spatial")
    budget.height=720
    func sheet<V:View>(_ view:V)->some View {
        VStack(alignment:.leading,spacing:16){Text("Arcveil").font(.system(size:24,weight:.semibold,design:.rounded));view}
            .padding(22).frame(width:390).foregroundStyle(Ink(.ember)[.text]).background(Ink(.ember).base)
            .environment(\.ink,Ink(.ember)).clipShape(RoundedRectangle(cornerRadius:22))
    }
    _=png(sheet(SetupGuide(mixer:mixer,visible:.constant(true))),"Setup")
    _=png(sheet(SetupGuide(mixer:mixer,visible:.constant(true),step:4)),"SetupTest")
    _=png(sheet(ThemeLibrary(preset:.constant(.ember),code:.constant(""),custom:.constant(false),open:true)),"ThemeLibrary")
    _=png(sheet(AudioStatus(mixer:mixer,expanded:true)),"AudioStatus")
    _=png(sheet(SavedTunings(mix:.constant(Mix(mode:3,tuning:.room)),expanded:true)),"SavedTunings")
    _=png(sheet(MediaWidget(preview:true)),"Player")
    let light=MonkeyPalette.all.first{$0.name=="9009"}!
    _=png(ThemeLibrary(preset:.constant(.ember),code:.constant(light.code),custom:.constant(true),open:true).padding(20).frame(width:390).background(Ink(.ember,light.code).base).foregroundStyle(Ink(.ember,light.code)[.text]).environment(\.ink,Ink(.ember,light.code)),"LightTheme")
    func gif(_ name:String,_ count:Int,_ frame:(Int)->CGImage){
        let url=URL(fileURLWithPath:"Art/"+name+".gif")
        let dest=CGImageDestinationCreateWithURL(url as CFURL,UTType.gif.identifier as CFString,count,nil)!
        CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
        for i in 0..<count{CGImageDestinationAddImage(dest,frame(i),[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.05]] as CFDictionary)}
        precondition(CGImageDestinationFinalize(dest))
    }
    let style=png(panel(true),"Appearance")
    let canvas=CGSize(width:420,height:max(CGFloat(home.height),CGFloat(style.height))/2+32)
    gif("Ember",120){i in
        let t=Double(i)/20
        mixer.levels=["browser":Float(0.13+0.12*sin(t*3)),"music":Float(0.32+0.3*abs(sin(t*4)))];
        let image=snapshot(panel())
        let context=CGContext(data:nil,width:Int(canvas.width*2),height:Int(canvas.height*2),bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x:2,y:2);context.setFillColor(NSColor(red:0.025,green:0.03,blue:0.04,alpha:1).cgColor);context.fill(CGRect(origin:.zero,size:canvas))
        let homeHeight=CGFloat(image.height)/2,styleHeight=CGFloat(style.height)/2
        let progress:Double
        if i<36 || i>=108{progress=0}
        else if i<48{let u=Double(i-36)/12;progress=1-pow(1-u,3)}
        else if i<96{progress=1}
        else{let u=Double(i-96)/12;progress=pow(1-u,3)}
        let height=homeHeight+(styleHeight-homeHeight)*progress
        let clip=CGRect(x:15,y:canvas.height-16-height,width:390,height:height)
        context.saveGState();context.addPath(CGPath(roundedRect:clip,cornerWidth:22,cornerHeight:22,transform:nil));context.clip()
        context.draw(image,in:CGRect(x:15,y:canvas.height-16-homeHeight,width:390,height:homeHeight))
        if progress>0{
            context.saveGState()
            let radius=progress*hypot(390,styleHeight)
            context.addEllipse(in:CGRect(x:391-radius,y:canvas.height-16-radius,width:radius*2,height:radius*2));context.clip()
            context.setFillColor(NSColor(red:0.04,green:0.035,blue:0.03,alpha:1).cgColor)
            context.fill(CGRect(x:15,y:canvas.height-16-styleHeight,width:390,height:styleHeight))
            context.draw(style,in:CGRect(x:15,y:canvas.height-16-styleHeight,width:390,height:styleHeight))
            context.restoreGState()
        }
        context.restoreGState()
        return context.makeImage()!
    }
    gif("EmberTray",80){i in
        let t=Double(i)/20,energy=max(0,sin(t*4.2))
        let frame=Strand(phase:t*1.16,power:energy*0.8,now:t,accents:[.init(start:floor(t/0.55)*0.55,strength:0.9)])
        let image=StatusMeter.strands(frame,colors:Ink(.ember).strands,glow:true)
        return image.cgImage(forProposedRect:nil,context:nil,hints:nil)!
    }
    gif("Helix",80){i in
        let t=Double(i)/20
        let ctx=CGContext(data:nil,width:600,height:230,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(NSColor(red:0.05,green:0.045,blue:0.04,alpha:1).cgColor);ctx.fill(CGRect(x:0,y:0,width:600,height:230))
        ctx.translateBy(x:50,y:45)
        Strand(phase:t*1.16,power:0.35+0.3*abs(sin(t*3)),now:t,accents:[.init(start:floor(t/0.55)*0.55,strength:0.9)]).draw(ctx,size:CGSize(width:500,height:140),colors:Ink(.ember).strands,glow:true)
        return ctx.makeImage()!
    }
    print("Rendered public showcase; \(home.width) px mixer, 194 distinct themes, sample data only")
 }
}

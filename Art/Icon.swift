import AppKit

let image = NSImage(size:NSSize(width:1024,height:1024))
image.lockFocus()
let shape = NSBezierPath(roundedRect:NSRect(x:88,y:88,width:848,height:848),xRadius:194,yRadius:194)
let navy = NSColor(srgbRed:0.035,green:0.05,blue:0.11,alpha:1)
let lake = NSColor(srgbRed:0.1,green:0.25,blue:0.35,alpha:1)
NSGradient(colors:[lake,navy,NSColor(srgbRed:0.19,green:0.14,blue:0.35,alpha:1)])!.draw(in:shape,angle:-50)
NSColor.white.withAlphaComponent(0.23).setStroke()
shape.lineWidth = 3
shape.stroke()
for i in 0...5 {
    let path = NSBezierPath()
    let f = CGFloat(i)/5
    path.move(to:.init(x:211,y:360+f*214))
    path.curve(to:.init(x:813,y:410+f*220),controlPoint1:.init(x:445,y:380+f*610),controlPoint2:.init(x:563,y:40+f*566))
    NSColor(srgbRed:0.31+f*0.43,green:0.98-f*0.32,blue:0.91+f*0.09,alpha:1).setStroke()
    path.lineWidth = 30
    path.lineCapStyle = .round
    path.stroke()
}
image.unlockFocus()
for scale in [1,2] {
    for size in [16,32,128,256,512] {
        let n = size*scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in:NSRect(x:0,y:0,width:n,height:n))
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale==1 ? "" : "@2x"
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/Arcveil.iconset/icon_\(size)x\(size)\(suffix).png"))
    }
}

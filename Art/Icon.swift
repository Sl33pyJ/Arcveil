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
let aqua = NSColor(srgbRed:0.23,green:0.98,blue:0.94,alpha:1)
let violet = NSColor(srgbRed:0.72,green:0.51,blue:1,alpha:1)
func node(_ t:Double,_ side:Double) -> NSPoint {
    let x = (t-0.5)*676
    let y = cos(t*2*Double.pi)*138*side
    return NSPoint(x:512+(x-y)*0.707107,y:512+(x+y)*0.707107)
}
for i in [1,2,6,7,8,9,10,14,15] {
    let t = Double(i)/16
    let p = NSBezierPath()
    p.move(to:node(t,1)); p.line(to:node(t,-1))
    NSColor.white.withAlphaComponent(0.35).setStroke()
    p.lineWidth = 13
    p.stroke()
}
for side in [-1.0,1.0] {
    let tint = side > 0 ? aqua:violet
    let path = NSBezierPath()
    path.move(to:node(0,side))
    for j in 1...160 { path.line(to:node(Double(j)/160,side)) }
    path.lineCapStyle = .round
    NSGraphicsContext.saveGraphicsState()
    let light = NSShadow()
    light.shadowBlurRadius = 42
    light.shadowColor = tint.withAlphaComponent(0.72)
    light.shadowOffset = .zero
    light.set()
    navy.setStroke()
    path.lineWidth = 72
    path.stroke()
    NSGraphicsContext.restoreGraphicsState()
    tint.setStroke()
    path.lineWidth = 52
    path.stroke()
    for t in [0.0,1.0] {
        let n = node(t,side)
        NSColor.white.withAlphaComponent(0.8).setFill()
        NSBezierPath(ovalIn:NSRect(x:n.x-13,y:n.y-13,width:26,height:26)).fill()
    }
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

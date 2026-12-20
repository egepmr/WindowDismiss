// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

// Finder lays out icons from the top left. The canvas is 640 × 456 points.
func color(_ n:Int) -> NSColor {
    NSColor(srgbRed:CGFloat(n >> 16)/255, green:CGFloat((n >> 8) & 255)/255,
            blue:CGFloat(n & 255)/255, alpha:1)
}
func draw(_ scale:Int) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:640*scale,pixelsHigh:456*scale,
        bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
        bytesPerRow:0,bitsPerPixel:0)!
    let ctx = NSGraphicsContext(bitmapImageRep:bitmap)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x:CGFloat(scale),y:CGFloat(scale))
    let bounds = NSRect(x:0,y:0,width:640,height:456)
    NSGradient(starting:color(0xe4eeff),ending:color(0xf8fbff))!.draw(in:bounds,angle:90)
    for x in [-42,682] {
        for i in 0..<4 {
            let r = CGFloat(74+i*17)
            let path = NSBezierPath(roundedRect:NSRect(x:CGFloat(x)-r,y:447-r,width:2*r,height:2*r),xRadius:r*0.52,yRadius:r*0.52)
            color(0x578bff).withAlphaComponent(0.13).setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }
    }
    func label(_ text:String,_ y:CGFloat,_ size:CGFloat,_ weight:NSFont.Weight,_ ink:Int) {
        let attr:[NSAttributedString.Key:Any] = [NSAttributedString.Key.font:NSFont.systemFont(ofSize:size,weight:weight),
                                  NSAttributedString.Key.foregroundColor:color(ink)]
        let line = NSAttributedString(string:text,attributes:attr)
        line.draw(at:NSPoint(x:round(320-line.size().width/2),y:y))
    }
    label("Install WindowDismiss",378,30,.bold,0x102344)
    label("Drag WindowDismiss to the Applications folder.",345,16,.regular,0x394d70)
    for x in [166,474] {
        let tile = NSBezierPath(roundedRect:NSRect(x:x-97,y:153,width:194,height:162),xRadius:28,yRadius:28)
        NSColor.white.withAlphaComponent(0.72).setFill()
        tile.fill()
        NSColor.white.setStroke()
        tile.stroke()
    }
    let arrow = NSBezierPath()
    arrow.move(to:NSPoint(x:287,y:252))
    arrow.line(to:NSPoint(x:351,y:252))
    arrow.move(to:NSPoint(x:332,y:272))
    arrow.line(to:NSPoint(x:352,y:252))
    arrow.line(to:NSPoint(x:332,y:232))
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.lineWidth = 7
    color(0x2563ec).setStroke()
    arrow.stroke()
    label("Updating? Choose “Replace” instead of “Keep Both”.",117,15,.semibold,0x204582)
    label("Then open WindowDismiss from Applications.",95,13,.regular,0x425676)
    let name = scale == 1 ? "install.png" : "install@2x.png"
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent(name))
}
try draw(1)
try draw(2)

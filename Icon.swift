// Copyright (C) 2026 egepmr
// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
let image = NSImage(size:NSSize(width:1024,height:1024))
image.lockFocus()
func tile(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ radius:CGFloat,_ a:Int,_ b:Int) {
    func color(_ n:Int) -> NSColor {
        NSColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:1)
    }
    let path = NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:radius,yRadius:radius)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.26)
    shadow.shadowBlurRadius = 21
    shadow.shadowOffset = NSSize(width:0,height:-12)
    shadow.set()
    color(b).setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting:color(a),ending:color(b))!.draw(in:path,angle:-75)
}
tile(100,100,824,824,190,0x388bff,0x222096)
tile(330,381,460,370,66,0xcbfaff,0x57c2ff)
tile(227,275,460,370,66,0xffffff,0xcedfff)
tile(480,195,340,340,170,0xff7963,0xe71940)
let cross = NSBezierPath()
cross.lineWidth = 48
cross.lineCapStyle = .round
for d:CGFloat in [-70,70] {
    cross.move(to:NSPoint(x:580,y:365-d))
    cross.line(to:NSPoint(x:720,y:365+d))
}
NSColor.white.setStroke()
cross.stroke()
image.unlockFocus()
let bitmap = NSBitmapImageRep(data:image.tiffRepresentation!)!
try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))

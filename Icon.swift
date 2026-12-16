import AppKit
for n in [16,32,128,256,512] {
    for scale in 1...2 {
        let side = n*scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:side,pixelsHigh:side,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(side)/1024,y:CGFloat(side)/1024)
        func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat)->NSBezierPath {
            NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)
        }
        let tile = rect(100,100,824,824,190)
        ctx.saveGState()
        ctx.setShadow(offset:CGSize(width:0,height:-12),blur:24,color:NSColor.black.withAlphaComponent(0.3).cgColor)
        NSColor.black.setFill(); tile.fill(); ctx.restoreGState()
        NSGradient(starting:NSColor(srgbRed:0.03,green:0.18,blue:0.32,alpha:1),ending:NSColor(srgbRed:0.02,green:0.72,blue:0.68,alpha:1))!.draw(in:tile,angle:65)
        NSColor.white.setStroke(); NSColor.white.setFill()
        let shell = rect(223,343,536,338,75); shell.lineWidth = 46; shell.stroke()
        rect(806,445,38,134,19).fill()
        let bolt = NSBezierPath()
        bolt.move(to:NSPoint(x:568,y:775))
        for (x,y) in [(359,481),(480,481),(412,250),(633,550),(509,550)] { bolt.line(to:NSPoint(x:x,y:y)) }
        bolt.close(); NSColor(srgbRed:0.76,green:1,blue:0.66,alpha:1).setFill()
        NSColor(srgbRed:0.02,green:0.44,blue:0.5,alpha:1).setStroke(); bolt.lineWidth = 30; bolt.lineJoinStyle = .round; bolt.stroke(); bolt.fill()
        NSGraphicsContext.current = nil
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/VoltBell.iconset/icon_\(n)x\(n)\(scale==2 ? "@2x":"").png"))
    }
}

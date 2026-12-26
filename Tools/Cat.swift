// Original geometric placeholder, rendered by macOS Core Graphics.
import AppKit

func render(icon: Bool, dest: String) throws {
    let h = icon ? 1024 : 704
    let alpha: CGImageAlphaInfo = icon ? .noneSkipLast : .premultipliedLast
    let g = CGContext(data: nil, width: 1024, height: h, bitsPerComponent: 8, bytesPerRow: 4096,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: alpha.rawValue)!
    func color(_ rgb: Int) -> CGColor {
        CGColor(red: CGFloat(rgb >> 16)/255, green: CGFloat((rgb >> 8) & 255)/255,
                blue: CGFloat(rgb & 255)/255, alpha: 1)
    }
    func oval(_ rgb: Int, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        g.setFillColor(color(rgb))
        g.fillEllipse(in: CGRect(x: x, y: y, width: w, height: h))
    }
    func curve(_ rgb: Int, _ width: CGFloat, _ a: CGPoint, _ b: CGPoint, _ c: CGPoint) {
        g.setStrokeColor(color(rgb))
        g.setLineWidth(width)
        g.move(to: a)
        g.addQuadCurve(to: c, control: b)
        g.strokePath()
    }
    g.setLineCap(.round)
    if icon {
        g.setFillColor(color(0x302637))
        g.fill(CGRect(x: 0, y: 0, width: 1024, height: h))
        g.translateBy(x: 0, y: 160)
    }
    let ginger = 0xEE985D, cream = 0xFFE2B5, ink = 0x54303A
    oval(0x574153, 49, 19, 928, 205)
    oval(0x93606A, 57, 53, 910, 170)
    oval(ginger, 319, 81, 602, 429)
    for x in [590, 656, 722] {
        curve(0xC66B48, 32, .init(x: x, y: 486 - (x-590)/4), .init(x: x+38, y: 439), .init(x: x+34, y: 392))
    }
    // Ears, cheeks and closed eyes.
    for side in [false, true] {
        g.saveGState()
        if side { g.translateBy(x: 688, y: 0); g.scaleBy(x: -1, y: 1) }
        g.move(to: .init(x: 140, y: 322))
        g.addQuadCurve(to: .init(x: 155, y: 535), control: .init(x: 116, y: 535))
        g.addQuadCurve(to: .init(x: 303, y: 422), control: .init(x: 188, y: 537))
        g.setFillColor(color(ginger))
        g.fillPath()
        curve(0xC66B48, 30, .init(x: 169, y: 397), .init(x: 152, y: 515), .init(x: 226, y: 426))
        g.restoreGState()
    }
    oval(0xFFB471, 115, 113, 466, 337)
    oval(cream, 177, 116, 339, 131)
    for x in [215, 394] {
        curve(ink, 14, .init(x: x, y: 287), .init(x: x+41, y: 249), .init(x: x+82, y: 287))
    }
    oval(ink, 327, 229, 34, 19)
    for x in [306, 344] {
        curve(ink, 7, .init(x: x, y: 221), .init(x: x+19, y: 199), .init(x: x+38, y: 221))
    }
    oval(cream, 166, 96, 148, 74)
    oval(cream, 336, 92, 147, 75)
    curve(0xCB7048, 107, .init(x: 876, y: 258), .init(x: 884, y: 92), .init(x: 548, y: 136))
    curve(cream, 107, .init(x: 615, y: 129), .init(x: 553, y: 125), .init(x: 518, y: 139))
    for (x,y,r): (CGFloat,CGFloat,CGFloat) in [(99,617,23), (626,615,38), (904,476,21), (481,566,12)] {
        g.setFillColor(color(cream))
        g.move(to: .init(x: x, y: y+r))
        for (dx,dy): (CGFloat,CGFloat) in [(1,0),(0,-1),(-1,0),(0,1)] {
            g.addQuadCurve(to: .init(x: x+dx*r, y: y+dy*r), control: .init(x: x, y: y))
        }
        g.fillPath()
    }
    let rep = NSBitmapImageRep(cgImage: g.makeImage()!)
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dest))
}

try render(icon: false, dest: "Resources/cat.png")
try render(icon: true, dest: "Resources/Assets.xcassets/AppIcon.appiconset/Icon.png")

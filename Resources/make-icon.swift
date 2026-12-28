// Draws the app icon and writes Resources/AppIcon.icns and docs/images/icon.png. Run from the project folder:
//   swift Resources/make-icon.swift
import AppKit

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func gradient(_ a: Int, _ b: Int) -> CGGradient { CGGradient(colorsSpace: nil, colors: [color(a), color(b)] as CFArray, locations: nil)! }

let font: CTFont = {
    let file = URL(fileURLWithPath: "Resources/Phosphor-Fill.ttf") as CFURL
    let descriptor = (CTFontManagerCreateFontDescriptorsFromURL(file) as! [CTFontDescriptor])[0]
    return CTFontCreateWithFontDescriptor(descriptor, 1000, nil)
}()

/// A filled Phosphor icon, scaled to a width and centred on a point.
func phosphor(_ code: UniChar, width: CGFloat, at center: CGPoint, flipped: Bool = false) -> CGPath {
    var code = code, glyph = CGGlyph()
    CTFontGetGlyphsForCharacters(font, &code, &glyph, 1)
    let path = CTFontCreatePathForGlyph(font, glyph, nil)!, box = path.boundingBoxOfPath, k = width / box.width
    var t = CGAffineTransform(translationX: center.x, y: center.y).scaledBy(x: flipped ? -k : k, y: k).translatedBy(x: -box.midX, y: -box.midY)
    return path.copy(using: &t)!
}
let chatCircle: UniChar = 0xe168, arrowFatRight: UniChar = 0xe52c

func draw(_ pixels: Int) -> Data {
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    c.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil))
    c.clip()
    c.drawLinearGradient(gradient(0x2A3A45, 0x10181D), start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // The old Mac's bubble, left behind.
    c.addPath(phosphor(chatCircle, width: 350, at: CGPoint(x: 366, y: 636)))
    c.setFillColor(color(0x4F6675)); c.fillPath()

    // The new Mac's bubble, in front, with a dark edge so the two read apart when small.
    let new = phosphor(chatCircle, width: 480, at: CGPoint(x: 588, y: 466), flipped: true)
    c.addPath(new); c.setStrokeColor(color(0x18232A)); c.setLineWidth(48); c.setLineJoin(.round); c.strokePath()
    c.saveGState()
    c.addPath(new); c.clip()
    c.drawLinearGradient(gradient(0x62B8F5, 0x2C7FE0), start: CGPoint(x: 588, y: 706), end: CGPoint(x: 588, y: 226), options: [])
    c.restoreGState()

    // The move.
    c.addPath(phosphor(arrowFatRight, width: 236, at: CGPoint(x: 594, y: 468)))
    c.setFillColor(color(0xFFFFFF)); c.fillPath()
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

let set = NSTemporaryDirectory() + "BBMoveIcon.iconset"
try FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: URL(fileURLWithPath: "\(set)/icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: URL(fileURLWithPath: "\(set)/icon_\(size)x\(size)@2x.png"))
}
try draw(256).write(to: URL(fileURLWithPath: "docs/images/icon.png"))
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
try FileManager.default.removeItem(atPath: set)
exit(tool.terminationStatus)

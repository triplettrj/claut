// Draws the app icon: a watch whose face is a note with a reply on it.
// Run from the repo root: swift scripts/make-icon.swift
import AppKit

let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ r: Double, _ g: Double, _ b: Double) -> CGColor {
    CGColor(colorSpace: space, components: [r / 255, g / 255, b / 255, 1])!
}
func rounded(_ rect: CGRect, _ radius: CGFloat, _ fill: CGColor) {
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.setFillColor(fill)
    ctx.fillPath()
}
let green = color(31, 95, 74), strap = color(127, 209, 174), paper = color(247, 244, 234)
ctx.setFillColor(green)
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
rounded(CGRect(x: 372, y: 96, width: 280, height: 832), 72, strap)
rounded(CGRect(x: 232, y: 232, width: 560, height: 560), 156, paper)
rounded(CGRect(x: 336, y: 588, width: 220, height: 60), 30, strap)
rounded(CGRect(x: 336, y: 482, width: 352, height: 60), 30, green)
rounded(CGRect(x: 336, y: 376, width: 272, height: 60), 30, green)

let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
for target in ["Claut", "ClautWatch"] {
    try! png.write(to: URL(fileURLWithPath: "\(target)/Assets.xcassets/AppIcon.appiconset/icon.png"))
}

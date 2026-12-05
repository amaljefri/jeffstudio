// Renders the JeffStudio app icon (white J on a red rounded square) to a 1024px PNG.
// Usage: swift Tools/make-icon.swift out.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

// macOS icon grid: 824px rounded square centered in 1024
let inset: CGFloat = 100
let rect = CGRect(x: inset, y: inset, width: CGFloat(size) - inset * 2, height: CGFloat(size) - inset * 2)
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: CGColor(gray: 0, alpha: 0.3))
ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil))
ctx.setFillColor(CGColor(srgbRed: 232 / 255, green: 0, blue: 40 / 255, alpha: 1))
ctx.fillPath()
ctx.setShadow(offset: .zero, blur: 0, color: nil)

func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
let p = CGMutablePath()
p.move(to: pt(498, 197))
p.addLine(to: pt(792, 197))
p.addCurve(to: pt(808, 218), control1: pt(804, 197), control2: pt(811, 206))
p.addLine(to: pt(727, 603))
p.addCurve(to: pt(420, 835), control1: pt(697, 741), control2: pt(575, 835))
p.addCurve(to: pt(223, 668), control1: pt(294, 835), control2: pt(223, 771))
p.addCurve(to: pt(229, 613), control1: pt(223, 649), control2: pt(225, 630))
p.addCurve(to: pt(255, 592), control1: pt(233, 601), control2: pt(242, 592))
p.addLine(to: pt(422, 592))
p.addCurve(to: pt(439, 611), control1: pt(434, 592), control2: pt(441, 600))
p.addCurve(to: pt(465, 650), control1: pt(435, 638), control2: pt(439, 650))
p.addCurve(to: pt(508, 604), control1: pt(488, 650), control2: pt(501, 636))
p.addLine(to: pt(553, 390))
p.addLine(to: pt(457, 390))
p.addCurve(to: pt(441, 369), control1: pt(446, 390), control2: pt(439, 381))
p.addLine(to: pt(473, 217))
p.addCurve(to: pt(498, 197), control1: pt(476, 206), control2: pt(486, 197))
p.closeSubpath()

// J path is in SVG coordinates (y down): flip, scale to ~60% of the square, center.
let b = CGRect(x: 223, y: 197, width: 588, height: 638)
let target = rect.height * 0.6
let s = target / b.height
var t = CGAffineTransform.identity
t = t.translatedBy(x: rect.midX, y: rect.midY)
t = t.scaledBy(x: s, y: -s)
t = t.translatedBy(x: -b.midX, y: -b.midY)
ctx.addPath(p.copy(using: &t)!)
ctx.setFillColor(CGColor(gray: 1, alpha: 1))
ctx.fillPath()

let img = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, img, nil)
CGImageDestinationFinalize(dest)
print("wrote \(out)")

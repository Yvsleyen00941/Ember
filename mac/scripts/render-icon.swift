// Renders Ember's icon: the family's pastel squircle, with a white window that has the heat standing in it.
// swift scripts/render-icon.swift <AppIcon.appiconset> [big.png]
import AppKit
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: rgb, components: [CGFloat((hex >> 16) & 255) / 255, CGFloat((hex >> 8) & 255) / 255, CGFloat(hex & 255) / 255, a])! }
func gradient(_ c: [CGColor]) -> CGGradient { CGGradient(colorsSpace: rgb, colors: c as CFArray, locations: nil)! }
func rounded(_ r: CGRect, _ k: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: k, cornerHeight: k, transform: nil) }
let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let body = CGRect(x: 100, y: 100, width: 824, height: 824), squircle = rounded(body, 185)
ctx.saveGState(); ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: color(0x0B0D13, 0.3))
ctx.addPath(squircle); ctx.setFillColor(color(0xF6E9E4)); ctx.fillPath(); ctx.restoreGState()
ctx.saveGState(); ctx.addPath(squircle); ctx.clip()
ctx.drawLinearGradient(gradient([color(0xCBD8F7), color(0xECE6F2), color(0xFCD9C4)]), start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])
ctx.drawRadialGradient(gradient([color(0xFFFFFF, 0.6), color(0xFFFFFF, 0)]), startCenter: CGPoint(x: 400, y: 900), startRadius: 0, endCenter: CGPoint(x: 400, y: 900), endRadius: 560, options: [])
var seed: UInt32 = 0x9E3779B9
func next() -> CGFloat { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; return CGFloat(seed % 10_000) / 10_000 }
for _ in 0..<60_000 { ctx.setFillColor(color(0xFFFFFF, next() * 0.3)); ctx.fill(CGRect(x: 100 + next() * 824, y: 100 + next() * 824, width: 1.6, height: 1.6)) }

let win = CGRect(x: 212, y: 262, width: 600, height: 500)
// its warmth falls on the wall behind it
ctx.saveGState(); ctx.setShadow(offset: CGSize(width: 0, height: -26), blur: 70, color: color(0xE8623C, 0.55)); ctx.addPath(rounded(win.insetBy(dx: 14, dy: 14), 70)); ctx.setFillColor(color(0xFFFFFF)); ctx.fillPath(); ctx.restoreGState()
ctx.saveGState(); ctx.addPath(rounded(win, 78)); ctx.clip()
ctx.setFillColor(color(0xFFFFFF)); ctx.fill(win)
for (i, c) in [0xD9DDE8, 0xD9DDE8, 0xD9DDE8].enumerated() { ctx.setFillColor(color(UInt32(c))); ctx.fillEllipse(in: CGRect(x: win.minX + 50 + CGFloat(i) * 48, y: win.maxY - 82, width: 32, height: 32)) }
let sheets: [(CGFloat, CGFloat, CGFloat, UInt32, UInt32)] = [(318, 30, 0.3, 0xE0504A, 0xF08C84), (246, 28, 2.6, 0xF56A3E, 0xF9966F), (166, 24, 4.4, 0xFF9A5A, 0xFFB683), (92, 18, 1.2, 0xFFC890, 0xFFDDB6)]
for (h, amp, phase, top, low) in sheets {
    func y(_ x: CGFloat) -> CGFloat { win.minY + h + sin((x - win.minX) / win.width * .pi * 1.7 + phase) * amp }
    let crest = CGMutablePath(); crest.move(to: CGPoint(x: win.minX - 4, y: y(win.minX - 4)))
    for i in 1...80 { let x = win.minX - 4 + (win.width + 8) * CGFloat(i) / 80; crest.addLine(to: CGPoint(x: x, y: y(x))) }
    let p = crest.mutableCopy()!; p.addLine(to: CGPoint(x: win.maxX + 4, y: win.minY - 4)); p.addLine(to: CGPoint(x: win.minX - 4, y: win.minY - 4)); p.closeSubpath()
    ctx.saveGState(); ctx.setShadow(offset: CGSize(width: 0, height: 8), blur: 22, color: color(0x8A2A1C, 0.22)); ctx.addPath(p); ctx.setFillColor(color(low)); ctx.fillPath(); ctx.restoreGState()
    ctx.saveGState(); ctx.addPath(p); ctx.clip(); ctx.drawLinearGradient(gradient([color(top), color(low)]), start: CGPoint(x: 0, y: win.minY + h + amp), end: CGPoint(x: 0, y: win.minY + h - 130), options: [.drawsAfterEndLocation]); ctx.restoreGState()
    ctx.addPath(crest); ctx.setStrokeColor(color(0xFFF6EC, 0.75)); ctx.setLineWidth(5); ctx.strokePath()
}
ctx.restoreGState(); ctx.restoreGState()
ctx.addPath(rounded(body.insetBy(dx: 1, dy: 1), 184)); ctx.setStrokeColor(color(0xFFFFFF, 0.55)); ctx.setLineWidth(2); ctx.strokePath()
let image = ctx.makeImage()!, out = URL(fileURLWithPath: CommandLine.arguments[1])
func png(_ px: Int) -> Data {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high; c.draw(image, in: CGRect(x: 0, y: 0, width: px, height: px)); return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}
var list: [String] = []
for (pt, k) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let n = "icon_\(pt)x\(pt)@\(k)x.png"; try! png(pt * k).write(to: out.appendingPathComponent(n))
    list.append("{\"idiom\":\"mac\",\"size\":\"\(pt)x\(pt)\",\"scale\":\"\(k)x\",\"filename\":\"\(n)\"}")
}
try! "{\"images\":[\(list.joined(separator: ","))],\"info\":{\"author\":\"xcode\",\"version\":1}}".write(to: out.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
if CommandLine.arguments.count > 2 { try! png(1024).write(to: URL(fileURLWithPath: CommandLine.arguments[2])) }

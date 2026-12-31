import AppKit
import Metal
import SwiftUI

/// Dev: makes the pictures and the film for the website, with Ember's own light and card on a made-up desktop.
/// Ember --shots <folder with light.png, dark.png, empty.png, browser.png> <output folder> [film]
enum Shots {
    static var clock: Double?          // freezes the flames at a moment, so a film runs evenly
    static let size = CGSize(width: 1280, height: 800), window = CGRect(x: 150, y: 62, width: 980, height: 610)
    struct Scene {
        var desk = "light", level = 0.62, memory = false, age: Double? = 1.4, cooling = false
        var card = true, open = false, busy = false, cardAlpha = 1.0, time = 3.0, pointer: CGPoint?, fadeTo: (String, Double)?
    }
    private static var desks: [String: CGImage] = [:], icon = NSImage(), folder = ""
    private static func desk(_ n: String) -> CGImage {
        if desks[n] == nil { desks[n] = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: "\(folder)/\(n).png")))!.cgImage! }
        return desks[n]!
    }
    private static func light(_ s: Scene) -> CGImage? {
        guard let age = s.age, age < Fire.length else { return nil }
        let W = Int(size.width * 2), H = Int(size.height * 2), pt = Painter.shared, e = Fire.swell(age)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
        d.usage = [.renderTarget]; d.storageMode = .shared
        let tex = pt.device.makeTexture(descriptor: d)!, cb = pt.queue.makeCommandBuffer()!
        var p = Params(); p.scale = 2; p.rect = [Float(window.minX), Float(window.minY), Float(window.width), Float(window.height)]; p.size = [Float(size.width), Float(size.height)]; p.radius = 14
        p.heat = Float(max(0.35, s.level)); p.lift = Float(Fire.height(window.height, s.level) * e); p.fade = Float(min(1, e * 1.6)); p.kind = s.memory ? 1 : 0
        p.cool = s.cooling ? Float(min(1, max(0, age - 0.35))) : 0; p.time = 5 + Float(age * 2.2); p.seed = 3
        pt.draw(p, into: tex, cb); cb.commit(); cb.waitUntilCompleted()
        var px = [UInt8](repeating: 0, count: W * H * 4)
        tex.getBytes(&px, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
        return CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!.makeImage()
    }
    @MainActor private static func view<V: View>(_ v: V, dark: Bool, exact: CGSize? = nil) -> (CGImage, CGSize) {
        let host = NSHostingView(rootView: v); host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let win = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false); win.isReleasedWhenClosed = false; win.isOpaque = false; win.backgroundColor = .clear
        win.contentView = host; win.setContentSize(exact ?? host.fittingSize); host.layoutSubtreeIfNeeded()
        let z = host.bounds.size, rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(z.width * 2), pixelsHigh: Int(z.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = z; host.cacheDisplay(in: host.bounds, to: rep)
        return (rep.cgImage!, z)
    }
    @MainActor static func paint(_ s: Scene, _ out: String) {
        let W = Int(size.width * 2), H = Int(size.height * 2)
        let g = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let all = CGRect(x: 0, y: 0, width: W, height: H); g.interpolationQuality = .high
        g.draw(desk(s.desk), in: all)
        if let (n, a) = s.fadeTo { g.setAlpha(a); g.draw(desk(n), in: all); g.setAlpha(1 - a) }
        if let l = light(s) { g.draw(l, in: all) }
        g.setAlpha(1)
        if s.card, s.cardAlpha > 0 {
            clock = s.time
            let m = CardModel(); m.name = "Browser"; m.icon = icon; m.heat = s.level; m.forMemory = s.memory; m.open = s.open; m.busy = s.busy
            (m.number, m.unit) = s.memory ? ("6.2", "GB") : ("7.8", "W")
            m.title = s.busy ? (s.memory ? "Making room" : "Cooling down") : s.memory ? "Filling your memory" : "Running hot"
            m.text = s.busy ? "Asking it to quit." : Words.text(HotApp(key: "", name: "Browser", cores: 5, busySince: Date(timeIntervalSinceNow: -360), memory: 6.2 * 1_073_741_824, heavy: s.memory), ncpu: 11, thermal: .nominal, ram: 16 * 1_073_741_824)
            let (c, z) = view(CardView(m: m), dark: s.desk == "dark")
            g.setAlpha(s.cardAlpha); g.draw(c, in: CGRect(x: (window.midX - z.width / 2) * 2, y: (size.height - window.maxY - 21 - 32) * 2, width: z.width * 2, height: z.height * 2)); g.setAlpha(1)
        }
        if let p = s.pointer {
            let a = NSCursor.arrow.image, k = 2.6
            NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: false)
            a.draw(in: CGRect(x: p.x * 2 - 4 * k, y: CGFloat(H) - p.y * 2 - (a.size.height - 4) * k, width: a.size.width * k, height: a.size.height * k))
        }
        try! NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: out.hasSuffix("jpg") ? .jpeg : .png, properties: [.compressionFactor: 0.95])!.write(to: URL(fileURLWithPath: out))
    }
    @MainActor static func run(_ a: [String]) {
        _ = NSApplication.shared; folder = a[0]; icon = NSImage(contentsOfFile: "\(folder)/browser.png")!; let out = a[1]
        if a.contains("film") { film(out); return }
        paint(Scene(), "\(out)/heat.png")
        paint(Scene(memory: true), "\(out)/memory.png")
        paint(Scene(age: nil, open: true), "\(out)/card.png")
        paint(Scene(memory: true, age: nil, open: true), "\(out)/card-memory.png")
        paint(Scene(age: 1.0, cooling: true, busy: true), "\(out)/cooling.png")
        paint(Scene(desk: "dark", memory: true), "\(out)/dark.png")
        for d in [false, true] {
            let w = WelcomeWindow().window, v = w.contentView!; w.appearance = NSAppearance(named: d ? .darkAqua : .aqua); v.layoutSubtreeIfNeeded()
            let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: rep); print("welcome", w.frame.size, v.bounds.size)
            try! NSBitmapImageRep(cgImage: rep.cgImage!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/welcome\(d ? "-dark" : "").png"))
        }
    }
    /// Thirteen seconds: a calm desktop, the light and the label, a look at the card, and quitting.
    @MainActor private static func film(_ out: String) {
        func ease(_ x: Double) -> Double { let c = min(1, max(0, x)); return c * c * (3 - 2 * c) }
        func mix(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        let away = CGPoint(x: 900, y: 420), pill = CGPoint(x: 660, y: 676), quit = CGPoint(x: 590, y: 662)
        for i in 0..<(13 * 30) {
            autoreleasepool {
                let t = Double(i) / 30
                var s = Scene(); s.memory = true; s.time = t; s.age = t > 1 ? t - 1 : nil
                s.cardAlpha = ease((t - 1) / 0.35)
                s.pointer = mix(mix(away, pill, ease((t - 4.4) / 0.9)), quit, ease((t - 6.6) / 0.8))
                s.open = t > 5.5 && t < 7.8; s.busy = t >= 7.8
                if t >= 7.8 { s.cooling = true; s.age = t - 7.8; s.fadeTo = ("empty", ease((t - 10.2) / 0.25)); s.cardAlpha = 1 - ease((t - 10.4) / 0.3) }
                paint(s, String(format: "%@/f%04d.jpg", out, i))
            }
        }
    }
}

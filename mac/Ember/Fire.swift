import AppKit
import Metal
import QuartzCore

struct Params {
    var rect = SIMD4<Float>(), size = SIMD2<Float>()
    var time: Float = 0, heat: Float = 0, cool: Float = 0, seed: Float = 0, radius: Float = 16, fade: Float = 1, scale: Float = 1, lift: Float = 1, kind: Float = 0
}

/// Compiled once, the first time something gets hot.
final class Painter {
    static let shared = Painter()
    let device = MTLCreateSystemDefaultDevice()!
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState
    private init() {
        queue = device.makeCommandQueue()!
        let lib = try! device.makeLibrary(source: shaderSource, options: nil)
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "vs"); d.fragmentFunction = lib.makeFunction(name: "fs")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try! device.makeRenderPipelineState(descriptor: d)
    }
    func draw(_ params: Params, into tex: MTLTexture, _ cb: MTLCommandBuffer) {
        var u = params
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = tex
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        let e = cb.makeRenderCommandEncoder(descriptor: pass)!
        let W = u.size.x, H = u.size.y
        let v: [SIMD2<Float>] = [[0, 0], [W, 0], [0, H], [W, 0], [W, H], [0, H]]
        e.setRenderPipelineState(pipeline)
        e.setVertexBytes(v, length: v.count * MemoryLayout<SIMD2<Float>>.stride, index: 0)
        e.setVertexBytes(&u, length: MemoryLayout<Params>.stride, index: 1)
        e.setFragmentBytes(&u, length: MemoryLayout<Params>.stride, index: 1)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: v.count)
        e.endEncoding()
    }
}

final class GhostPanel: NSPanel {
    init(level: NSWindow.Level = .normal, clicks: Bool = false) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false; isReleasedWhenClosed = false
        ignoresMouseEvents = !clicks; hidesOnDeactivate = false; isFloatingPanel = false; self.level = level
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
    }
    override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
    override var canBecomeKey: Bool { false }
}

/// One short swell along the bottom of one window: up, a breath, and gone. It never stays and never covers your work.
final class Fire: NSObject {
    static let margin: CGFloat = 60
    static let length = 4.4
    /// How high the light comes, in points: a strip, also in a very large window.
    static func height(_ window: CGFloat, _ level: Double) -> CGFloat { min(window * 0.2, 120) * (0.6 + 0.4 * level) }
    let panel = GhostPanel()
    private let layer = CAMetalLayer()
    private var link: CADisplayLink?
    private var last = 0.0, age = 0.0, top: CGFloat = 0
    private var p = Params()
    private let cooling: Bool, level: Double
    var gone = false
    var onDead: (() -> Void)?

    init(level: Double, forMemory: Bool, cooling: Bool) {
        self.level = level; self.cooling = cooling
        super.init()
        let v = NSView(); v.wantsLayer = true
        layer.device = Painter.shared.device; layer.pixelFormat = .bgra8Unorm; layer.isOpaque = false
        layer.framebufferOnly = true; layer.maximumDrawableCount = 2
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        v.layer = layer; panel.contentView = v
        p.seed = .random(in: 0..<50); p.kind = forMemory ? 1 : 0; p.heat = Float(max(0.35, level)); p.lift = 0
        let l = v.displayLink(target: self, selector: #selector(step))
        l.add(to: .main, forMode: .common)
        link = l
    }

    /// `r`: the window in global top-left coordinates. The panel covers only its lowest part.
    func place(_ r: CGRect) {
        let strip = min(r.height, 260), m = Self.margin
        let a = Geometry.flip(CGRect(x: r.minX - m, y: r.maxY - strip, width: r.width + 2 * m, height: strip + m))
        guard panel.frame != a || top != r.height else { return }
        let resized = panel.frame.size != a.size || top != r.height
        panel.setFrame(a, display: false); top = r.height
        guard resized else { return }
        p.rect = [Float(m), Float(strip - r.height), Float(r.width), Float(r.height)]
        p.size = [Float(a.width), Float(a.height)]
        p.scale = Float(panel.screen?.backingScaleFactor ?? 2)
        layer.contentsScale = CGFloat(p.scale)
        layer.drawableSize = CGSize(width: a.width * CGFloat(p.scale), height: a.height * CGFloat(p.scale))
    }

    /// 0 … 1 … 0 over the length of the swell.
    static func swell(_ t: Double) -> Double {
        func s(_ x: Double) -> Double { let c = min(1, max(0, x)); return c * c * (3 - 2 * c) }
        return s(t / 0.8) * (1 - s((t - 2.4) / 2.0))
    }
    @objc private func step(_ l: CADisplayLink) {
        let s = last == 0 ? 1.0 / 60 : min(0.1, l.timestamp - last); last = l.timestamp
        age += s; p.time += Float(s * 2.2)
        let e = Self.swell(age)
        p.lift = Float(Self.height(top, level) * e)
        p.cool = cooling ? Float(min(1, max(0, (age - 0.35) / 1.0))) : 0
        p.fade = gone ? max(0, p.fade - Float(s / 0.2)) : Float(min(1, e * 1.6))
        if age >= Self.length || p.fade <= 0 && age > 0.3 { die(); return }
        if p.size.x > 0, let d = layer.nextDrawable(), let cb = Painter.shared.queue.makeCommandBuffer() {
            Painter.shared.draw(p, into: d.texture, cb)
            cb.present(d); cb.commit()
        }
    }
    func die() { link?.invalidate(); link = nil; panel.orderOut(nil); onDead?() }
}

enum Geometry {
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }
    /// Between CoreGraphics (origin top left) and AppKit (origin bottom left); the same both ways.
    static func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height) }
}

/// Ember's mark: a window with heat standing in it. In the menu bar the level is the real one.
enum Mark {
    static func image(_ heat: Double) -> NSImage {
        let img = NSImage(size: NSSize(width: 19, height: 16), flipped: false) { _ in
            let r = NSRect(x: 1.25, y: 1.25, width: 16.5, height: 13.5), frame = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
            frame.lineWidth = 1.4; NSColor.black.setStroke(); frame.stroke()
            NSBezierPath(roundedRect: r.insetBy(dx: 2, dy: 2), xRadius: 2.2, yRadius: 2.2).addClip()
            let y = 4.6 + 6.5 * heat, w = NSBezierPath()
            w.move(to: NSPoint(x: 0, y: 0)); w.line(to: NSPoint(x: 0, y: y))
            w.curve(to: NSPoint(x: 19, y: y), controlPoint1: NSPoint(x: 7, y: y + 3.6), controlPoint2: NSPoint(x: 12, y: y - 3.6))
            w.line(to: NSPoint(x: 19, y: 0)); w.close(); NSColor.black.setFill(); w.fill()
            return true
        }
        img.isTemplate = true
        return img
    }
}

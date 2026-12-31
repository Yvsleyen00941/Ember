import AppKit
import SwiftUI

final class CardModel: ObservableObject {
    @Published var name = ""
    @Published var title = ""
    @Published var text = ""
    @Published var icon = NSImage()
    @Published var heat = 0.0
    @Published var number = ""
    @Published var unit = "W"
    @Published var forMemory = false
    @Published var open = false
    @Published var busy = false
    var quit: () -> Void = {}, leave: () -> Void = {}
}

struct CardView: View {
    @ObservedObject var m: CardModel
    @Environment(\.colorScheme) private var scheme
    private var dark: Bool { scheme == .dark }
    private var paper: Color { dark ? Color(red: 0.125, green: 0.118, blue: 0.122) : Color(red: 0.992, green: 0.984, blue: 0.976) }
    private var ink: Color { dark ? Color(red: 0.97, green: 0.95, blue: 0.93) : Color(red: 0.11, green: 0.11, blue: 0.12) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: m.open ? 24 : 21, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Button { m.open.toggle() } label: { header }.buttonStyle(.plain)
            if m.open { details }
        }
        .foregroundStyle(ink)
        .frame(width: m.open ? 316 : nil, alignment: .leading)
        .background(shape.fill(paper).shadow(color: Color(red: 0.25, green: 0.08, blue: 0.04).opacity(dark ? 0.5 : 0.22), radius: 12, y: 6).shadow(color: .black.opacity(0.1), radius: 1.5, y: 0.5))
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.16 : 0.9), .white.opacity(dark ? 0.05 : 0.3)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .padding(EdgeInsets(top: 22, leading: 28, bottom: 32, trailing: 28))
        .fixedSize()
    }

    private var header: some View {
        HStack(spacing: m.open ? 13 : 10) {
            BurningIcon(icon: m.icon, size: m.open ? 38 : 26, violet: m.forMemory, out: m.busy)
            VStack(alignment: .leading, spacing: 1) {
                Text(m.name).font(.system(size: m.open ? 16 : 13, weight: .semibold))
                if m.open { Text(m.title).font(.system(size: 12.5)).opacity(0.6) }
            }
            if m.open { Spacer(minLength: 0) }
            if !m.busy {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(m.number).font(.system(size: m.open ? 24 : 13, weight: m.open ? .medium : .regular)).monospacedDigit()
                    Text(m.unit).font(.system(size: m.open ? 13 : 12)).opacity(0.55)
                }.opacity(m.open ? 1 : 0.75)
            } else if !m.open { Text(m.title).font(.system(size: 13)).opacity(0.6) }
        }
        .padding(m.open ? EdgeInsets(top: 20, leading: 18, bottom: 14, trailing: 18) : EdgeInsets(top: 9, leading: 14, bottom: 7, trailing: 16))
        .contentShape(Rectangle())
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 14) {
            Gauge(value: m.busy ? 0.06 : m.heat, cold: m.busy, violet: m.forMemory).frame(height: 26).accessibilityHidden(true)
            Text(m.text).font(.system(size: 13)).lineSpacing(2.5).opacity(0.72).fixedSize(horizontal: false, vertical: true)
            if !m.busy {
                HStack(spacing: 8) {
                    Button { m.quit() } label: {
                        Text("Quit \(m.name)").lineLimit(1).font(.system(size: 13, weight: .medium)).foregroundStyle(paper)
                            .frame(maxWidth: .infinity).frame(height: 36).background(Capsule().fill(ink)).contentShape(Capsule())
                    }
                    Button { m.leave() } label: {
                        Text("Not now").font(.system(size: 13, weight: .medium)).padding(.horizontal, 18).frame(height: 36)
                            .background(Capsule().fill(ink.opacity(0.08))).contentShape(Capsule())
                    }.help("Leave \(m.name) alone for an hour")
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 16)
    }
}

/// The app's own icon, alight: drops of light rise from behind it and melt together into one soft flame.
private struct BurningIcon: View {
    var icon: NSImage, size: CGFloat, violet: Bool, out: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Image(nsImage: icon).resizable().interpolation(.high).frame(width: size, height: size)
            .background(alignment: .bottom) {
                TimelineView(.animation(minimumInterval: 1.0 / 24, paused: still || out)) { t in
                    Canvas { g, s in Self.draw(g, s, size, (Shots.clock ?? t.date.timeIntervalSinceReferenceDate).truncatingRemainder(dividingBy: 10_000), violet) }
                }
                .frame(width: size * 1.8, height: size * 1.9)
                .scaleEffect(out ? 0.5 : 1, anchor: UnitPoint(x: 0.5, y: 0.75)).opacity(out ? 0 : 1).animation(.easeIn(duration: 0.8), value: out)
                .allowsHitTesting(false).accessibilityHidden(true)
            }
    }
    private static func draw(_ g: GraphicsContext, _ s: CGSize, _ size: Double, _ t: Double, _ violet: Bool) {
        let hot: [Color] = [Color(red: 0.95, green: 0.36, blue: 0.27), Color(red: 1, green: 0.58, blue: 0.30), Color(red: 1, green: 0.84, blue: 0.56)]
        let full: [Color] = [Color(red: 0.46, green: 0.32, blue: 0.84), Color(red: 0.63, green: 0.49, blue: 0.97), Color(red: 0.87, green: 0.79, blue: 1)]
        let foot = s.height - size * 0.42, n = 15
        func drops(_ g: inout GraphicsContext, _ k: Double) {
            for i in 0..<n {
                let side = Double(i) / Double(n - 1) * 2 - 1                                   // -1 left … 1 right
                let life = (t * (0.62 + 0.13 * sin(Double(i) * 2.4)) + Double(i) * 0.618).truncatingRemainder(dividingBy: 1)
                let tall = size * (1.28 - 0.62 * side * side) * k
                let x = s.width / 2 + size * (0.40 * side * (1 - 0.45 * life) + 0.055 * sin(t * 3.2 + Double(i) + life * 4) * life)
                let r = size * 0.215 * pow(1 - life, 0.75) * (0.65 + 0.35 * k)
                g.fill(Path(ellipseIn: CGRect(x: x - r, y: foot - life * tall - r * 1.25, width: r * 2, height: r * 2.5)), with: .color(.white))
            }
        }
        let colors = violet ? full : hot
        var glow = g; glow.addFilter(.blur(radius: size * 0.16)); glow.opacity = 0.4   // light it throws around
        glow.drawLayer { l in l.addFilter(.alphaThreshold(min: 0.3, color: colors[1])); l.addFilter(.blur(radius: size * 0.07)); l.drawLayer { drops(&$0, 0.9) } }
        for (i, k) in [1.0, 0.80, 0.60].enumerated() {
            var c = g
            c.addFilter(.alphaThreshold(min: 0.45, color: colors[i])); c.addFilter(.blur(radius: size * 0.06))
            c.drawLayer { drops(&$0, k) }
        }
    }
}

/// The same heat, lying down: how far it fills is how hot the app is.
private struct Gauge: View {
    var value: Double, cold: Bool, violet: Bool
    var body: some View {
        GeometryReader { g in
            let w = max(26, g.size.width * value)
            let colors = cold ? [Color(red: 0.36, green: 0.48, blue: 0.86), Color(red: 0.84, green: 0.89, blue: 1)]
                : violet ? [Color(red: 0.42, green: 0.29, blue: 0.76), Color(red: 0.58, green: 0.43, blue: 0.92), Color(red: 0.80, green: 0.69, blue: 1)]
                : [Color(red: 0.86, green: 0.29, blue: 0.28), Color(red: 0.97, green: 0.47, blue: 0.29), Color(red: 1, green: 0.74, blue: 0.52)]
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.07))
                Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)).frame(width: w)
                    .overlay(alignment: .trailing) { Circle().fill(.white).shadow(color: .black.opacity(0.18), radius: 2, y: 1).frame(width: 20, height: 20).padding(3) }
                    .animation(.smooth(duration: 1.2), value: value)
            }
        }
    }
}
/// The first click counts, even though Ember is never the active app.
final class CardHost: NSHostingView<CardView> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }

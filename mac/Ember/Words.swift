import Foundation

/// Plain language for what was measured. Never claims more than the numbers say.
enum Words {
    static func duration(_ s: Double) -> String {
        let m = Int((s / 60).rounded())
        if m < 1 { return "for less than a minute" }
        if m == 1 { return "for a minute" }
        return m < 90 ? "for \(m) minutes" : "for \(Int((Double(m) / 60).rounded())) hours"
    }
    static func share(_ s: Double) -> String {
        switch s {
        case 0.85...: return "nearly all of your processor"
        case 0.6...: return "most of your processor"
        case 0.42...: return "about half of your processor"
        case 0.28...: return "about a third of your processor"
        case 0.2...: return "about a quarter of your processor"
        default: return "\(max(1, Int((s * 100).rounded())))% of your processor"
        }
    }
    static func size(_ bytes: Double) -> (String, String) {   // in the same units as Activity Monitor
        let gb = bytes / 1_073_741_824
        return gb >= 1 ? (String(format: "%.1f", gb), "GB") : (String(format: "%.0f", bytes / 1_048_576), "MB")
    }
    static func text(_ a: HotApp, ncpu: Double, thermal: ProcessInfo.ThermalState, ram: Double = 1) -> String {
        let (n, unit) = size(a.memory)
        if a.forMemory {
            return "Your Mac is short of memory and this app holds the most: \(n) of \(size(ram).0.replacingOccurrences(of: ".0", with: "")) GB. Closing windows in it, or quitting it, makes room."
        }
        var t = "It has been using \(share(a.cores / ncpu)) \(duration(-(a.busySince?.timeIntervalSinceNow ?? 0)))."
        if !a.top.isEmpty, !a.top.hasPrefix(a.name), a.topShare > 0.6 { t += " Most of that is “\(a.top)”." }
        switch thermal {
        case .nominal: t += " If your Mac gets warm, this is the likely reason."
        default: t += " macOS says your Mac is running warm, and this is the likely reason."
        }
        if a.heavy { t += " It also holds \(n) \(unit) of memory, while your Mac is short of it." }
        return t
    }
}

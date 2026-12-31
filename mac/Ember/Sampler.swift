import Foundation

struct HotApp {
    let key: String            // path of the .app
    let name: String
    var heat = 0.0             // 0 cool … 1 blazing, follows slowly
    var hot = false
    var cores = 0.0
    var watts = 0.0
    var top = ""               // busiest process inside the app
    var topShare = 0.0
    var busySince: Date?
    var memory = 0.0           // bytes, the same number Activity Monitor adds up
    var heavy = false          // the biggest app while the Mac is short of memory
    var weight = 0.0           // 0 … 1, its share of the memory, follows slowly
    /// Heat wins when an app is both: that is what you feel.
    var forMemory: Bool { heavy && !hot }
    var level: Double { forMemory ? weight : heat }
}

/// Turns raw counters into "which app is making this Mac hot, and since when".
final class Sampler {
    // CPU power (watts) at which an app starts to count, and at which it is blazing.
    static let cold = 1.5, blazing = 12.0
    static let on = 0.12, off = 0.05

    private struct Known { var usage: Procs.Usage; var key: String?; var name: String; var looks = 0 }
    private var last: [pid_t: Known] = [:]
    private var lastTime = 0.0
    private var lastHost: (busy: Double, total: Double)?
    private(set) var apps: [String: HotApp] = [:]
    private(set) var busyCores = 0.0
    private(set) var systemCores = 0.0
    // Memory. Full is normal on a Mac, so an app only counts while macOS itself says it is short.
    var ram = Double(ProcessInfo.processInfo.physicalMemory)
    var minimum: Double { max(1e9, ram * 0.08) }
    var pressure: () -> Int = Procs.pressure
    var quittable: () -> Set<String> = { [] }
    private(set) var short = false
    private var shortFor = 0.0, calmFor = 0.0
    /// After something quits, macOS needs a moment to recover. Don't point at the next app meanwhile.
    func recover() { short = false; shortFor = -30 }
    var patience = (on: 10.0, off: 30.0)
    let ncpu = Double(ProcessInfo.processInfo.activeProcessorCount)
    /// Seconds the heat needs to follow. Slow to rise, so merely opening an app never sets it on fire.
    var rise = 90.0, fall = 12.0
    var excluded: Set<String> = []

    // Where the numbers come from; the tests put their own Mac here.
    var read: () -> [pid_t: Procs.Usage] = Procs.all
    var identify: (pid_t) -> (key: String?, name: String) = Procs.identify
    var clock: () -> Double = { ProcessInfo.processInfo.systemUptime }

    func key(of pid: pid_t) -> String? { last[pid]?.key ?? identify(pid).key }

    private func host() -> (busy: Double, total: Double) {
        var info = host_cpu_load_info(), n = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let port = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, port) }
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics(port, HOST_CPU_LOAD_INFO, $0, &n) } }
        let t = info.cpu_ticks
        let busy = Double(t.0) + Double(t.1) + Double(t.3)
        return (busy, busy + Double(t.2))
    }

    func tick() {
        let now = clock(), dt = now - lastTime, first = lastTime == 0
        lastTime = now
        let h = host()
        if let p = lastHost, h.total > p.total { busyCores = (h.busy - p.busy) / (h.total - p.total) * ncpu }
        lastHost = h

        var fresh: [pid_t: Known] = [:]
        var seen: [String: (cores: Double, watts: Double, top: String, topCores: Double, memory: Double)] = [:]
        var known = 0.0
        for (pid, u) in read() {
            guard var old = last[pid], old.usage.start == u.start else {
                let who = identify(pid)
                fresh[pid] = Known(usage: u, key: who.key, name: who.name)
                continue
            }
            if old.key == nil, old.looks < 4 {   // caught while starting up, it had no name yet: look again
                let who = identify(pid); old.key = who.key; old.name = who.name; old.looks += 1
            }
            fresh[pid] = Known(usage: u, key: old.key, name: old.name, looks: old.looks)
            let cores = max(0, u.cpuNs - old.usage.cpuNs) / 1e9 / dt, watts = max(0, u.energyNj - old.usage.energyNj) / 1e9 / dt
            known += cores
            guard let key = old.key, !excluded.contains(key) else { continue }
            var a = seen[key] ?? (0, 0, "", 0, 0)
            a.cores += cores; a.watts += watts; a.memory += u.memory
            if cores > a.topCores { a.topCores = cores; a.top = old.name }
            seen[key] = a
        }
        last = fresh
        systemCores = max(0, busyCores - known)
        if first { return }

        if pressure() >= 2 { shortFor += dt; calmFor = 0 } else { calmFor += dt; shortFor = min(0, shortFor + dt) }
        if shortFor >= patience.on { short = true } else if calmFor >= patience.off { short = false }
        // One app at most: the biggest you can quit. It keeps its place unless another is clearly bigger.
        var heaviest: String?
        if short {
            let can = quittable()
            func size(_ k: String) -> Double { (seen[k]?.memory ?? 0) * (apps[k]?.heavy == true ? 1.15 : 1) }
            heaviest = seen.keys.filter { can.contains($0) && seen[$0]!.memory >= minimum }.max { size($0) < size($1) }
        }

        for key in Set(apps.keys).union(seen.keys) {
            let c = seen[key]
            var a = apps[key] ?? HotApp(key: key, name: FileManager.default.displayName(atPath: key).replacingOccurrences(of: ".app", with: ""))
            a.cores = c?.cores ?? 0; a.watts = c?.watts ?? 0
            let target = min(1, max(0, (a.watts - Self.cold) / (Self.blazing - Self.cold)))
            a.heat += (target - a.heat) * (1 - exp(-dt / (target > a.heat ? rise : fall)))
            if let c { a.top = c.top; a.topShare = c.cores > 0 ? c.topCores / c.cores : 0 }
            if target > 0 { if a.busySince == nil { a.busySince = Date(timeIntervalSinceNow: -dt) } } else if a.heat < Self.off { a.busySince = nil }
            if a.heat > Self.on { a.hot = true } else if a.heat < Self.off { a.hot = false }
            a.memory = c?.memory ?? 0
            a.heavy = key == heaviest
            let share = a.heavy ? min(1, 0.25 + a.memory / ram) : 0
            a.weight += (share - a.weight) * (1 - exp(-dt / 8))
            apps[key] = c == nil ? nil : a
        }
    }
    var hot: [HotApp] { apps.values.filter(\.hot).sorted { $0.heat > $1.heat } }
    /// Everything worth showing: hot apps first, then the one that fills the memory.
    var trouble: [HotApp] { hot + apps.values.filter(\.forMemory) }
}

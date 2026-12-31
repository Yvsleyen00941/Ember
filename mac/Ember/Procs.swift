import Darwin
import Foundation

/// CPU time and energy per process, straight from libproc. No permissions needed.
/// Only the current user's processes can be read; everything else ends up under "system".
enum Procs {
    struct Usage { var cpuNs: Double; var energyNj: Double; var memory: Double; var start: UInt64 }

    private static let tickNs: Double = {
        var tb = mach_timebase_info_data_t(); mach_timebase_info(&tb)
        return Double(tb.numer) / Double(tb.denom)
    }()

    static func all() -> [pid_t: Usage] {
        var out: [pid_t: Usage] = [:]
        for p in pids() { if let u = usage(p) { out[p] = u } }
        return out
    }
    static func identify(_ pid: pid_t) -> (key: String?, name: String) {
        let own = path(pid), o = owner(pid)
        return (bundle(o == pid ? own : path(o)) ?? bundle(own), (own as NSString).lastPathComponent)
    }

    static func pids() -> [pid_t] {
        var buf = [pid_t](repeating: 0, count: 8192)
        let n = proc_listallpids(&buf, Int32(buf.count * MemoryLayout<pid_t>.size))
        return buf.prefix(Int(max(0, n))).filter { $0 > 0 }
    }

    static func usage(_ pid: pid_t) -> Usage? {
        var r = rusage_info_v6()
        let ok = withUnsafeMutablePointer(to: &r) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V6, $0) }
        }
        guard ok == 0 else { return nil }
        return Usage(cpuNs: Double(r.ri_user_time + r.ri_system_time) * tickNs, energyNj: Double(r.ri_energy_nj), memory: Double(r.ri_phys_footprint), start: r.ri_proc_start_abstime)
    }

    /// macOS's own verdict on memory: 1 fine, 2 short (Activity Monitor's yellow), 4 critical (red).
    static func pressure() -> Int {
        var v: Int32 = 1, n = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &v, &n, nil, 0) == 0 ? Int(v) : 1
    }

    static func path(_ pid: pid_t) -> String {
        var buf = [UInt8](repeating: 0, count: 4096)
        let n = proc_pidpath(pid, &buf, UInt32(buf.count))
        return n > 0 ? String(decoding: buf.prefix(Int(n)), as: UTF8.self) : ""
    }

    /// The process macOS holds responsible: Safari for its web pages, Terminal for a command running in it.
    private static let responsibleFn: (@convention(c) (pid_t) -> pid_t)? = {
        guard let s = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(s, to: (@convention(c) (pid_t) -> pid_t).self)
    }()
    static func owner(_ pid: pid_t) -> pid_t {
        let p = responsibleFn?(pid) ?? pid
        return p > 0 ? p : pid
    }

    /// The outermost .app bundle in a path.
    static func bundle(_ path: String) -> String? {
        guard let r = path.range(of: ".app/") else { return nil }
        return String(path[..<path.index(before: r.upperBound)])
    }
}

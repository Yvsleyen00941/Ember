import XCTest

/// A pretend Mac: processes with a load, a clock that jumps, and macOS's verdict on memory.
final class SamplerTests: XCTestCase {
    private struct P { var key: String?; var watts = 0.0; var gb = 0.0; var joules = 0.0, cpu = 0.0 }
    private var mac: [pid_t: P] = [:], now = 1000.0, level = 1
    private var s = Sampler()

    override func setUp() {
        mac = [1: P(key: "/Applications/Browser.app"), 2: P(key: "/Applications/Browser.app"), 3: P(key: "/Applications/Notes.app")]
        now = 1000; level = 1; s = Sampler(); s.ram = 18e9
        s.clock = { [unowned self] in now }
        s.pressure = { [unowned self] in level }
        s.quittable = { [unowned self] in Set(mac.values.compactMap(\.key)) }
        s.identify = { [unowned self] in (mac[$0]?.key, "p\($0)") }
        s.read = { [unowned self] in mac.mapValues { Procs.Usage(cpuNs: $0.cpu * 1e9, energyNj: $0.joules * 1e9, memory: $0.gb * 1e9, start: 7) } }
        s.tick()
    }
    private func run(_ seconds: Double, step: Double = 2) {
        var t = 0.0
        while t < seconds { t += step; now += step; for k in mac.keys { mac[k]!.joules += mac[k]!.watts * step; mac[k]!.cpu += mac[k]!.watts / 1.7 * step }; s.tick() }
    }
    private var names: [String] { s.trouble.map(\.name) }

    func testAShortBurstIsNotHeat() { mac[1]!.watts = 9; run(8); mac[1]!.watts = 0; run(60); XCTAssertEqual(names, []) }
    func testLongWorkIsHeatAndCoolsDown() {
        mac[1]!.watts = 9; run(60); XCTAssertEqual(names, ["Browser"]); XCTAssertFalse(s.trouble[0].forMemory)
        mac[1]!.watts = 0; run(60); XCTAssertEqual(names, [])
    }
    func testHelpersCountTogether() { mac[1]!.watts = 3; mac[2]!.watts = 3; run(120); XCTAssertEqual(s.apps["/Applications/Browser.app"]!.watts, 6, accuracy: 0.01); XCTAssertEqual(names, ["Browser"]) }
    func testAFullMemoryAloneIsFine() { mac[1]!.gb = 9; run(120); XCTAssertEqual(names, []) }
    func testShortOfMemoryPointsAtTheBiggest() {
        mac[1]!.gb = 4; mac[2]!.gb = 4; mac[3]!.gb = 2; level = 2
        run(6); XCTAssertEqual(names, [], "macOS may change its mind")
        run(10); XCTAssertEqual(names, ["Browser"]); XCTAssertTrue(s.trouble[0].forMemory)
        level = 1; run(40); XCTAssertEqual(names, [])
    }
    func testNobodyIsBlamedWhenNoAppIsBig() { mac[1]!.gb = 0.5; mac[3]!.gb = 0.6; level = 2; run(30); XCTAssertEqual(names, []) }
    func testAfterAQuitTheNextAppIsLeftAlone() {
        mac[1]!.gb = 8; mac[3]!.gb = 2; level = 2; run(14); XCTAssertEqual(names, ["Browser"])
        mac[1] = nil; mac[2] = nil; s.recover(); run(20); XCTAssertEqual(names, [])
        run(40); XCTAssertEqual(names, ["Notes"], "still short after a while: then it does count")
    }
    func testAnAppCaughtWhileStartingGetsItsNameLater() {
        mac[9] = P(key: nil); run(2); mac[9]!.key = "/Applications/Studio.app"; mac[9]!.watts = 9; run(60)
        XCTAssertEqual(names, ["Studio"]); XCTAssertEqual(s.key(of: 9), "/Applications/Studio.app")
    }
    func testHeatGoesBeforeMemory() { mac[1]!.gb = 8; mac[1]!.watts = 9; level = 2; run(60); XCTAssertEqual(names, ["Browser"]); XCTAssertFalse(s.trouble[0].forMemory) }

    func testWords() {
        XCTAssertEqual(Words.size(4.8 * 1_073_741_824).0, "4.8"); XCTAssertEqual(Words.size(300 * 1_048_576).1, "MB")
        var a = HotApp(key: "", name: "Browser"); a.heavy = true; a.memory = 4.8 * 1_073_741_824
        XCTAssertTrue(Words.text(a, ncpu: 8, thermal: .nominal, ram: 18 * 1_073_741_824).contains("4.8 of 18 GB"))
    }
    func testBundles() {
        XCTAssertEqual(Procs.bundle("/Applications/A.app/Contents/Frameworks/B.app/Contents/MacOS/B"), "/Applications/A.app")
        XCTAssertNil(Procs.bundle("/usr/libexec/xpcproxy"))
    }
}

@testable import LoomDesktop
import LoomCompiler
import XCTest

final class BusyValueBenchTests: XCTestCase {
    private let probe = """
        state pending = true
        state stepPending = true
        state pick = 0
        state volume = 0.5
        VStack {
            StepSlider(value: pick, steps: [["title": "1h", "label": "1 hour"], ["title": "1d", "label": "1 day"]])
                .onChange { pick = newValue }.accessibilityLabel("Duration").busy(stepPending).id("duration")
            Slider(value: $volume).accessibility("Volume", value: "half").id("volume")
            Progress(0.5).onTap { }.accessibilityLabel("Transfer").accessibilityValue("half").id("transfer")
            Progress(0.5).onTap { }.accessibilityLabel("Numeric").id("numeric")
            Button("Send").onTap { }.accessibilityValue("PreLoading").id("send")
        }.busy(pending)
        """
    private let modes = ["idle", "busy", "nested"]

    func testValues() throws {
        let size = CGSize(width: 400, height: 300)
        let screen = try Screen(document: LoomCompiler.compile(probe), title: "", size: size, state: [:], rightToLeft: false)
        screen.frame(size, scale: 1, time: 0)
        for (index, mode) in modes.enumerated() {
            screen.change(0) {
                $0.set("pending", .bool(mode != "idle"))
                $0.set("stepPending", .bool(mode == "nested"))
            }
            screen.frame(size, scale: 1, time: Double(index + 1))
            XCTAssertEqual(screen.accessNodes().count, 5)
            @inline(never) func read() -> Int {
                var count = 0
                for node in screen.accessNodes() {
                    count += node.value.utf8.count
                    if let range = node.range { count += Int(range.value * 100) }
                }
                return count
            }
            let expected = read()
            XCTAssertGreaterThan(expected, 0)
            for _ in 0..<100 { XCTAssertEqual(read(), expected) }
            print("BUSY_CHECK", mode, expected)
            for _ in 0..<10 {
                var sum = 0
                let t = DispatchTime.now().uptimeNanoseconds
                for _ in 0..<1000 { sum += read() }
                let ns = DispatchTime.now().uptimeNanoseconds - t
                XCTAssertEqual(sum, 1000 * expected)
                print("BUSY_NS", mode, Double(ns) / 1000.0)
            }
        }
    }
}

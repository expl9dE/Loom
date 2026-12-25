import AppKit
import XCTest
@testable import LoomCompiler
@testable import LoomCore
@_spi(LoomTools) @testable import LoomUI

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
        let doc = try Document(data: LoomCompiler.compile(probe).encoded())
        let view = LoomView(document: doc, frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer { window.contentView = nil; window.close() }
        view.updateNow()
        let controls = try ["duration", "volume", "transfer", "numeric", "send"].map { id in
            let ax = LoomAccessibilityElement()
            ax.view = view
            ax.element = try XCTUnwrap(view.element(id: id))
            return ax
        }
        for mode in modes {
            view.runtime.set("pending", .bool(mode != "idle"))
            view.runtime.set("stepPending", .bool(mode == "nested"))
            view.updateNow()
            @inline(never) func read() -> Int {
                var count = 0
                for item in controls {
                    let value = item.accessibilityValue()
                    if let text = value as? String { count += text.utf8.count }
                    else if let number = value as? NSNumber { count += Int(number.doubleValue * 100) }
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

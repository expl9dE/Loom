@testable import LoomDesktop
import LoomCompiler
import LoomCore
import XCTest

final class FocusBusyBenchTests: XCTestCase {
    func testFocusedValue() throws {
        let depth = 24
        let child = String(repeating: "VStack { ", count: depth) + #"Slider(value: $volume).accessibility("Volume", value: "half").id("volume")"# + String(repeating: " }", count: depth)
        let source = """
        state waiting = false
        state volume = 0.5
        HStack {
            Text("Row")
            VStack { \(child) }.busy(waiting)
        }.onTap { }
        """
        let size = CGSize(width: 400, height: 300)
        let screen = try Screen(document: LoomCompiler.compile(source), title: "", size: size, state: [:], rightToLeft: false)
        screen.frame(size, scale: 1, time: 0)
        var time: Double = 0
        for focused in [false, true] {
            if focused { for _ in 0..<2 { screen.key("tab", modifiers: 0) } }
            for waiting in [false, true] {
                time += 1
                screen.change(0) { $0.set("waiting", .bool(waiting)) }
                screen.frame(size, scale: 1, time: time)
                let nodes = screen.accessNodes()
                XCTAssertEqual(nodes.count, focused ? 2 : 1)
                let mode = (focused ? "focused" : "unfocused") + (waiting ? "_busy" : "_idle")
                if focused {
                    let slider = try XCTUnwrap(screen.focused)
                    XCTAssertEqual(slider.style.id, "volume")
                    let ancestors = sequence(first: slider, next: \.parent).dropFirst().map { $0 }
                    XCTAssertGreaterThanOrEqual(ancestors.count, depth + 2)
                    let node = try XCTUnwrap(nodes.first { $0.element === slider })
                    XCTAssertTrue(node.focused)
                    XCTAssertEqual(node.range?.value, 0.5)
                    XCTAssertEqual(node.role, .slider)
                    print("FOCUS_CHECK", mode, ancestors.count, node.value, node.enabled)
                } else {
                    XCTAssertNil(screen.focused)
                }
                @inline(never) func read() -> Int {
                    var count = 0
                    for node in screen.accessNodes() {
                        count += node.label.utf8.count + node.value.utf8.count
                        if let range = node.range { count += Int(range.value * 100) }
                    }
                    return count
                }
                let expected = read()
                XCTAssertGreaterThan(expected, 0)
                for _ in 0..<100 { XCTAssertEqual(read(), expected) }
                for _ in 0..<10 {
                    var sum = 0
                    let start = DispatchTime.now().uptimeNanoseconds
                    for _ in 0..<1000 { sum += read() }
                    let ns = DispatchTime.now().uptimeNanoseconds - start
                    XCTAssertEqual(sum, 1000 * expected)
                    print("FOCUS_NS", mode, Double(ns) / 1000.0)
                }
            }
        }
    }
}

import CoreGraphics
import XCTest
@testable import ScreenshotSpace

final class EventMonitorTests: XCTestCase {
    func testQuickOptionTapRunsFullScreenFallbackOnly() throws {
        let monitor = configuredMonitor(holdThreshold: 0.20)
        let fullScreen = expectation(description: "Full-screen tap action")
        let drag = expectation(description: "Drag hold action")
        drag.isInverted = true
        monitor.fullScreenConfig.action = { fullScreen.fulfill() }
        monitor.dragConfig.action = { drag.fulfill() }

        monitor.handleEvent(type: .flagsChanged, event: try optionEvent(isDown: true))
        Thread.sleep(forTimeInterval: 0.06)
        monitor.handleEvent(type: .flagsChanged, event: try optionEvent(isDown: false))

        wait(for: [fullScreen, drag], timeout: 0.30)
    }

    func testHoldingOptionRunsDragOnly() throws {
        let monitor = configuredMonitor(holdThreshold: 0.05)
        let fullScreen = expectation(description: "Full-screen tap action")
        fullScreen.isInverted = true
        let drag = expectation(description: "Drag hold action")
        monitor.fullScreenConfig.action = { fullScreen.fulfill() }
        monitor.dragConfig.action = { drag.fulfill() }

        monitor.handleEvent(type: .flagsChanged, event: try optionEvent(isDown: true))
        wait(for: [drag], timeout: 0.30)
        monitor.handleEvent(type: .flagsChanged, event: try optionEvent(isDown: false))

        wait(for: [fullScreen], timeout: 0.10)
    }

    private func configuredMonitor(holdThreshold: TimeInterval) -> EventMonitor {
        let monitor = EventMonitor()
        monitor.fullScreenConfig = HotkeyConfig(
            isEnabled: true,
            modifiers: [.maskAlternate],
            keyCode: nil,
            isTapAndHold: false,
            holdThreshold: holdThreshold,
            action: nil
        )
        monitor.dragConfig = HotkeyConfig(
            isEnabled: true,
            modifiers: [.maskAlternate],
            keyCode: nil,
            isTapAndHold: true,
            holdThreshold: holdThreshold,
            action: nil
        )
        return monitor
    }

    private func optionEvent(isDown: Bool) throws -> CGEvent {
        let event = try XCTUnwrap(CGEvent(
            keyboardEventSource: nil,
            virtualKey: 0x3A,
            keyDown: isDown
        ))
        event.flags = isDown ? [.maskAlternate] : []
        return event
    }
}

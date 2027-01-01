import ApplicationServices
import XCTest
@testable import StrokeMouse

@MainActor
final class WindowMaximizerTests: XCTestCase {
    private let destination = CGRect(x: -1_920, y: -150, width: 1_920, height: 1_040)

    func testPreflightFailureNeverWrites() async {
        for attribute in [kAXPositionAttribute, kAXSizeAttribute] {
            for error in [AXError.success, .attributeUnsupported, .cannotComplete] {
                let ax = RecordingWindowAX()
                ax.unwritableAttribute = attribute
                ax.preflightError = error
                do {
                    try await maximizer(ax).maximize(ax.window, to: destination)
                    XCTFail("Expected unsupported resizing to fail")
                } catch GestureTargetError.windowResizeUnavailable {
                    XCTAssertNotEqual(error, .cannotComplete)
                } catch GestureTargetError.axOperationFailed(let operation, let code) {
                    XCTAssertEqual(code, error)
                    XCTAssertEqual(operation, attribute == kAXPositionAttribute
                        ? .checkPositionWritable : .checkSizeWritable)
                } catch { XCTFail("Unexpected error: \(error)") }
                XCTAssertTrue(ax.writes.isEmpty)
            }
        }
    }

    func testWriteFailureStopsAtFailedAttributeWithoutReadbackOrRetry() async {
        for attribute in [kAXPositionAttribute, kAXSizeAttribute] {
            let ax = RecordingWindowAX()
            ax.failedWriteAttribute = attribute
            do {
                try await maximizer(ax).maximize(ax.window, to: destination)
                XCTFail("Expected AX write failure")
            } catch GestureTargetError.axOperationFailed(let operation, let code) {
                XCTAssertEqual(code, .cannotComplete)
                XCTAssertEqual(operation, attribute == kAXPositionAttribute ? .setPosition : .setSize)
            } catch { XCTFail("Unexpected error: \(error)") }
            XCTAssertEqual(ax.writes, attribute == kAXPositionAttribute
                ? [kAXSizeAttribute, kAXPositionAttribute] : [kAXSizeAttribute])
            XCTAssertEqual(ax.readCount, 1)
        }
    }

    func testMaximizeUsesExactWindowAndIsIdempotent() async throws {
        let ax = RecordingWindowAX()
        let action = maximizer(ax)
        try await action.maximize(ax.window, to: destination)
        try await action.maximize(ax.window, to: destination)

        XCTAssertEqual(ax.frame, destination)
        XCTAssertEqual(ax.writes, [kAXSizeAttribute, kAXPositionAttribute, kAXSizeAttribute])
        XCTAssertTrue(ax.receivedWindows.allSatisfy { CFEqual($0, ax.window) })
    }

    func testFallbackWritesSizeOnBothSidesOfMoveForDisplayConstraints() async throws {
        let ax = RecordingWindowAX()
        try await maximizer(ax).maximize(ax.window, to: destination)
        XCTAssertEqual(ax.writes, [kAXSizeAttribute, kAXPositionAttribute, kAXSizeAttribute])
        XCTAssertEqual(ax.frame, destination)
    }

    func testMaximizeCompletesPartialAXWritesWithinOneAction() async throws {
        let ax = RecordingWindowAX()
        let original = ax.frame
        let constrained = CGRect(origin: original.origin, size: CGSize(width: 1_000, height: 700))
        var action = maximizer(ax)
        let write = action.ax.setValue
        var writes: [String] = []
        action.ax.setValue = { window, attribute, value in
            writes.append(attribute as String)
            switch writes.count {
            case 1:
                ax.frame = constrained
                return .success
            case 2, 3:
                // Finder can acknowledge both writes while still applying the first size.
                return .success
            default:
                return write(window, attribute, value)
            }
        }
        let system = MacGestureTargetSystemClient()
        try await system.maximizeWindow(ax.window, to: destination, using: action)
        XCTAssertEqual(ax.frame, destination)
        XCTAssertEqual(writes, [kAXSizeAttribute, kAXPositionAttribute, kAXSizeAttribute,
                                kAXPositionAttribute, kAXSizeAttribute])
        XCTAssertEqual(system.previousFrames.first?.frame, original)
        try await system.restoreWindowFrame(ax.window, using: action)
        XCTAssertEqual(ax.frame, original)
    }

    func testConstrainedSizeDoesNotReportSuccess() async {
        let ax = RecordingWindowAX()
        ax.appliedFrame = CGRect(x: destination.minX, y: destination.minY, width: 800, height: 600)
        do {
            try await maximizer(ax).maximize(ax.window, to: destination)
            XCTFail("Expected constrained window to fail verification")
        } catch GestureTargetError.windowMaximizeFailed {
        } catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertEqual(ax.writes, [kAXSizeAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXSizeAttribute])
    }

    func testNativeFillUsesOneCommandAndNeverWritesIntermediateFrames() async throws {
        let ax = RecordingWindowAX()
        var action = maximizer(ax)
        var commands: [String] = []
        action.nativeCommand = { window, command in
            XCTAssertTrue(CFEqual(window, ax.window))
            commands.append(command)
            ax.frame = self.destination
            return true
        }
        try await action.maximize(ax.window, to: destination)
        XCTAssertEqual(commands, ["_zoomFill:"])
        XCTAssertTrue(ax.writes.isEmpty)
        XCTAssertEqual(ax.frame, destination)
    }

    func testAcknowledgedButIgnoredNativeFillFallsBackToDirectResize() async throws {
        let ax = RecordingWindowAX()
        let original = ax.frame
        var action = maximizer(ax)
        action.nativeCommand = { _, _ in true }
        let system = MacGestureTargetSystemClient()
        try await system.maximizeWindow(ax.window, to: destination, using: action)
        XCTAssertEqual(ax.frame, destination)
        XCTAssertTrue(system.nativeFilledWindows.isEmpty)
        XCTAssertEqual(system.previousFrames.first?.frame, original)
        XCTAssertEqual(ax.writes, [kAXSizeAttribute, kAXPositionAttribute, kAXSizeAttribute])
        try await system.restoreWindowFrame(ax.window, using: action)
        XCTAssertEqual(ax.frame, original)
    }

    func testPartialNativeFillDoesNotCountAsMaximized() async throws {
        let ax = RecordingWindowAX()
        var action = maximizer(ax)
        action.nativeCommand = { _, _ in
            ax.frame = CGRect(origin: self.destination.origin, size: CGSize(width: 900, height: 600))
            return true
        }
        let native = try await action.maximize(ax.window, to: destination)
        XCTAssertFalse(native)
        XCTAssertEqual(ax.frame, destination)
        XCTAssertFalse(ax.writes.isEmpty)
    }

    func testNativeFillWithSystemMarginsRemainsNative() async throws {
        let ax = RecordingWindowAX()
        var action = maximizer(ax)
        action.nativeCommand = { _, _ in ax.frame = self.destination.insetBy(dx: 8, dy: 8); return true }
        let native = try await action.maximize(ax.window, to: destination)
        XCTAssertTrue(native)
        XCTAssertTrue(ax.writes.isEmpty)
    }

    func testSystemLayoutUsesNativeCommandWithoutGeometryWrites() async throws {
        let ax = RecordingWindowAX()
        var action = maximizer(ax)
        var identifier: String?
        action.nativeCommand = { window, command in
            XCTAssertTrue(CFEqual(window, ax.window))
            identifier = command
            ax.frame = self.destination
            return true
        }
        try await action.applySystemLayout(ax.window, command: .arrangeLeftThreeUp, to: destination)
        XCTAssertEqual(identifier, "_zoomLeftThreeUp:")
        XCTAssertTrue(ax.writes.isEmpty)
    }

    func testNativeSideBySideArrangementKeepsSystemMargins() async throws {
        let ax = RecordingWindowAX()
        var action = maximizer(ax)
        let half = CGRect(x: 960, y: 30, width: 960, height: 1050)
        let tiled = half.insetBy(dx: 8, dy: 8)
        action.nativeCommand = { _, command in
            XCTAssertEqual(command, "_zoomRightAndLeft:")
            ax.frame = tiled
            return true
        }
        let native = try await action.applySystemLayout(ax.window, command: .arrangeRightAndLeft, to: half)
        XCTAssertTrue(native)
        XCTAssertEqual(ax.frame, tiled)
        XCTAssertTrue(ax.writes.isEmpty)
    }

    func testUnavailableSideBySideArrangementMovesOnlyCapturedWindowAndRestoresIt() async throws {
        let usable = CGRect(x: 0, y: 30, width: 1920, height: 1050)
        for (command, identifier) in [(WindowCommand.arrangeRightAndLeft, "_zoomRightAndLeft:"),
                                      (.arrangeLeftAndRight, "_zoomLeftAndRight:")] {
            let ax = RecordingWindowAX()
            let original = ax.frame
            let system = MacGestureTargetSystemClient()
            var action = maximizer(ax)
            var attempts: [String] = []
            action.nativeCommand = { window, name in
                XCTAssertTrue(CFEqual(window, ax.window))
                attempts.append(name)
                return false
            }
            let half = try XCTUnwrap(command.fallbackLayout).frame(in: usable)
            for _ in 0..<2 {
                try await system.performFrameChange(ax.window, using: action, nativeLayout: command) { _ in half }
                XCTAssertEqual(ax.frame, half)
            }
            XCTAssertTrue(system.nativeFilledWindows.isEmpty)
            XCTAssertEqual(system.previousFrames.first?.frame, original)
            try await system.restoreWindowFrame(ax.window, using: action)
            XCTAssertEqual(ax.frame, original)
            XCTAssertEqual(attempts, [identifier, identifier])
            XCTAssertTrue(ax.receivedWindows.allSatisfy { CFEqual($0, ax.window) })
        }
    }

    func testUnsupportedFourWindowArrangementNeverFallsBackToMovingOneWindow() async {
        let ax = RecordingWindowAX()
        let original = ax.frame
        do {
            try await maximizer(ax).applySystemLayout(ax.window, command: .arrangeQuarters, to: destination)
            XCTFail("An unavailable system arrangement must fail explicitly")
        } catch GestureTargetError.windowControlUnavailable(.arrangeQuarters) {
        } catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertEqual(ax.frame, original)
        XCTAssertTrue(ax.writes.isEmpty)
    }

    func testBackgroundSingleWindowLayoutHasGeometricFallback() async throws {
        let ax = RecordingWindowAX()
        let native = try await maximizer(ax).applySystemLayout(ax.window, command: .tileTopLeft, to: destination)
        XCTAssertFalse(native)
        XCTAssertEqual(ax.frame, destination)
    }

    func testNativeFillAndRestoreKeepOriginalFrame() async throws {
        let ax = RecordingWindowAX()
        let original = ax.frame
        let system = MacGestureTargetSystemClient()
        var action = maximizer(ax)
        var commands: [String] = []
        action.nativeCommand = { _, command in
            commands.append(command)
            ax.frame = command == "_zoomFill:" ? self.destination : original
            return true
        }
        try await system.maximizeWindow(ax.window, to: destination, using: action)
        try await system.maximizeWindow(ax.window, to: destination, using: action)
        XCTAssertEqual(system.previousFrames.first?.frame, original)
        try await system.restoreWindowFrame(ax.window, using: action)
        XCTAssertEqual(commands, ["_zoomFill:", "_zoomUntile:"])
        XCTAssertEqual(ax.frame, original)
        XCTAssertTrue(ax.writes.isEmpty)
    }

    func testNativeRestoreOfDifferentFrameFallsBackToSavedGeometry() async throws {
        let ax = RecordingWindowAX()
        let original = ax.frame
        var action = maximizer(ax)
        action.nativeCommand = { _, _ in ax.frame = self.destination; return true }
        try await action.restore(ax.window, to: original)
        XCTAssertEqual(ax.frame, original)
        XCTAssertEqual(ax.writes, [kAXSizeAttribute, kAXPositionAttribute, kAXSizeAttribute])
    }

    func testImmediateChangeRestoresModeEvenWhenWriteFails() async {
        let ax = RecordingWindowAX()
        ax.failedWriteAttribute = kAXPositionAttribute
        var action = maximizer(ax)
        var events: [String] = []
        action.beginImmediateChange = { _ in
            events.append("begin")
            return { events.append("end") }
        }
        do {
            try await action.maximize(ax.window, to: destination)
            XCTFail("Expected failed position write")
        } catch { }
        XCTAssertEqual(events, ["begin", "end"])
    }

    func testImmediateChangeRestoresModeWhenAXErrorStillChangesValue() {
        var enhanced = true
        let finish = WindowNativeFrameCommands.beginImmediateChange(
            readEnhancedInterface: { enhanced },
            setEnhancedInterface: { enhanced = $0; return .notImplemented }
        )
        XCTAssertFalse(enhanced)
        finish()
        XCTAssertTrue(enhanced)
    }

    func testTransientFrameMatchDoesNotCountAsCompletedResize() async {
        let ax = RecordingWindowAX()
        let original = ax.frame
        var action = maximizer(ax)
        action.completionTimeout = .milliseconds(30)
        action.frameStabilityInterval = .milliseconds(5)
        action.pollInterval = .milliseconds(1)
        var readsAfterWrite = 0
        action.ax.readFrame = { _ in
            if ax.writes.isEmpty { return original }
            readsAfterWrite += 1
            // Some applications acknowledge the requested frame before their
            // in-flight animation restores the previous geometry.
            return readsAfterWrite == 1 ? self.destination : original
        }
        do {
            try await action.maximize(ax.window, to: destination)
            XCTFail("A single matching read must not count as completed")
        } catch GestureTargetError.windowMaximizeFailed {
        } catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertGreaterThan(readsAfterWrite, 1)
    }

    func testReadbackAllowsOnePointRounding() async throws {
        let ax = RecordingWindowAX()
        ax.appliedFrame = CGRect(x: -1_919, y: -151, width: 1_919, height: 1_041)
        try await maximizer(ax).maximize(ax.window, to: destination)
        XCTAssertEqual(ax.writes.count, 3)
    }

    func testReadbackFailurePropagatesWithoutRewriting() async {
        let ax = RecordingWindowAX()
        ax.readbackError = GestureTargetError.axOperationFailed(operation: .copySize, code: .invalidUIElement)
        do {
            try await maximizer(ax).maximize(ax.window, to: destination)
            XCTFail("Expected readback failure")
        } catch GestureTargetError.axOperationFailed(let operation, let code) {
            XCTAssertEqual(operation, .copySize)
            XCTAssertEqual(code, .invalidUIElement)
        } catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertEqual(ax.writes.count, 3)
    }

    func testDelayedApplicationResponseOnlyPollsWithoutRewriting() async throws {
        let ax = RecordingWindowAX()
        ax.delayedReads = 2
        var action = maximizer(ax)
        action.completionTimeout = .seconds(1)
        action.pollInterval = .milliseconds(1)
        try await action.maximize(ax.window, to: destination)
        XCTAssertEqual(ax.writes, [kAXSizeAttribute, kAXPositionAttribute, kAXSizeAttribute])
        XCTAssertGreaterThan(ax.readCount, 2)
    }

    func testLayoutAcceptsMinimumSizeAndPositionsAfterResize() async throws {
        let ax = RecordingWindowAX()
        let requested = CGRect(x: 250, y: 200, width: 400, height: 300)
        ax.appliedFrame = CGRect(x: 100, y: 100, width: 820, height: 520)
        try await maximizer(ax).applyLayout(ax.window, to: requested)
        XCTAssertEqual(ax.frame, CGRect(x: 250, y: 200, width: 820, height: 520))
        XCTAssertEqual(ax.writes, [kAXSizeAttribute, kAXPositionAttribute, kAXSizeAttribute])
    }

    func testLayoutWaitsForAsyncResizeBeforePositioning() async throws {
        let ax = RecordingWindowAX()
        ax.delayedReads = 25 // Exceeds the old 500ms deadline.
        var action = maximizer(ax)
        action.completionTimeout = .milliseconds(1500)
        let requested = CGRect(x: 250, y: 200, width: 400, height: 300)
        try await action.applyLayout(ax.window, to: requested)
        XCTAssertEqual(ax.frame, requested)
        XCTAssertEqual(ax.writes, [kAXSizeAttribute, kAXPositionAttribute, kAXSizeAttribute])
    }

    func testLayoutDoesNotAcceptIgnoredResizeJustBecausePositionIsWritable() async {
        let ax = RecordingWindowAX()
        ax.appliedFrame = ax.frame
        do {
            try await maximizer(ax).applyLayout(ax.window, to: CGRect(x: 250, y: 200, width: 400, height: 300))
            XCTFail("Ignored resize must still fail")
        } catch WindowLayoutError.frameNotApplied {
        } catch { XCTFail("Unexpected error: \(error)") }
        XCTAssertEqual(ax.writes, [kAXSizeAttribute, kAXPositionAttribute, kAXSizeAttribute])
    }

    func testRepeatedConstrainedLayoutCanUsePreviouslyVerifiedSize() async throws {
        let ax = RecordingWindowAX()
        let requested = CGRect(x: 250, y: 200, width: 400, height: 300)
        ax.appliedFrame = CGRect(x: 100, y: 100, width: 820, height: 520)
        let accepted = try await maximizer(ax).applyLayout(ax.window, to: requested)
        try await maximizer(ax).applyLayout(ax.window, to: requested, knownAcceptedSize: accepted.size)
        XCTAssertEqual(ax.frame, accepted)
    }

    func testLayoutCanMoveWindowWhoseSizeAlreadyMatches() async throws {
        let ax = RecordingWindowAX()
        let requested = CGRect(x: 250, y: 200, width: 800, height: 600)
        try await maximizer(ax).applyLayout(ax.window, to: requested)
        XCTAssertEqual(ax.frame, requested)
    }

    func testRepeatedMaximizeKeepsOriginalRestoreFrameDespiteAXRounding() async throws {
        for offset in [CGFloat(0), 1, 2] {
            let ax = RecordingWindowAX()
            let original = ax.frame
            let system = MacGestureTargetSystemClient()
            let action = maximizer(ax)
            try await system.maximizeWindow(ax.window, to: destination, using: action)
            // AX may return a slightly rounded position/size after maximizing.
            ax.frame.origin.x += offset
            ax.frame.size.width -= offset
            try await system.maximizeWindow(ax.window, to: destination, using: action)
            XCTAssertEqual(system.previousFrames.count, 1)
            XCTAssertEqual(system.previousFrames.first?.frame, original)
            XCTAssertEqual(ax.writes.count, 3, "Repeated maximize should not write again")
            try await system.restoreWindowFrame(ax.window, using: action)
            XCTAssertEqual(ax.frame, original)
        }
    }

    func testRestoreStillTogglesBetweenOriginalAndMaximizedFrame() async throws {
        let ax = RecordingWindowAX()
        let original = ax.frame
        let system = MacGestureTargetSystemClient()
        let action = maximizer(ax)
        try await system.maximizeWindow(ax.window, to: destination, using: action)
        try await system.restoreWindowFrame(ax.window, using: action)
        XCTAssertEqual(ax.frame, original)
        try await system.restoreWindowFrame(ax.window, using: action)
        XCTAssertEqual(ax.frame, destination)
    }

    func testSecondMaximizeDuringFirstResizeCannotOverwriteRestoreFrame() async throws {
        let ax = RecordingWindowAX()
        let original = ax.frame
        ax.delayedReads = 2
        let started = expectation(description: "First maximize started")
        ax.onFirstWrite = { started.fulfill() }
        let system = MacGestureTargetSystemClient()
        var action = maximizer(ax)
        action.completionTimeout = .seconds(1)
        let first = Task { try await system.maximizeWindow(ax.window, to: destination, using: action) }
        await fulfillment(of: [started], timeout: 1)
        try await system.maximizeWindow(ax.window, to: destination, using: action)
        try await first.value
        XCTAssertEqual(system.previousFrames.first?.frame, original)
        XCTAssertEqual(ax.writes.count, 3)
        try await system.restoreWindowFrame(ax.window, using: action)
        XCTAssertEqual(ax.frame, original)
    }

    private func maximizer(_ recording: RecordingWindowAX) -> WindowMaximizer {
        var action = WindowMaximizer()
        action.ax = recording.client
        action.nativeCommand = { _, _ in false }
        action.beginImmediateChange = { _ in {} }
        action.completionTimeout = .zero
        action.frameStabilityInterval = .zero
        return action
    }
}

@MainActor
final class RecordingWindowAX {
    let window: AXUIElement

    init(pid: pid_t = 101) { window = AXUIElementCreateApplication(pid) }
    var frame = CGRect(x: 100, y: 100, width: 800, height: 600)
    var appliedFrame: CGRect?
    var unwritableAttribute: String?
    var preflightError: AXError = .success
    var failedWriteAttribute: String?
    var ignoresPosition = false
    var readbackError: Error?
    var delayedReads = 0
    var holdsResize = false
    var onFirstWrite: (() -> Void)?
    private(set) var writes: [String] = []
    private(set) var receivedWindows: [AXUIElement] = []
    private(set) var readCount = 0
    private var pendingFrame: CGRect?

    var client: WindowFrameAXClient {
        WindowFrameAXClient(
            readFrame: { window in
                self.receivedWindows.append(window)
                self.readCount += 1
                if !self.writes.isEmpty, let error = self.readbackError { throw error }
                if let pending = self.pendingFrame, !self.holdsResize {
                    if self.delayedReads == 0 {
                        self.frame = pending
                        self.pendingFrame = nil
                    }
                    else { self.delayedReads -= 1 }
                }
                return self.frame
            },
            isSettable: { window, attribute in
                self.receivedWindows.append(window)
                return attribute as String == self.unwritableAttribute
                    ? (self.preflightError, false) : (.success, true)
            },
            setValue: { window, attribute, value in
                self.receivedWindows.append(window)
                self.writes.append(attribute as String)
                if self.writes.count == 1 { self.onFirstWrite?() }
                if attribute as String == self.failedWriteAttribute { return .cannotComplete }
                if attribute as String == kAXPositionAttribute {
                    var point = CGPoint.zero
                    guard AXValueGetValue(value, .cgPoint, &point) else { return .illegalArgument }
                    if !self.ignoresPosition { self.frame.origin = point }
                } else {
                    var size = CGSize.zero
                    guard AXValueGetValue(value, .cgSize, &size) else { return .illegalArgument }
                    self.pendingFrame = CGRect(origin: self.frame.origin, size: self.appliedFrame?.size ?? size)
                }
                return .success
            }
        )
    }
}

import AppKit
import XCTest
@testable import StrokeMouse

final class DrawingStyleTests: XCTestCase {
    private var previousIncludeHUDInCaptures: Any?
    private var previousShowMatchToast: Any?
    private var previousShowMissToast: Any?
    private var previousShowLiveMismatch: Any?
    private var previousHUDColorMode: Any?
    private var previousMismatchColor: Any?
    private var previousShowLiveMatchHint: Any?

    override func setUp() {
        super.setUp()
        let defaults = UserDefaults.standard
        previousIncludeHUDInCaptures = defaults.object(
            forKey: PreferenceKey.includeGestureHUDInCaptures
        )
        previousShowMatchToast = defaults.object(forKey: PreferenceKey.showMatchToast)
        previousShowMissToast = defaults.object(forKey: PreferenceKey.showMissToast)
        previousShowLiveMismatch = defaults.object(
            forKey: PreferenceKey.showLiveMismatchFeedback
        )
        previousHUDColorMode = defaults.object(forKey: PreferenceKey.hudColorMode)
        previousMismatchColor = defaults.object(
            forKey: PreferenceKey.hudMismatchLineColor
        )
        defaults.removeObject(forKey: PreferenceKey.includeGestureHUDInCaptures)
        defaults.removeObject(forKey: PreferenceKey.showMatchToast)
        defaults.removeObject(forKey: PreferenceKey.showMissToast)
        defaults.removeObject(forKey: PreferenceKey.showLiveMismatchFeedback)
        defaults.removeObject(forKey: PreferenceKey.hudColorMode)
        previousShowLiveMatchHint = defaults.object(
            forKey: PreferenceKey.showLiveMatchHint
        )
        defaults.removeObject(forKey: PreferenceKey.hudMismatchLineColor)
        defaults.removeObject(forKey: PreferenceKey.showLiveMatchHint)
    }

    override func tearDown() {
        restore(previousIncludeHUDInCaptures, key: PreferenceKey.includeGestureHUDInCaptures)
        restore(previousShowMatchToast, key: PreferenceKey.showMatchToast)
        restore(previousShowMissToast, key: PreferenceKey.showMissToast)
        restore(previousShowLiveMismatch, key: PreferenceKey.showLiveMismatchFeedback)
        restore(previousHUDColorMode, key: PreferenceKey.hudColorMode)
        restore(previousMismatchColor, key: PreferenceKey.hudMismatchLineColor)
        restore(previousShowLiveMatchHint, key: PreferenceKey.showLiveMatchHint)
        super.tearDown()
    }

    private func restore(_ value: Any?, key: String) {
        if let value {
            UserDefaults.standard.set(value, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    func testHUDIsExcludedFromCapturesByDefault() {
        XCTAssertFalse(DrawingStyle.includeHUDInCaptures)
    }

    func testHUDCapturePreferencePersistsEnabledAndDisabledValues() {
        DrawingStyle.includeHUDInCaptures = true
        XCTAssertTrue(DrawingStyle.includeHUDInCaptures)

        DrawingStyle.includeHUDInCaptures = false
        XCTAssertFalse(DrawingStyle.includeHUDInCaptures)
    }

    func testToastPreferencesDefaultOn() {
        XCTAssertTrue(DrawingStyle.showMatchToast)
        XCTAssertTrue(DrawingStyle.showMissToast)
    }

    func testToastPreferencesPersist() {
        DrawingStyle.showMatchToast = false
        DrawingStyle.showMissToast = false
        XCTAssertFalse(DrawingStyle.showMatchToast)
        XCTAssertFalse(DrawingStyle.showMissToast)

        DrawingStyle.showMatchToast = true
        DrawingStyle.showMissToast = true
        XCTAssertTrue(DrawingStyle.showMatchToast)
        XCTAssertTrue(DrawingStyle.showMissToast)
    }

    func testLiveMismatchFeedbackDefaultsOff() {
        XCTAssertFalse(UserDefaults.standard.bool(forKey: PreferenceKey.showLiveMismatchFeedback))
        XCTAssertEqual(DrawingStyle.hudColorMode, .fixed)
    }

    func testColorModeHonorsLegacyChoiceUntilExplicitlyChanged() {
        let defaults = UserDefaults.standard
        defaults.set(false, forKey: PreferenceKey.showLiveMismatchFeedback)
        XCTAssertEqual(DrawingStyle.hudColorMode, .fixed)
        defaults.set(true, forKey: PreferenceKey.showLiveMismatchFeedback)
        XCTAssertEqual(DrawingStyle.hudColorMode, .viability)

        DrawingStyle.mismatchLineColorHex = "#FBFCFDFF"
        for mode in HUDColorMode.allCases {
            DrawingStyle.hudColorMode = mode
            XCTAssertEqual(DrawingStyle.hudColorMode, mode)
            XCTAssertEqual(defaults.bool(forKey: PreferenceKey.showLiveMismatchFeedback), mode != .fixed)
            XCTAssertEqual(DrawingStyle.mismatchLineColorHex, "#FBFCFDFF")
        }
    }

    func testLiveMatchHintDefaultsOn() {
        XCTAssertTrue(DrawingStyle.showLiveMatchHint)
        DrawingStyle.showLiveMatchHint = false
        XCTAssertFalse(DrawingStyle.showLiveMatchHint)
    }

    func testMismatchColorDefaultsToAmber() {
        XCTAssertEqual(
            DrawingStyle.mismatchLineColorHex,
            Constants.defaultHUDMismatchLineColorHex
        )
        DrawingStyle.mismatchLineColorHex = "#FF0000FF"
        XCTAssertEqual(DrawingStyle.mismatchLineColorHex, "#FF0000FF")
    }

    @MainActor
    func testStartMarkerUsesIndependentFillAndOptionalBorder() throws {
        let view = GesturePathView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        let fill = try XCTUnwrap(DrawingStyle.color(fromHex: "#007F8040"))
        let border = try XCTUnwrap(DrawingStyle.color(fromHex: "#AFFE0080"))
        let point = CGPoint(x: 30, y: 30)
        for outline in [border, nil, border] {
            let style = DrawingStyle.Snapshot(
                lineColor: .clear, lineWidth: 1, showStartPoint: true,
                startPointRadius: 8, startColor: fill, startBorderColor: outline
            )
            view.update(points: [point], style: style.withLineColor(.orange), badge: nil)
            let markers = view.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }
                .filter { !$0.isHidden && $0.position == point }
            XCTAssertEqual(markers?.count, 1)
            let marker = try XCTUnwrap(markers?.first)
            XCTAssertEqual(marker.fillColor, fill.cgColor)
            XCTAssertEqual(marker.strokeColor, outline?.cgColor)
        }
    }

    @MainActor
    func testLiveTrailRendersConfiguredOpacityAndWidthWithoutHalo() throws {
        let view = GesturePathView(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        let root = try XCTUnwrap(view.layer)
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 200, height: 80, bitsPerComponent: 8, bytesPerRow: 800,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.scaleBy(x: 2, y: 2)
        let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        for (hex, width, alpha) in [("#2F64FF00", 1, 0), ("#2F64FF80", 1, 128),
                                    ("#FFA00080", 8, 128), ("#2F64FF", 16, 255)] {
            let style = DrawingStyle.Snapshot(
                lineColor: try XCTUnwrap(DrawingStyle.color(fromHex: hex)),
                lineWidth: CGFloat(width), showStartPoint: false,
                startPointRadius: 4, startColor: .red, startBorderColor: nil
            )
            view.update(points: [CGPoint(x: 10, y: 20), CGPoint(x: 90, y: 20)],
                        style: style, badge: nil)
            context.clear(view.bounds)
            root.render(in: context)
            let column = (0..<80).map { Int(bytes[$0 * 800 + 100 * 4 + 3]) }
            XCTAssertEqual(column[40], alpha, accuracy: 1, hex)
            XCTAssertEqual(column.filter { $0 > 0 }.count, alpha == 0 ? 0 : width * 2, hex)
            if alpha == 0 {
                XCTAssertEqual(bytes[40 * 800 + 180 * 4 + 3], 0)
            }
        }
    }
}

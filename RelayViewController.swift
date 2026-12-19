import UIKit
import CoreLocation
import Network
import MobileCoreServices
import CryptoKit

// MARK: - Design tokens
// All measurements inside the gauge are expressed against the 398 px outer
// radius of the supplied reference (1044 x 1488).  The whole control scales
// with its real UIKit bounds, so the same drawing works on every iPhone/iPad.

private func dashColor(_ hex: UInt32, alpha: CGFloat = 1.0) -> UIColor {
    let red = CGFloat((hex >> 16) & 0xFF) / 255.0
    let green = CGFloat((hex >> 8) & 0xFF) / 255.0
    let blue = CGFloat(hex & 0xFF) / 255.0
    return UIColor(red: red, green: green, blue: blue, alpha: alpha)
}

private func roundedFont(_ size: CGFloat, weight: UIFont.Weight) -> UIFont {
    let safeSize = max(1.0, size)
    let base = UIFont.systemFont(ofSize: safeSize, weight: weight)
    guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
    return UIFont(descriptor: descriptor, size: safeSize)
}

/// Two complete colour sets. DARK is the supplied neon-on-navy reference;
/// LIGHT is a porcelain / silver / deep-teal interpretation of the same
/// instrument. Everything is resolved from the view's real trait collection
/// during layout and drawing, so switching iOS appearance repaints instantly.
private struct DashboardPalette {
    let useLight: Bool

    init(_ traits: UITraitCollection) {
        useLight = traits.userInterfaceStyle == .light
    }

    private func pick(_ dark: UInt32, _ light: UInt32, alpha: CGFloat = 1.0) -> UIColor {
        dashColor(useLight ? light : dark, alpha: alpha)
    }

    // Surfaces and typography.
    var background: UIColor { pick(0x090C0F, 0xEDF2F4) }
    var card: UIColor { pick(0x14191E, 0xFCFDFD) }
    var cardBorder: UIColor { pick(0x36404A, 0xD5DFE5) }
    var cardGlow0: UIColor { pick(0x222B33, 0xFFFFFF) }
    var cardGlow1: UIColor { pick(0x1B232A, 0xF1F6F8) }
    var tab: UIColor { pick(0x16181B, 0xE3EBEF) }
    var tabBorder: UIColor { pick(0x293038, 0xC8D5DD) }
    var tabActive: UIColor { pick(0x313942, 0xFFFFFF) }
    var tabPill0: UIColor { pick(0x34404B, 0xFFFFFF) }
    var tabPill1: UIColor { pick(0x2E3740, 0xEEF5F7) }
    var tabPillBorder: UIColor {
        useLight ? dashColor(0x6D919E, alpha: 0.55) : dashColor(0x7A91A3, alpha: 0.42)
    }
    var tabHighlightText: UIColor { pick(0x8895A1, 0x405764) }
    // Dedicated action button in the bottom bar (not a selectable mode).
    var uploadButtonFill: UIColor { pick(0x1A3D39, 0xD6ECE7) }
    var uploadButtonBorder: UIColor { pick(0x329D90, 0x48A899) }
    var uploadButtonText: UIColor { pick(0x9BF5DF, 0x056656) }
    var white: UIColor { pick(0xF5F8FB, 0x152831) }
    var secondary: UIColor { pick(0xA2ADB8, 0x5C6F7B) }
    var headerDisconnected: UIColor { pick(0x7B8791, 0x81929D) }
    // Blinking car-connection status dot: green when connected, red otherwise.
    var statusConnectedDot: UIColor { pick(0x3DE58C, 0x0FAE70) }
    var statusDisconnectedDot: UIColor { pick(0xFF5D62, 0xDC3F46) }
    var statusDisconnectedText: UIColor { pick(0xFF8B8D, 0xB93C38) }
    var divider: UIColor { pick(0x32373B, 0xD4DEE3) }
    var offlineDot: UIColor { pick(0x5D6974, 0x90A2AD) }
    var barOff: UIColor { pick(0x31363A, 0xD3DDE2) }
    var dotOff: UIColor { pick(0x48525D, 0xA7B7C0) }
    var glowLead: UIColor { pick(0x38F5D3, 0x40CDBB) }

    // Accents. Light mode deepens the jewel tones for contrast on porcelain.
    var accent: UIColor { pick(0x60EDCE, 0x07917D) }
    var accentBright: UIColor { pick(0xC6FFF5, 0xE8FFF9) }
    var accentLead: UIColor { pick(0xF3FFFF, 0x006B60) }
    var accentBandEdge: UIColor { pick(0xA6FFF1, 0xD7FFF8) }
    var red: UIColor { pick(0xFF7167, 0xD14942) }
    var redBright: UIColor { pick(0xFF5C52, 0xDC4A42) }
    var redLead: UIColor { pick(0xFFE8E3, 0x9E302C) }

    // Gauge metal, dial face and scale plate.
    var dialCenter: UIColor { pick(0x151C23, 0xF8FBFC) }
    var dialMid: UIColor { pick(0x131A21, 0xEFF4F6) }
    var dialEdge: UIColor { pick(0x0E151B, 0xDDE8EC) }
    var groove: UIColor { pick(0x070B10, 0xB5C8D0) }
    var rim0: UIColor { pick(0x3A4650, 0x8FA4B1) }
    var rim1: UIColor { pick(0x566572, 0xB1C3CD) }
    var rim2: UIColor { pick(0x657582, 0xC5D5DD) }
    var rim3: UIColor { pick(0x7D8D9A, 0xE8F0F4) }
    var rim4: UIColor { pick(0x72818D, 0xBCCDD7) }
    var rim5: UIColor { pick(0x374651, 0x8298A6) }
    var plate0: UIColor { pick(0x0C141B, 0xD6E1E6) }
    var plate1: UIColor { pick(0x19222B, 0xDCE8EC) }
    var plate2: UIColor { pick(0x28333F, 0xE8F0F3) }
    var plate3: UIColor { pick(0x2C3743, 0xE4EEF2) }
    var plate4: UIColor { pick(0x303C49, 0xD9E6EB) }
    var plateEdge: UIColor { pick(0x455361, 0xA8BAC4, alpha: 0.92) }

    // Gauge content.
    var redZoneFill: UIColor { pick(0x5A2D32, 0xF7D3CE) }
    var tealBandStart: UIColor { pick(0x1B837E, 0x43B6A8) }
    var tealBandMid: UIColor { pick(0x2AA699, 0x169E8C) }
    var tealBandEnd: UIColor { pick(0x4AE8CD, 0x078775) }
    var tickMajor: UIColor { pick(0xE4EBEF, 0x294653) }
    var tickHalf: UIColor { pick(0xB8C7D2, 0x456473) }
    var tickMedium: UIColor { pick(0x8B9AA5, 0x6E8794) }
    var tickMinor: UIColor { pick(0x63717E, 0x94A7B2) }
    var tickTealMedium: UIColor { pick(0xB8FFF0, 0xEAFFFA) }
    var tickTealMinor: UIColor { pick(0x8FE9DC, 0xD7FAF3) }
    var labelNormal: UIColor { pick(0xC8D2DC, 0x294653) }
    var labelTeal: UIColor { pick(0xC3DDE0, 0x176B64) }
    var labelRed: UIColor { pick(0xFF756D, 0xD14942) }
}

// MARK: - Data model

fileprivate struct GaugeState: Equatable {
    var speedKmh: Double?
    var rpm: Double?
    var gear: String?
    var isOnline: Bool
}

fileprivate struct DashboardSnapshot: Equatable {
    var speedKmh: Double?
    var rpm: Double?
    var gear: String?
    var fuelPercent: Double?
    var fuelPercentEstimated: Bool
    var rangeKm: Double?
    var batteryVoltage: Double?
    var gpsAccuracyMeters: Double?
    var headingDegrees: Double?
    var gpsLatitude: Double? = nil
    var gpsLongitude: Double? = nil
    var portText: String
    var localIPText: String = ""
    var connectionText: String
    var isConnected: Bool
    /// Drives the accent colour of the simulated/live gauge itself.  It is
    /// separate from `isConnected`, which is always the real socket state.
    var isOnline: Bool

    /// Default presentation before any car telemetry arrives.  Speed, rpm and
    /// gear are real neutral starting values; data that needs future car APIs
    /// stays empty instead of showing invented numbers.
    static func standby() -> DashboardSnapshot {
        DashboardSnapshot(speedKmh: nil, rpm: nil, gear: nil,
                          fuelPercent: nil, fuelPercentEstimated: false, rangeKm: nil, batteryVoltage: nil,
                          gpsAccuracyMeters: nil, headingDegrees: nil,
                          gpsLatitude: nil, gpsLongitude: nil,
                          portText: RelayViewController.relayPortText, localIPText: "",
                          connectionText: "已经断开", isConnected: false, isOnline: true)
    }
}

private enum DemoDriveMode: Int, CaseIterable {
    // Raw value 0 is the "上传文件" action in the bottom bar, not a mode.
    case cruise = 1
    case sprint = 2
    case missing = 3
    case offline = 4

    var title: String {
        switch self {
        case .cruise: return "巡航"
        case .sprint: return "提速"
        case .missing: return "缺项"
        case .offline: return "断开"
        }
    }

}

// MARK: - Geometry helpers

/// Draws clockwise in UIKit's y-down coordinate space without relying on the
/// sometimes surprising `clockwise:` flag of UIBezierPath.addArc.
private func dashArcPath(center: CGPoint, radius: CGFloat, startDegrees: CGFloat, endDegrees: CGFloat) -> UIBezierPath {
    let path = UIBezierPath()
    let span = endDegrees - startDegrees
    let steps = max(2, Int(ceil(abs(span) / 0.75)))
    for step in 0...steps {
        let fraction = CGFloat(step) / CGFloat(steps)
        let angle = (startDegrees + span * fraction) * .pi / 180.0
        let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    return path
}

private func dashStrokeFromPath(_ context: CGContext, path: CGPath, lineWidth: CGFloat, color: UIColor) {
    context.addPath(path)
    context.setLineWidth(lineWidth)
    context.setLineCap(.butt)
    context.setLineJoin(.round)
    context.setStrokeColor(color.cgColor)
    context.strokePath()
}

private func dashClipToArc(_ context: CGContext, center: CGPoint, radius: CGFloat, lineWidth: CGFloat,
                           startDegrees: CGFloat, endDegrees: CGFloat) {
    let path = dashArcPath(center: center, radius: radius, startDegrees: startDegrees, endDegrees: endDegrees)
    let stroked = path.cgPath.copy(strokingWithWidth: lineWidth, lineCap: .butt, lineJoin: .round, miterLimit: 10)
    context.addPath(stroked)
    context.clip()
}

private func dashDrawCentered(_ text: NSAttributedString, at center: CGPoint) {
    let size = text.size()
    text.draw(at: CGPoint(x: center.x - size.width / 2.0, y: center.y - size.height / 2.0))
}

private func dashDirectionName(_ degrees: Double) -> String {
    let directions = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
    var value = degrees.truncatingRemainder(dividingBy: 360.0)
    if value < 0 { value += 360.0 }
    let index = Int((value + 22.5) / 45.0) % directions.count
    return directions[index]
}

// MARK: - Tachometer + speedometer

final class SpeedGaugeView: UIView {
    fileprivate var state = GaugeState(speedKmh: nil, rpm: nil, gear: nil, isOnline: true)
    // v2.30: smooth tach needle/band motion between telemetry updates.
    private var targetRPM: Double?
    private var displayedRPM: Double?
    private var rpmAnimationFrom: Double = 0
    private var rpmAnimationStartedAt: TimeInterval = 0
    private var rpmAnimationTimer: Timer?
    // The gauge is a full Core Graphics redraw (~160 ticks). 60 fps here burns
    // far too much CPU for a small needle move, so animate at ~18 fps over
    // 0.27 s: about five frames per one-second telemetry update.
    private let rpmAnimationDuration: TimeInterval = 0.27
    /// Outer radius in points. Set by the dashboard during layout.
    var radius: CGFloat = 0 {
        didSet { if oldValue != radius { setNeedsDisplay() } }
    }

    private let maxRPM: Double = 8000.0
    private let redlineRPM: Double = 6500.0
    private let startAngle: CGFloat = 138.0
    private let sweepAngle: CGFloat = 264.0
    private let redlineStartAngle: CGFloat = 138.0 + (264.0 * 6500.0 / 8000.0) // 352.5°

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityLabel = "车速与转速"
        updateAccessibility()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            setNeedsDisplay()
        }
    }

    fileprivate func setState(_ newState: GaugeState) {
        guard newState != state else { return }
        state = newState
        targetRPM = newState.rpm.map { max(0.0, min($0, maxRPM)) }
        if let target = targetRPM {
            let current = displayedRPM ?? 0.0
            if abs(target - current) < 0.5 {
                displayedRPM = target
                stopRPMAnimation()
            } else {
                rpmAnimationFrom = current
                rpmAnimationStartedAt = Date().timeIntervalSinceReferenceDate
                startRPMAnimation()
            }
        } else {
            displayedRPM = nil
            stopRPMAnimation()
        }
        updateAccessibility()
        setNeedsDisplay()
    }

    private func startRPMAnimation() {
        guard rpmAnimationTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 18.0, repeats: true) { [weak self] _ in
            self?.advanceRPMAnimation()
        }
        timer.tolerance = 0.006
        RunLoop.main.add(timer, forMode: .common)
        rpmAnimationTimer = timer
    }

    private func stopRPMAnimation() {
        rpmAnimationTimer?.invalidate()
        rpmAnimationTimer = nil
    }

    private func advanceRPMAnimation() {
        guard let target = targetRPM else {
            stopRPMAnimation()
            return
        }
        let elapsed = Date().timeIntervalSinceReferenceDate - rpmAnimationStartedAt
        let t = max(0.0, min(1.0, elapsed / rpmAnimationDuration))
        // Ease-out cubic: quick initial needle response, soft settle.
        let eased = 1.0 - pow(1.0 - t, 3.0)
        displayedRPM = rpmAnimationFrom + (target - rpmAnimationFrom) * eased
        if t >= 1.0 {
            displayedRPM = target
            stopRPMAnimation()
        }
        setNeedsDisplay()
    }

    deinit {
        rpmAnimationTimer?.invalidate()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            stopRPMAnimation()
            displayedRPM = targetRPM
        }
    }

    private func updateAccessibility() {
        let speed = state.speedKmh.map { String(format: "%.0f 公里每小时", max(0.0, $0)) } ?? "暂无车速"
        let rpm = state.rpm.map { String(format: "%.0f 转每分钟", max(0.0, $0)) } ?? "暂无转速"
        let gear = state.gear.map { "档位 \($0)" } ?? "档位未知"
        accessibilityValue = "\(speed)，\(rpm)，\(gear)"
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let palette = DashboardPalette(traitCollection)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let R = radius > 0 ? radius : min(bounds.width, bounds.height) * 0.4717
        let k = R / 398.0
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        func point(radius r: CGFloat, angle: CGFloat) -> CGPoint {
            let rad = angle * .pi / 180.0
            return CGPoint(x: center.x + cos(rad) * r, y: center.y + sin(rad) * r)
        }

        func radialGradient(colors: [UIColor], locations: [CGFloat], start: CGFloat, end: CGFloat, clip: CGPath? = nil) {
            guard let gradient = CGGradient(colorsSpace: colorSpace,
                                            colors: colors.map { $0.cgColor } as CFArray,
                                            locations: locations) else { return }
            context.saveGState()
            if let clip = clip {
                context.addPath(clip)
                context.clip()
            }
            context.drawRadialGradient(gradient, startCenter: center, startRadius: start,
                                       endCenter: center, endRadius: end,
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            context.restoreGState()
        }

        let activeRPM = targetRPM.map { _ in
            max(0.0, min(displayedRPM ?? 0.0, maxRPM))
        }
        let progressAngle: CGFloat = {
            guard let value = activeRPM else { return startAngle }
            return startAngle + sweepAngle * CGFloat(value / maxRPM)
        }()
        let hasTealProgress = activeRPM != nil && (activeRPM ?? 0.0) > 0.0

        // 1. Recessed dial face. The bottom fades back into the card so the
        //    horseshoe floats instead of reading as a hard full circle.
        let facePath = UIBezierPath(ovalIn: CGRect(x: center.x - 347.0 * k, y: center.y - 347.0 * k,
                                                   width: 694.0 * k, height: 694.0 * k))
        radialGradient(colors: [palette.dialCenter, palette.dialMid, palette.dialEdge],
                       locations: [0.0, 0.68, 1.0], start: 0, end: 347.0 * k, clip: facePath.cgPath)
        context.saveGState()
        context.addPath(facePath.cgPath)
        context.clip()
        if let fade = CGGradient(colorsSpace: colorSpace,
                                 colors: [palette.card.withAlphaComponent(0.0).cgColor,
                                          palette.card.cgColor] as CFArray,
                                 locations: [0.0, 1.0]) {
            context.drawLinearGradient(fade,
                                       start: CGPoint(x: center.x, y: center.y + 185.0 * k),
                                       end: CGPoint(x: center.x, y: center.y + 300.0 * k),
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        context.restoreGState()

        // 2. Black groove and metallic outer bezel, both ending at the scale ends.
        dashStrokeFromPath(context,
                           path: dashArcPath(center: center, radius: 380.2 * k, startDegrees: startAngle, endDegrees: startAngle + sweepAngle).cgPath,
                           lineWidth: 11.0 * k, color: palette.groove)
        do {
            let clip = dashArcPath(center: center, radius: 392.5 * k, startDegrees: startAngle, endDegrees: startAngle + sweepAngle)
                .cgPath.copy(strokingWithWidth: 14.0 * k, lineCap: .butt, lineJoin: .round, miterLimit: 10)
            radialGradient(colors: [palette.rim0, palette.rim1, palette.rim2,
                                    palette.rim3, palette.rim4, palette.rim5],
                           locations: [0.0, 0.18, 0.45, 0.72, 0.86, 1.0],
                           start: 385.5 * k, end: 399.5 * k, clip: clip)
        }

        // 3. Fine and major tick scale plate.
        do {
            let clip = dashArcPath(center: center, radius: 362.5 * k, startDegrees: startAngle, endDegrees: startAngle + sweepAngle)
                .cgPath.copy(strokingWithWidth: 27.0 * k, lineCap: .butt, lineJoin: .round, miterLimit: 10)
            radialGradient(colors: [palette.plate0, palette.plate1, palette.plate2,
                                    palette.plate3, palette.plate4],
                           locations: [0.0, 0.14, 0.55, 0.9, 1.0],
                           start: 348.5 * k, end: 376.0 * k, clip: clip)
        }
        dashStrokeFromPath(context,
                           path: dashArcPath(center: center, radius: 375.1 * k, startDegrees: startAngle, endDegrees: startAngle + sweepAngle).cgPath,
                           lineWidth: 1.7 * k, color: palette.plateEdge)

        // 4. Redline zone.
        do {
            let redBand = dashArcPath(center: center, radius: 361.0 * k, startDegrees: redlineStartAngle, endDegrees: startAngle + sweepAngle)
                .cgPath.copy(strokingWithWidth: 24.0 * k, lineCap: .butt, lineJoin: .round, miterLimit: 10)
            context.saveGState()
            context.addPath(redBand)
            context.clip()
            context.setFillColor(palette.redZoneFill.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height))
            context.restoreGState()
            dashStrokeFromPath(context,
                               path: dashArcPath(center: center, radius: 372.0 * k, startDegrees: redlineStartAngle, endDegrees: startAngle + sweepAngle).cgPath,
                               lineWidth: 2.5 * k, color: palette.redBright)
        }

        // 5. Teal progress: soft inner bloom + bright outer band.
        let tealEndAngle = min(progressAngle, redlineStartAngle)
        if hasTealProgress && tealEndAngle > startAngle + 0.25 {
            // Inner glow wedge (also gives the labels a faint teal bath).
            let wedge = UIBezierPath()
            wedge.move(to: center)
            let wedgeRadius = 352.0 * k
            let steps = max(2, Int(ceil((tealEndAngle - startAngle) / 0.75)))
            for step in 0...steps {
                let f = CGFloat(step) / CGFloat(steps)
                wedge.addLine(to: point(radius: wedgeRadius, angle: startAngle + (tealEndAngle - startAngle) * f))
            }
            wedge.close()
            radialGradient(colors: [palette.accent.withAlphaComponent(0.0),
                                    palette.accent.withAlphaComponent(0.045),
                                    palette.accent.withAlphaComponent(0.115),
                                    palette.accent.withAlphaComponent(0.225)],
                           locations: [0.0, 0.32, 0.68, 1.0],
                           start: 280.0 * k, end: 350.0 * k, clip: wedge.cgPath)

            // Solid luminous band: brighter as it approaches the current rpm.
            let bandClip = dashArcPath(center: center, radius: 360.5 * k, startDegrees: startAngle, endDegrees: tealEndAngle)
                .cgPath.copy(strokingWithWidth: 23.0 * k, lineCap: .butt, lineJoin: .round, miterLimit: 10)
            context.saveGState()
            context.addPath(bandClip)
            context.clip()
            if let gradient = CGGradient(colorsSpace: colorSpace,
                                         colors: [palette.tealBandStart.cgColor, palette.tealBandMid.cgColor,
                                                  palette.tealBandEnd.cgColor] as CFArray,
                                         locations: [0.0, 0.52, 1.0]) {
                context.drawLinearGradient(gradient,
                                           start: point(radius: 360.5 * k, angle: startAngle),
                                           end: point(radius: 360.5 * k, angle: tealEndAngle),
                                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            // Glassy highlight toward the outer edge of the band.
            if let sheen = CGGradient(colorsSpace: colorSpace,
                                      colors: [UIColor.white.withAlphaComponent(0.0).cgColor,
                                               UIColor.white.withAlphaComponent(0.16).cgColor,
                                               UIColor.white.withAlphaComponent(0.0).cgColor] as CFArray,
                                      locations: [0.0, 0.72, 1.0]) {
                context.drawRadialGradient(sheen, startCenter: center, startRadius: 349.0 * k,
                                           endCenter: center, endRadius: 374.0 * k,
                                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            context.restoreGState()

            dashStrokeFromPath(context,
                               path: dashArcPath(center: center, radius: 372.0 * k, startDegrees: startAngle, endDegrees: tealEndAngle).cgPath,
                               lineWidth: 2.3 * k, color: palette.accentBandEdge)
            dashStrokeFromPath(context,
                               path: dashArcPath(center: center, radius: 349.2 * k, startDegrees: startAngle, endDegrees: tealEndAngle).cgPath,
                               lineWidth: 1.4 * k, color: palette.accent.withAlphaComponent(0.55))
        }

        // 6. Tachometer ticks. 50 rpm minor, 100 rpm medium, 500 rpm half,
        //    1000 rpm major. Tick tiers use the same colours as the reference.
        let normalMajor = palette.tickMajor
        let normalHalf = palette.tickHalf
        let normalMedium = palette.tickMedium
        let normalMinor = palette.tickMinor
        for index in 0...160 {
            let tickRPM = Double(index) * 50.0
            let angle = startAngle + sweepAngle * CGFloat(tickRPM / maxRPM)
            var inner = 352.0
            var outer = 358.0
            var lineWidth = 2.2
            var normalColor = normalMinor
            var tier = 0 // 0 minor, 1 medium, 2 half, 3 major
            if index % 20 == 0 {
                inner = 325.0; outer = 373.0; lineWidth = 4.2; normalColor = normalMajor; tier = 3
            } else if index % 10 == 0 {
                inner = 333.0; outer = 367.0; lineWidth = 3.5; normalColor = normalHalf; tier = 2
            } else if index % 2 == 0 {
                inner = 345.0; outer = 362.0; lineWidth = 2.8; normalColor = normalMedium; tier = 1
            }
            var color = normalColor
            if tickRPM >= redlineRPM {
                color = palette.red
            } else if hasTealProgress && tickRPM <= (activeRPM ?? 0.0) + 0.1 {
                if tier >= 2 {
                    color = palette.accentBright
                } else if tier == 1 {
                    color = palette.tickTealMedium
                } else {
                    color = palette.tickTealMinor
                }
            }
            let p1 = point(radius: CGFloat(inner) * k, angle: angle)
            let p2 = point(radius: CGFloat(outer) * k, angle: angle)
            let path = UIBezierPath()
            path.move(to: p1)
            path.addLine(to: p2)
            dashStrokeFromPath(context, path: path.cgPath, lineWidth: CGFloat(lineWidth) * k, color: color)
        }

        // 7. Glowing current-rpm blade.
        if let rpmValue = activeRPM, rpmValue > 0.0 {
            let inRed = progressAngle > redlineStartAngle
            let lineColor = inRed ? palette.redLead : palette.accentLead
            let glowColor = inRed ? palette.red : palette.glowLead
            let blade = UIBezierPath()
            blade.move(to: point(radius: 318.0 * k, angle: progressAngle))
            blade.addLine(to: point(radius: 392.0 * k, angle: progressAngle))
            context.saveGState()
            context.setShadow(offset: .zero, blur: 15.0 * k, color: glowColor.withAlphaComponent(inRed ? 0.8 : 0.92).cgColor)
            context.addPath(blade.cgPath)
            context.setLineWidth(5.4 * k)
            context.setLineCap(.round)
            context.setStrokeColor(lineColor.cgColor)
            context.strokePath()
            context.restoreGState()
            context.addPath(blade.cgPath)
            context.setLineWidth(4.6 * k)
            context.setLineCap(.round)
            context.setStrokeColor(lineColor.cgColor)
            context.strokePath()
        }

        // 8. Scale numbers 0...8, counter-clockwise? No: 138° -> 402° runs
        //    lower-left, up over the top, to lower-right like a real tach.
        let labelFont = roundedFont(48.0 * k, weight: .regular)
        for value in 0...8 {
            let angle = startAngle + 33.0 * CGFloat(value)
            let anchor = point(radius: 281.5 * k, angle: angle)
            let isInTeal = hasTealProgress && CGFloat(value) <= CGFloat((activeRPM ?? 0.0) / 1000.0) + 0.004
            var color = palette.labelNormal
            if value >= 7 {
                color = palette.labelRed
            } else if isInTeal {
                color = palette.labelTeal
            }
            let attributes: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: color]
            dashDrawCentered(NSAttributedString(string: "\(value)", attributes: attributes), at: anchor)
        }

        // 9. Centre information: gear, driving speed, unit and rpm.
        let gearText = state.gear ?? "--"
        let gearColor = state.isOnline ? palette.accent : palette.offlineDot
        let gearAttributes: [NSAttributedString.Key: Any] = [
            .font: roundedFont(58.0 * k, weight: .bold),
            .foregroundColor: gearColor
        ]
        dashDrawCentered(NSAttributedString(string: gearText, attributes: gearAttributes),
                         at: CGPoint(x: center.x, y: center.y - 155.0 * k))

        let speedText: String
        if let speed = state.speedKmh, speed.isFinite {
            speedText = String(format: "%.0f", max(0.0, min(999.0, speed)))
        } else {
            speedText = "--"
        }
        let speedSize: CGFloat
        if speedText.count >= 3 { speedSize = 194.0 * k }
        else if speedText.count == 1 { speedSize = 228.0 * k }
        else { speedSize = 222.0 * k }
        let speedAttributes: [NSAttributedString.Key: Any] = [
            .font: roundedFont(speedSize, weight: .regular),
            .foregroundColor: state.speedKmh == nil ? palette.secondary : palette.white,
            .kern: -2.1 * k
        ]
        dashDrawCentered(NSAttributedString(string: speedText, attributes: speedAttributes),
                         at: CGPoint(x: center.x, y: center.y - 6.0 * k))

        let unitAttributes: [NSAttributedString.Key: Any] = [
            .font: roundedFont(54.0 * k, weight: .regular),
            .foregroundColor: palette.secondary
        ]
        dashDrawCentered(NSAttributedString(string: "km/h", attributes: unitAttributes),
                         at: CGPoint(x: center.x, y: center.y + 126.0 * k))

        let rpmText: String
        if let displayed = displayedRPM, displayed.isFinite, targetRPM != nil {
            rpmText = String(format: "%.0f", max(0.0, displayed))
        } else {
            rpmText = "--"
        }
        let rpmLine = NSMutableAttributedString(string: rpmText, attributes: [
            .font: roundedFont(66.0 * k, weight: .regular),
            .foregroundColor: state.rpm == nil ? palette.secondary : palette.white
        ])
        rpmLine.append(NSAttributedString(string: " rpm", attributes: [
            .font: roundedFont(34.0 * k, weight: .regular),
            .foregroundColor: palette.secondary
        ]))
        dashDrawCentered(rpmLine, at: CGPoint(x: center.x, y: center.y + 246.0 * k))
    }
}

// MARK: - Dashboard card (static chrome, header, metrics, fuel)

private enum MetricIconKind {
    case accuracy
    case heading
    case voltage
    case port
}

private struct CardLayout {
    let c: CGFloat
    let radius: CGFloat
    let center: CGPoint
    let headerY: CGFloat
    let dividerY: CGFloat
    let titleY: CGFloat
    let valueY: CGFloat
    let gpsTagY: CGFloat
    let localIPY: CGFloat
    let fuelY: CGFloat
}

final class DashboardCardView: UIView {
    let gaugeView = SpeedGaugeView()
    private let statusDot = UIView()

    private var snapshot = DashboardSnapshot.standby()
    private var lastApplied: DashboardSnapshot?
    private var palette: DashboardPalette { DashboardPalette(traitCollection) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw

        gaugeView.isUserInteractionEnabled = false
        addSubview(gaugeView)

        statusDot.isUserInteractionEnabled = false
        statusDot.layer.shadowOffset = .zero
        addSubview(statusDot)
        updateStatusDotAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            gaugeView.setNeedsDisplay()
            updateStatusDotAppearance()
            setNeedsDisplay()
        }
    }

    fileprivate func apply(_ newSnapshot: DashboardSnapshot) {
        guard newSnapshot != lastApplied else { return }
        lastApplied = newSnapshot
        snapshot = newSnapshot
        gaugeView.setState(GaugeState(speedKmh: newSnapshot.speedKmh, rpm: newSnapshot.rpm,
                                      gear: newSnapshot.gear, isOnline: newSnapshot.isOnline))
        updateStatusDotAppearance()
        setNeedsDisplay()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { startStatusBlink() }
    }

    /// Green for a real connection, red for disconnected. The opacity pulse is
    /// added to the view's layer below, so the glow blinks together with it.
    private func updateStatusDotAppearance() {
        let color = snapshot.isConnected ? palette.statusConnectedDot : palette.statusDisconnectedDot
        statusDot.backgroundColor = color
        statusDot.layer.shadowColor = color.cgColor
        statusDot.layer.shadowOpacity = palette.useLight ? 0.46 : 0.86
    }

    private func startStatusBlink() {
        statusDot.layer.removeAnimation(forKey: "statusDotBlink")
        let blink = CABasicAnimation(keyPath: "opacity")
        blink.fromValue = 1.0
        blink.toValue = 0.18
        blink.duration = 0.72
        blink.autoreverses = true
        blink.repeatCount = Float.infinity
        blink.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        statusDot.layer.add(blink, forKey: "statusDotBlink")
    }

    private func makeLayout(for size: CGSize) -> CardLayout {
        let c = max(0.001, size.width / 957.0)
        return CardLayout(c: c,
                          radius: size.width * 0.42,
                          center: CGPoint(x: size.width / 2, y: size.height * 0.401),
                          headerY: size.height * 0.060,
                          dividerY: size.height * 0.657,
                          titleY: size.height * 0.724,
                          valueY: size.height * 0.775,
                          gpsTagY: size.height * 0.834,
                          localIPY: size.height * 0.876,
                          fuelY: size.height * 0.940)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let layout = makeLayout(for: bounds.size)
        let side = layout.radius * 2.12
        gaugeView.radius = layout.radius
        gaugeView.frame = CGRect(x: layout.center.x - side / 2.0, y: layout.center.y - side / 2.0,
                                 width: side, height: side)
        let dotRadius = 9.5 * layout.c
        statusDot.frame = CGRect(x: 67.0 * layout.c - dotRadius, y: layout.headerY - dotRadius,
                                 width: dotRadius * 2.0, height: dotRadius * 2.0)
        statusDot.layer.cornerRadius = dotRadius
        statusDot.layer.shadowRadius = 7.0 * layout.c
        setNeedsDisplay()
    }

    private func formatted(_ value: Double?, decimals: Int) -> String {
        guard let value = value, value.isFinite else { return "--" }
        return String(format: "%.\(decimals)f", value)
    }

    // MARK: Drawing

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let size = bounds.size
        let layout = makeLayout(for: size)
        drawCardChrome(context, size: size, layout: layout)
        drawHeader(context, size: size, layout: layout)
        drawMetrics(context, size: size, layout: layout)
        drawGPSRow(context, size: size, layout: layout)
        drawLocalIPRow(context, size: size, layout: layout)
        drawFuelRow(context, size: size, layout: layout)
    }

    private func drawCardChrome(_ context: CGContext, size: CGSize, layout: CardLayout) {
        let c = layout.c
        let cardRect = bounds.insetBy(dx: 0.6, dy: 0.6)
        let cardPath = UIBezierPath(roundedRect: cardRect, cornerRadius: 28.0 * c)
        context.saveGState()
        context.addPath(cardPath.cgPath)
        context.clip()
        context.setFillColor(palette.card.cgColor)
        context.fill(bounds)

        // Soft cool spotlight spilling down from the top centre.
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        if let gradient = CGGradient(colorsSpace: colorSpace,
                                     colors: [palette.cardGlow0.cgColor, palette.cardGlow1.cgColor,
                                              palette.card.cgColor] as CFArray,
                                     locations: [0.0, 0.35, 1.0]) {
            let topCenter = CGPoint(x: size.width * 0.5, y: size.height * 0.012)
            context.drawRadialGradient(gradient, startCenter: topCenter, startRadius: 0,
                                       endCenter: topCenter, endRadius: size.width * 0.6,
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        context.restoreGState()

        context.addPath(cardPath.cgPath)
        context.setLineWidth(1.15)
        context.setStrokeColor(palette.cardBorder.cgColor)
        context.strokePath()
    }

    private func drawHeader(_ context: CGContext, size: CGSize, layout: CardLayout) {
        let c = layout.c
        let y = layout.headerY
        // Top-left status has no text prefix. Its coloured dot is the
        // blinking layer-backed statusDot managed by DashboardCardView.
        let stateFont = UIFont.systemFont(ofSize: 38.0 * c, weight: .medium)
        let stateText = NSAttributedString(string: snapshot.connectionText, attributes: [
            .font: stateFont,
            .foregroundColor: snapshot.isConnected ? palette.white : palette.statusDisconnectedText
        ])
        let stateSize = stateText.size()
        stateText.draw(at: CGPoint(x: 94.0 * c, y: y - stateSize.height / 2.0))

        // v2.30: port number moved here with a small RJ45-style icon. Voltage
        // now lives in the third primary metric column below the tachometer.
        let portText = snapshot.portText.isEmpty ? "--" : snapshot.portText
        let portFont = roundedFont(40.0 * c, weight: .medium)
        let portAttributes: [NSAttributedString.Key: Any] = [
            .font: portFont,
            .foregroundColor: palette.white
        ]
        let portString = NSAttributedString(string: portText, attributes: portAttributes)
        let portSize = portString.size()
        let iconScale = c * 0.64
        let iconWidth = 44.0 * iconScale
        let iconGap = 8.0 * c
        let groupWidth = iconWidth + iconGap + portSize.width
        let groupRight = size.width - 62.0 * c
        let groupLeft = groupRight - groupWidth
        drawMetricIcon(kind: .port,
                       center: CGPoint(x: groupLeft + iconWidth / 2.0, y: y),
                       c: iconScale, color: palette.secondary)
        portString.draw(at: CGPoint(x: groupLeft + iconWidth + iconGap,
                                    y: y - portSize.height / 2.0))
    }

    private func drawMetrics(_ context: CGContext, size: CGSize, layout: CardLayout) {
        let c = layout.c
        let columns: [CGFloat] = [0.190, 0.468, 0.775]
        let iconBox: CGFloat = 44.0 * c
        let iconGap: CGFloat = 10.0 * c
        let titleFont = UIFont.systemFont(ofSize: 35.0 * c, weight: .regular)
        let titles = ["定位精度", "航向", "电压"]
        let kinds: [MetricIconKind] = [.accuracy, .heading, .voltage]
        let numericFont = roundedFont(65.0 * c, weight: .medium)
        let unitFont = roundedFont(41.0 * c, weight: .regular)

        // Hairline separators.
        context.saveGState()
        context.setStrokeColor(palette.divider.cgColor)
        context.setLineWidth(2.0 * c)
        context.setLineCap(.butt)
        for fraction in [0.329, 0.605] as [CGFloat] {
            context.move(to: CGPoint(x: size.width * fraction, y: layout.titleY - 10.0 * c))
            context.addLine(to: CGPoint(x: size.width * fraction, y: layout.valueY + 14.0 * c))
        }
        context.strokePath()
        context.restoreGState()

        // These three readings are live device/relay information, never demo
        // telemetry.  They update in refreshUI() every half second.
        let hasAccuracy: Bool
        let accuracyText: String
        if let accuracy = snapshot.gpsAccuracyMeters, accuracy.isFinite, accuracy > 0 {
            hasAccuracy = true
            let decimals = accuracy < 100 ? 1 : 0
            accuracyText = String(format: "%.\(decimals)f", accuracy)
        } else {
            hasAccuracy = false
            accuracyText = "--"
        }

        let hasHeading: Bool
        let headingText: String
        if let heading = snapshot.headingDegrees, heading.isFinite {
            hasHeading = true
            var normalized = heading.truncatingRemainder(dividingBy: 360.0)
            if normalized < 0 { normalized += 360.0 }
            // Only one of the eight compass names; no numeric degrees.
            headingText = dashDirectionName(normalized)
        } else {
            hasHeading = false
            headingText = "--"
        }

        let hasVoltage: Bool
        let voltageText: String
        if let volts = snapshot.batteryVoltage, volts.isFinite, volts > 0 {
            hasVoltage = true
            voltageText = String(format: "%.1f", volts)
        } else {
            hasVoltage = false
            voltageText = "--"
        }
        let numbers = [accuracyText, headingText, voltageText]
        // Accuracy metres and voltage volts; heading is a direction name.
        let units = ["m", "", "V"]
        let available = [hasAccuracy, hasHeading, hasVoltage]

        for index in 0..<3 {
            let columnCenter = size.width * columns[index]
            let title = NSAttributedString(string: titles[index], attributes: [
                .font: titleFont,
                .foregroundColor: palette.secondary
            ])
            let tw = title.size().width
            let groupWidth = iconBox + iconGap + tw
            let groupLeft = columnCenter - groupWidth / 2.0
            drawMetricIcon(kind: kinds[index],
                           center: CGPoint(x: groupLeft + iconBox / 2.0, y: layout.titleY),
                           c: c, color: palette.secondary)
            title.draw(at: CGPoint(x: groupLeft + iconBox + iconGap,
                                   y: layout.titleY - title.size().height / 2.0))

            let value = NSMutableAttributedString(string: numbers[index], attributes: [
                .font: numericFont,
                .foregroundColor: available[index] ? palette.white : palette.secondary
            ])
            if !units[index].isEmpty {
                value.append(NSAttributedString(string: " " + units[index], attributes: [
                    .font: unitFont,
                    .foregroundColor: palette.secondary
                ]))
            }
            dashDrawCentered(value, at: CGPoint(x: columnCenter, y: layout.valueY))
        }
    }

    // MARK: Vector line icons (no image assets needed)

    private func drawMetricIcon(kind: MetricIconKind, center: CGPoint, c: CGFloat, color: UIColor) {
        let ox = center.x - 22.0 * c
        let oy = center.y - 22.0 * c
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * c, y: oy + y * c) }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: ox + x * c, y: oy + y * c, width: w * c, height: h * c)
        }
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(3.1 * c)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        switch kind {
        case .accuracy:
            // GPS accuracy: crosshair with a solid centre point.
            let ring = UIBezierPath(ovalIn: rect(7.5, 7.5, 29.0, 29.0))
            context.addPath(ring.cgPath); context.strokePath()
            let ticks = UIBezierPath()
            ticks.move(to: point(22.0, 1.5)); ticks.addLine(to: point(22.0, 6.0))
            ticks.move(to: point(22.0, 38.0)); ticks.addLine(to: point(22.0, 42.5))
            ticks.move(to: point(1.5, 22.0)); ticks.addLine(to: point(6.0, 22.0))
            ticks.move(to: point(38.0, 22.0)); ticks.addLine(to: point(42.5, 22.0))
            context.addPath(ticks.cgPath); context.strokePath()
            context.setFillColor(color.cgColor)
            context.fillEllipse(in: rect(19.0, 19.0, 6.0, 6.0))

        case .heading:
            // Heading: a navigation dart pointing north-east.
            let arrow = UIBezierPath()
            arrow.move(to: point(36.0, 8.0))
            arrow.addLine(to: point(12.5, 18.5))
            arrow.addLine(to: point(20.5, 23.0))
            arrow.addLine(to: point(25.5, 36.0))
            arrow.close()
            context.addPath(arrow.cgPath)
            context.setFillColor(color.withAlphaComponent(0.14).cgColor)
            context.fillPath()
            context.addPath(arrow.cgPath)
            context.strokePath()

        case .voltage:
            // Battery outline with terminal and a lightning bolt inside.
            let body = UIBezierPath(roundedRect: rect(2.0, 10.0, 36.0, 24.0), cornerRadius: 4.5 * c)
            context.addPath(body.cgPath)
            context.strokePath()
            let terminal = UIBezierPath(roundedRect: rect(38.0, 16.0, 4.5, 12.0), cornerRadius: 1.8 * c)
            context.setFillColor(color.cgColor)
            context.addPath(terminal.cgPath)
            context.fillPath()
            let bolt = UIBezierPath()
            bolt.move(to: point(22.0, 12.0))
            bolt.addLine(to: point(12.0, 24.5))
            bolt.addLine(to: point(20.0, 24.5))
            bolt.addLine(to: point(17.5, 32.5))
            bolt.addLine(to: point(29.0, 20.0))
            bolt.addLine(to: point(21.0, 20.0))
            bolt.close()
            context.addPath(bolt.cgPath)
            context.fillPath()

        case .port:
            // Relay port: an RJ45-style socket with four contact pins.
            let socket = UIBezierPath(roundedRect: rect(4.5, 11.0, 35.0, 23.0), cornerRadius: 3.5 * c)
            context.addPath(socket.cgPath); context.strokePath()
            let pins = UIBezierPath()
            for x in [12.5, 19.0, 25.0, 31.5] as [CGFloat] {
                pins.move(to: point(x, 20.0)); pins.addLine(to: point(x, 27.0))
            }
            context.addPath(pins.cgPath); context.strokePath()
        }
        context.restoreGState()
    }

    /// Replaces the old pager dots / GPS tag with the live coordinate pair from
    /// Core Location, using the same five-decimal format the details used.
    /// The small leading dot is bright only while a fix is available.
    private func drawGPSRow(_ context: CGContext, size: CGSize, layout: CardLayout) {
        let c = layout.c
        let y = layout.gpsTagY
        let hasFix: Bool
        let coordinates: String
        if let latitude = snapshot.gpsLatitude, let longitude = snapshot.gpsLongitude,
           latitude.isFinite, longitude.isFinite {
            hasFix = true
            coordinates = String(format: "%.5f, %.5f", latitude, longitude)
        } else {
            hasFix = false
            coordinates = "--, --"
        }
        let line = NSMutableAttributedString(string: "GPS：", attributes: [
            .font: roundedFont(36.0 * c, weight: .bold),
            .foregroundColor: hasFix ? palette.accent : palette.secondary,
            .kern: 0.8 * c
        ])
        line.append(NSAttributedString(string: coordinates, attributes: [
            .font: roundedFont(37.0 * c, weight: .medium),
            .foregroundColor: hasFix ? palette.white : palette.secondary
        ]))
        let textSize = line.size()
        let dotRadius = 3.8 * c
        let gap = 7.5 * c
        let totalWidth = dotRadius * 2.0 + gap + textSize.width
        let groupLeft = size.width / 2.0 - totalWidth / 2.0
        let dotCenter = CGPoint(x: groupLeft + dotRadius, y: y)

        context.saveGState()
        if hasFix {
            context.setShadow(offset: .zero, blur: 5.0 * c, color: palette.accent.withAlphaComponent(0.7).cgColor)
        }
        context.setFillColor((hasFix ? palette.accent : palette.offlineDot).cgColor)
        context.fillEllipse(in: CGRect(x: dotCenter.x - dotRadius, y: dotCenter.y - dotRadius,
                                       width: dotRadius * 2.0, height: dotRadius * 2.0))
        context.restoreGState()
        line.draw(at: CGPoint(x: groupLeft + dotRadius * 2.0 + gap, y: y - textSize.height / 2.0))
    }

    /// One compact row directly under the GPS marker showing the phone's LAN
    /// address (the same value the old details popup used for "本机 IP").
    private func drawLocalIPRow(_ context: CGContext, size: CGSize, layout: CardLayout) {
        let c = layout.c
        let y = layout.localIPY
        let rawIP = snapshot.localIPText.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasAddress = !rawIP.isEmpty && !rawIP.hasPrefix("未获取到")
        let line = NSMutableAttributedString(string: "本机 IP：", attributes: [
            .font: UIFont.systemFont(ofSize: 33.0 * c, weight: .regular),
            .foregroundColor: palette.secondary
        ])
        line.append(NSAttributedString(string: rawIP.isEmpty ? "--" : rawIP, attributes: [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 39.0 * c, weight: .medium),
            .foregroundColor: hasAddress ? palette.white : palette.secondary
        ]))
        dashDrawCentered(line, at: CGPoint(x: size.width / 2.0, y: y))
    }

    private func drawFuelRow(_ context: CGContext, size: CGSize, layout: CardLayout) {
        let c = layout.c
        let y = layout.fuelY
        let hasFuelPercent = snapshot.fuelPercent != nil
        let fuelColor = hasFuelPercent ? palette.accent : palette.offlineDot
        drawFuelPumpIcon(center: CGPoint(x: 73.0 * c, y: y), c: c, color: fuelColor)

        // 62 % — large white number, smaller muted percent sign.
        let percentString: String
        if let percent = snapshot.fuelPercent, percent.isFinite {
            let number = formatted(max(0.0, min(100.0, percent)), decimals: 0)
            // "≈" tells the user this is the range-derived fuel estimate, not a
            // measured level. Real fuel data is shown without the prefix.
            percentString = snapshot.fuelPercentEstimated ? "≈\(number)" : number
        } else {
            percentString = "--"
        }
        let percentText = NSMutableAttributedString(string: percentString, attributes: [
            .font: roundedFont(50.0 * c, weight: .medium),
            .foregroundColor: hasFuelPercent ? palette.white : palette.secondary
        ])
        percentText.append(NSAttributedString(string: " %", attributes: [
            .font: roundedFont(35.0 * c, weight: .regular),
            .foregroundColor: palette.secondary
        ]))
        let percentSize = percentText.size()
        percentText.draw(at: CGPoint(x: 113.0 * c, y: y - percentSize.height / 2.0))

        // 20-segment fuel gauge. Fill each segment fractionally so 62 % ends
        // part-way through the thirteenth segment, like the reference.
        let segmentCount = 20
        let pitch = 21.0 * c
        let segW = 17.0 * c
        let segH = 18.0 * c
        let barX = 236.0 * c
        let barTop = y - segH / 2.0
        let clamped = CGFloat(max(0.0, min(100.0, snapshot.fuelPercent ?? 0.0)) / 100.0)
        let filledUnits = clamped * CGFloat(segmentCount)
        for index in 0..<segmentCount {
            let segRect = CGRect(x: barX + CGFloat(index) * pitch, y: barTop, width: segW, height: segH)
            let segPath = UIBezierPath(roundedRect: segRect, cornerRadius: 2.0 * c)
            context.addPath(segPath.cgPath)
            context.setFillColor(palette.barOff.cgColor)
            context.fillPath()
            let amount = max(0.0, min(1.0, filledUnits - CGFloat(index)))
            if amount > 0.0 {
                context.saveGState()
                if amount < 1.0 {
                    context.clip(to: CGRect(x: segRect.minX, y: segRect.minY, width: segRect.width * amount, height: segRect.height))
                }
                context.addPath(segPath.cgPath)
                context.setFillColor(palette.accent.cgColor)
                context.fillPath()
                context.restoreGState()
            }
        }

        // 续航 426 km — right aligned to the same inset as the card content.
        let rangeString: String
        if let range = snapshot.rangeKm, range.isFinite {
            rangeString = formatted(max(0.0, range), decimals: 0)
        } else {
            rangeString = "--"
        }
        let rangeText = NSMutableAttributedString(string: "续航 ", attributes: [
            .font: UIFont.systemFont(ofSize: 38.0 * c, weight: .regular),
            .foregroundColor: palette.secondary
        ])
        rangeText.append(NSAttributedString(string: rangeString, attributes: [
            .font: roundedFont(50.0 * c, weight: .medium),
            .foregroundColor: snapshot.rangeKm == nil ? palette.secondary : palette.white
        ]))
        rangeText.append(NSAttributedString(string: " km", attributes: [
            .font: roundedFont(34.0 * c, weight: .regular),
            .foregroundColor: palette.secondary
        ]))
        let rangeSize = rangeText.size()
        rangeText.draw(at: CGPoint(x: size.width - 57.0 * c - rangeSize.width, y: y - rangeSize.height / 2.0))
    }

    private func drawFuelPumpIcon(center: CGPoint, c: CGFloat, color: UIColor) {
        let ox = center.x - 22.0 * c
        let oy = center.y - 22.0 * c
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * c, y: oy + y * c) }
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(3.1 * c)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        // Pump body with its little foot extending left, plus the horizontal
        // mid-band. Coordinates are hand-traced from the reference glyph.
        let body = UIBezierPath()
        body.move(to: point(5.5, 40.0))
        body.addLine(to: point(5.5, 9.0))
        body.addQuadCurve(to: point(10.5, 4.0), controlPoint: point(5.5, 4.0))
        body.addLine(to: point(20.5, 4.0))
        body.addQuadCurve(to: point(25.5, 9.0), controlPoint: point(25.5, 4.0))
        body.addLine(to: point(25.5, 40.0))
        body.move(to: point(2.0, 40.0)); body.addLine(to: point(30.0, 40.0))
        body.move(to: point(5.5, 17.0)); body.addLine(to: point(25.5, 17.0))
        context.addPath(body.cgPath); context.strokePath()

        // Nozzle and curved hose connecting to the mid-band.
        let nozzle = UIBezierPath()
        nozzle.move(to: point(32.5, 8.0))
        nozzle.addLine(to: point(37.0, 12.0))
        nozzle.addLine(to: point(41.0, 18.0))
        nozzle.addLine(to: point(41.0, 32.0))
        nozzle.addCurve(to: point(35.5, 39.0), controlPoint1: point(41.0, 36.0), controlPoint2: point(38.5, 39.0))
        nozzle.addCurve(to: point(30.5, 33.0), controlPoint1: point(32.5, 39.0), controlPoint2: point(30.5, 36.0))
        nozzle.addLine(to: point(30.5, 26.5))
        nozzle.addCurve(to: point(26.5, 22.5), controlPoint1: point(30.5, 24.3), controlPoint2: point(28.6, 22.5))
        nozzle.addLine(to: point(25.5, 22.5))
        context.addPath(nozzle.cgPath); context.strokePath()

        // Small diamond-shaped trigger hole inside the nozzle head.
        let hole = UIBezierPath()
        hole.move(to: point(36.2, 15.3))
        hole.addLine(to: point(38.4, 18.2))
        hole.addLine(to: point(36.2, 21.2))
        hole.addLine(to: point(34.7, 18.3))
        hole.close()
        context.setLineWidth(2.2 * c)
        context.addPath(hole.cgPath); context.strokePath()
        context.restoreGState()
    }
}

// MARK: - Mode tab bar

final class ModeTabBar: UIView {
    // Index 0 is a real action button. Indexes 1...4 are reserved preview
    // modes: they stay visible but are deliberately non-interactive for now.
    private let titles = ["上传文件", "巡航", "提速", "缺项", "断开"]
    private var buttons: [UIButton] = []
    var onSelect: ((Int) -> Void)?
    var selectedIndex: Int = 1 {
        didSet {
            if oldValue != selectedIndex {
                updateButtonStyles()
                setNeedsDisplay()
            }
        }
    }
    private var palette: DashboardPalette { DashboardPalette(traitCollection) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        for (index, title) in titles.enumerated() {
            let button = UIButton(type: .custom)
            button.tag = index
            button.setTitle(title, for: .normal)
            button.setTitleColor(palette.secondary, for: .normal)
            button.titleLabel?.textAlignment = .center
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.7
            if index == 0 {
                button.addTarget(self, action: #selector(tabTapped(_:)), for: .touchUpInside)
            } else {
                button.isEnabled = false
                button.isUserInteractionEnabled = false
            }
            addSubview(button)
            buttons.append(button)
        }
        updateButtonStyles()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            updateButtonStyles()
            setNeedsDisplay()
        }
    }

    @objc private func tabTapped(_ sender: UIButton) {
        guard sender.tag == 0 else { return }
        // Upload is an action rather than a mode: keep the current pill.
        onSelect?(0)
    }

    private func metrics() -> (scale: CGFloat, pad: CGFloat, uploadWidth: CGFloat, modeGap: CGFloat, modeWidth: CGFloat) {
        let s = max(0.001, bounds.width / 950.0)
        let pad = 9.0 * s
        // The upload button keeps comfortable horizontal padding, followed by
        // a real gap before the cruise pill — visually similar to the gap
        // between the cruise pill and the "提速" label that follows it.
        let uploadWidth = 188.0 * s
        let modeGap = 40.0 * s
        let innerWidth = bounds.width - pad * 2.0
        let modeWidth = max(1.0, (innerWidth - uploadWidth - modeGap) / 4.0)
        return (s, pad, uploadWidth, modeGap, modeWidth)
    }

    private func updateButtonStyles() {
        let s = metrics().scale
        for (index, button) in buttons.enumerated() {
            let selected = index == selectedIndex
            if index == 0 {
                // A distinct tinted, outlined pill makes the upload action read
                // as a button instead of another mode tab.
                let pillHeight = bounds.height * 0.82
                button.backgroundColor = palette.uploadButtonFill
                button.layer.cornerRadius = pillHeight * 0.26
                button.layer.borderWidth = 1.0
                button.layer.borderColor = palette.uploadButtonBorder.cgColor
                button.layer.masksToBounds = true
                button.titleLabel?.font = UIFont.systemFont(ofSize: 41.0 * s, weight: .semibold)
                button.setTitleColor(palette.uploadButtonText, for: .normal)
                button.setTitleColor(palette.uploadButtonText.withAlphaComponent(0.58), for: .highlighted)
                button.setTitleColor(palette.uploadButtonText, for: .disabled)
                button.accessibilityLabel = "上传文件"
                button.accessibilityHint = "选择文件并上传到车机"
                button.accessibilityTraits = .button
            } else {
                button.backgroundColor = .clear
                button.layer.borderWidth = 0.0
                button.titleLabel?.font = UIFont.systemFont(ofSize: 44.0 * s, weight: selected ? .medium : .regular)
                let normalColor = selected ? palette.white : palette.secondary
                button.setTitleColor(normalColor, for: .normal)
                button.setTitleColor(selected ? palette.white : palette.tabHighlightText, for: .highlighted)
                // Keep the reference styling even though interaction is off.
                button.setTitleColor(normalColor, for: .disabled)
                button.accessibilityTraits = selected ? [.button, .selected] : .button
                button.accessibilityLabel = titles[index] + (selected ? "，已选中" : "")
                button.accessibilityHint = "功能暂未开放"
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let layout = metrics()
        let pillHeight = bounds.height * 0.82
        let pillY = (bounds.height - pillHeight) / 2.0
        for (index, button) in buttons.enumerated() {
            if index == 0 {
                button.frame = CGRect(x: layout.pad, y: pillY,
                                      width: layout.uploadWidth, height: pillHeight)
            } else {
                button.frame = CGRect(x: layout.pad + layout.uploadWidth + layout.modeGap + CGFloat(index - 1) * layout.modeWidth,
                                      y: 0, width: layout.modeWidth, height: bounds.height)
            }
        }
        updateButtonStyles()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let layout = metrics()
        let radius = bounds.height * 0.24
        let bgPath = UIBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: radius)
        context.saveGState()
        context.addPath(bgPath.cgPath)
        context.setFillColor(palette.tab.cgColor)
        context.fillPath()
        context.restoreGState()
        context.addPath(bgPath.cgPath)
        context.setLineWidth(0.8)
        context.setStrokeColor(palette.tabBorder.cgColor)
        context.strokePath()

        // Selected pill.
        let pillH = bounds.height * 0.82
        let selectedMode = max(1, min(titles.count - 1, selectedIndex))
        let pillW = layout.modeWidth
        let pillRect = CGRect(x: layout.pad + layout.uploadWidth + layout.modeGap + CGFloat(selectedMode - 1) * layout.modeWidth,
                              y: (bounds.height - pillH) / 2.0, width: pillW, height: pillH)
        let pillPath = UIBezierPath(roundedRect: pillRect, cornerRadius: pillH * 0.26)
        context.saveGState()
        context.addPath(pillPath.cgPath)
        context.clip()
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: [palette.tabPill0.cgColor, palette.tabPill1.cgColor] as CFArray,
                                     locations: [0.0, 1.0]) {
            context.drawLinearGradient(gradient, start: CGPoint(x: pillRect.midX, y: pillRect.minY),
                                       end: CGPoint(x: pillRect.midX, y: pillRect.maxY), options: [])
        }
        context.restoreGState()
        context.addPath(pillPath.cgPath)
        context.setLineWidth(0.9)
        context.setStrokeColor(palette.tabPillBorder.cgColor)
        context.strokePath()
    }
}

// MARK: - Resumable binary file uploader

/// Moves large files over a dedicated TCP port using raw binary frames instead
/// of Base64 on the telemetry socket. Every 512 KiB frame carries its absolute
/// offset and CRC32. The car writes a frame only after its CRC matches, then
/// replies with the confirmed offset. Reconnecting sends the offer again and
/// resumes at the receiver's persisted partial-file length. A whole-file
/// SHA-256 is checked by both sides before success is reported.
final class ResumableFileUploader {
    static let carFilePort: UInt16 = 8892
    private static let frameMagic: UInt32 = 0x47504631  // "GPF1"
    // 512 KiB frames measured fastest on the real car WiFi link while still
    // giving fine-grained resume points and low CRC retransmission cost.
    private static let defaultChunkSize = 512 * 1024

    private let queue = DispatchQueue(label: "com.hait.gpsrelay.file-upload", qos: .userInitiated)
    private var finished = true
    private var onProgress: ((String, Double) -> Void)?
    private var onFinished: ((Bool, String) -> Void)?

    private var sourceURL: URL?
    private var scopedAccess = false
    private var fileHandle: FileHandle?
    private var fileName = ""
    private var fileSize: UInt64 = 0
    private var fullSHA256 = ""
    private var chunkSize = ResumableFileUploader.defaultChunkSize
    private var carHost = ""

    private var connection: NWConnection?
    private var lineBuffer = Data()
    private var offset: UInt64 = 0
    private var lastSentOffset: UInt64 = 0
    private var lastSentLength = 0
    private var awaitingAck = false
    private var watchdogGeneration = 0
    private var reconnectAttempts = 0
    private var crcRetryCount = 0
    private var isReady = false
    private var startedAt = Date()
    private var lastReportAt = Date.distantPast

    private static let crcTable: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = (value & 1) != 0 ? (0xEDB88320 ^ (value >> 1)) : (value >> 1)
        }
        return value
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var checksum: UInt32 = 0xFFFFFFFF
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for byte in raw.bindMemory(to: UInt8.self) {
                checksum = crcTable[Int((checksum ^ UInt32(byte)) & 0xFF)] ^ (checksum >> 8)
            }
        }
        return checksum ^ 0xFFFFFFFF
    }

    private static func appendUInt32(_ value: UInt32, to data: inout Data) {
        var big = value.bigEndian
        Swift.withUnsafeBytes(of: &big) { data.append(contentsOf: $0) }
    }

    private static func appendUInt64(_ value: UInt64, to data: inout Data) {
        var big = value.bigEndian
        Swift.withUnsafeBytes(of: &big) { data.append(contentsOf: $0) }
    }

    private static func safeName(_ raw: String) -> String {
        let cleaned = raw.components(separatedBy: CharacterSet(charactersIn: ":\r\n/\\"))
            .filter { !$0.isEmpty }.joined(separator: "_")
        if cleaned.isEmpty || cleaned == "." || cleaned == ".." { return "upload.bin" }
        return cleaned
    }

    /// Called on the main thread. Deliveries of progress/finish also happen on
    /// the main thread; all socket/file state stays on the private serial queue.
    func start(url: URL, carHost: String, onProgress: @escaping (String, Double) -> Void,
               onFinished: @escaping (Bool, String) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.begin(url: url, carHost: carHost, onProgress: onProgress, onFinished: onFinished)
        }
    }

    private func begin(url: URL, carHost: String, onProgress: @escaping (String, Double) -> Void,
                       onFinished: @escaping (Bool, String) -> Void) {
        finished = false
        self.sourceURL = url
        self.carHost = carHost
        self.onProgress = onProgress
        self.onFinished = onFinished
        fileName = ResumableFileUploader.safeName(url.lastPathComponent)
        chunkSize = ResumableFileUploader.defaultChunkSize
        fileSize = 0
        fullSHA256 = ""
        offset = 0
        awaitingAck = false
        reconnectAttempts = 0
        crcRetryCount = 0
        watchdogGeneration += 1
        scopedAccess = url.startAccessingSecurityScopedResource()

        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            guard let size = values.fileSize, size >= 0 else { throw NSError(domain: "GPSRelayFile", code: 1, userInfo: nil) }
            fileSize = UInt64(size)
            let handle = try FileHandle(forReadingFrom: url)
            fileHandle = handle

            // Pass 1: whole-file SHA-256, streamed in 1 MiB pieces.
            report("正在校验文件… 0%", 0.0, force: true)
            var hasher = SHA256()
            var hashedBytes: UInt64 = 0
            while true {
                guard let piece = try handle.read(upToCount: 1024 * 1024), !piece.isEmpty else { break }
                hasher.update(data: piece)
                hashedBytes += UInt64(piece.count)
                let fraction = fileSize > 0 ? Double(hashedBytes) / Double(fileSize) : 1.0
                report("正在校验文件… \(Int(fraction * 100))%", fraction * 0.04)
            }
            guard hashedBytes == fileSize else {
                finish(false, "读取文件失败：文件大小发生变化")
                return
            }
            fullSHA256 = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            try handle.seek(toOffset: 0)
            startedAt = Date()
            report("正在连接车机文件通道…", 0.04, force: true)
            openConnection()
        } catch {
            finish(false, "读取文件失败：\(error.localizedDescription)")
        }
    }

    private func report(_ message: String, _ fraction: Double, force: Bool = false) {
        let now = Date()
        if !force && now.timeIntervalSince(lastReportAt) < 0.25 { return }
        lastReportAt = now
        let progress = onProgress
        DispatchQueue.main.async { progress?(message, fraction) }
    }

    private func armWatchdog(_ seconds: TimeInterval, reason: String) {
        watchdogGeneration += 1
        let token = watchdogGeneration
        queue.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self = self, !self.finished, self.watchdogGeneration == token else { return }
            self.transientFailure(reason)
        }
    }

    private func invalidateWatchdog() {
        watchdogGeneration += 1
    }

    private func openConnection() {
        guard !finished, fileHandle != nil else { return }
        teardownConnection()
        lineBuffer.removeAll(keepingCapacity: true)
        isReady = false
        awaitingAck = false
        guard let port = NWEndpoint.Port(rawValue: ResumableFileUploader.carFilePort) else {
            finish(false, "上传失败：文件通道端口无效")
            return
        }
        let conn = NWConnection(host: NWEndpoint.Host(carHost), port: port, using: .tcp)
        connection = conn
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self = self, let conn = conn, self.connection === conn else { return }
            switch state {
            case .ready:
                self.isReady = true
                self.invalidateWatchdog()
                self.report("已连接车机文件通道…", 0.04, force: true)
                self.receiveControl(on: conn)
                self.sendOffer(on: conn)
                self.armWatchdog(30.0, reason: "等待车机响应超时")
            case .failed(let error):
                self.transientFailure("连接失败：\(error.localizedDescription)")
            case .waiting:
                self.transientFailure("等待车机文件通道")
            default:
                break
            }
        }
        conn.start(queue: queue)
        armWatchdog(8.0, reason: "连接车机文件通道超时")
    }

    private func teardownConnection() {
        invalidateWatchdog()
        awaitingAck = false
        isReady = false
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
    }

    private func sendOffer(on conn: NWConnection) {
        let offer: [String: Any] = [
            "cmd": "offer",
            "name": fileName,
            "size": NSNumber(value: fileSize),
            "sha256": fullSHA256,
            "chunk": chunkSize
        ]
        guard var payload = try? JSONSerialization.data(withJSONObject: offer) else {
            finish(false, "上传失败：无法创建文件请求")
            return
        }
        payload.append(0x0A)
        conn.send(content: payload, completion: .contentProcessed { [weak self] error in
            guard let self = self, self.connection === conn else { return }
            if let error = error { self.transientFailure("发送文件请求失败：\(error.localizedDescription)") }
        })
    }

    private func receiveControl(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self, self.connection === conn else { return }
            if let data = data, !data.isEmpty {
                self.lineBuffer.append(data)
                self.processControlLines(on: conn)
            }
            guard !self.finished, self.connection === conn else { return }
            if let error = error {
                self.transientFailure("文件通道中断：\(error.localizedDescription)")
            } else if isComplete {
                self.transientFailure("车机关闭了文件通道")
            } else {
                self.receiveControl(on: conn)
            }
        }
    }

    private func processControlLines(on conn: NWConnection) {
        let newline = Data([0x0A])
        while !finished, connection === conn, let range = lineBuffer.range(of: newline) {
            let line = lineBuffer.subdata(in: lineBuffer.startIndex..<range.lowerBound)
            lineBuffer.removeSubrange(lineBuffer.startIndex...range.lowerBound)
            guard !line.isEmpty,
                  let json = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            handleControl(json, on: conn)
        }
    }

    private func uint64(_ value: Any?) -> UInt64? {
        if let number = value as? NSNumber { return number.uint64Value }
        if let text = value as? String { return UInt64(text) }
        return nil
    }

    private func handleControl(_ json: [String: Any], on conn: NWConnection) {
        let command = (json["cmd"] as? String) ?? ""
        switch command {
        case "resume":
            guard let resumeOffset = uint64(json["offset"]), resumeOffset <= fileSize,
                  resumeOffset % UInt64(chunkSize) == 0 else {
                finish(false, "上传失败：车机返回的续传位置无效")
                return
            }
            invalidateWatchdog()
            awaitingAck = false
            offset = resumeOffset
            reconnectAttempts = 0
            crcRetryCount = 0
            if offset >= fileSize {
                // Empty file or a previously completed partial waiting only for
                // the receiver's final hash/rename confirmation.
                report("车机正在校验文件…", 1.0, force: true)
                awaitingAck = true
                armWatchdog(60.0, reason: "等待车机完成校验超时")
            } else {
                reportProgress(force: true, resumed: resumeOffset > 0)
                sendNextChunk(on: conn)
            }

        case "ack":
            guard awaitingAck, let ackOffset = uint64(json["offset"]),
                  ackOffset == lastSentOffset + UInt64(lastSentLength), ackOffset <= fileSize else {
                return
            }
            invalidateWatchdog()
            awaitingAck = false
            offset = ackOffset
            crcRetryCount = 0
            reconnectAttempts = 0
            reportProgress(force: false, resumed: false)
            if offset >= fileSize {
                report("已全部发送，车机正在校验…", 1.0, force: true)
                awaitingAck = true
                armWatchdog(60.0, reason: "等待车机完成校验超时")
            } else {
                sendNextChunk(on: conn)
            }

        case "nack":
            guard awaitingAck else { return }
            invalidateWatchdog()
            awaitingAck = false
            crcRetryCount += 1
            if crcRetryCount > 8 {
                finish(false, "上传失败：同一数据块多次校验失败，请检查 WiFi 后重试（支持断点续传）")
                return
            }
            report("数据块校验未通过，正在重发…", progressFraction, force: true)
            sendNextChunk(on: conn)

        case "done":
            let ok = (json["ok"] as? Bool) ?? false
            let savedBytes = uint64(json["savedBytes"]) ?? 0
            let savedName = (json["name"] as? String) ?? ""
            let savedSHA = ((json["sha256"] as? String) ?? "").lowercased()
            let valid = ok && savedBytes == fileSize && savedName == fileName && savedSHA == fullSHA256
            if valid {
                let elapsed = max(Date().timeIntervalSince(startedAt), 0.001)
                let megabytes = Double(fileSize) / (1024.0 * 1024.0)
                let speed = megabytes / elapsed
                finish(true, String(format: "✓ 上传完成：车机已校验并保存 %@（%llu 字节，%.1f MB/s）",
                                    fileName, fileSize, speed))
            } else {
                finish(false, "上传校验失败：车机返回的文件信息与源文件不一致")
            }

        case "error":
            let code = (json["code"] as? String) ?? "unknown"
            if code == "checksum_mismatch" {
                finish(false, "上传失败：整文件 SHA-256 校验不一致，车机已清除临时文件，请重新上传")
            } else {
                finish(false, "上传失败：车机保存失败（\(code)）")
            }

        default:
            break
        }
    }

    private var progressFraction: Double {
        return fileSize > 0 ? Double(offset) / Double(fileSize) : 0.0
    }

    private func reportProgress(force: Bool, resumed: Bool) {
        let percent = Int(progressFraction * 100.0)
        let elapsed = max(Date().timeIntervalSince(startedAt), 0.001)
        let megabytes = Double(offset) / (1024.0 * 1024.0)
        let speed = megabytes / elapsed
        let prefix = resumed ? "断点续传中" : "上传中"
        let text = String(format: "%@：%@ %d%% · %.1f MB/s · 支持断点续传", prefix, fileName, percent, speed)
        report(text, 0.04 + progressFraction * 0.96, force: force)
    }

    private func sendNextChunk(on conn: NWConnection) {
        guard !finished, connection === conn, let handle = fileHandle else { return }
        guard offset < fileSize else {
            awaitingAck = true
            report("已全部发送，车机正在校验…", 1.0, force: true)
            armWatchdog(60.0, reason: "等待车机完成校验超时")
            return
        }
        let remaining = fileSize - offset
        let length = Int(min(UInt64(chunkSize), remaining))
        do {
            try handle.seek(toOffset: offset)
            var payload = Data(capacity: length)
            while payload.count < length {
                guard let piece = try handle.read(upToCount: length - payload.count), !piece.isEmpty else { break }
                payload.append(piece)
            }
            guard payload.count == length else {
                finish(false, "读取文件失败：数据长度不足")
                return
            }
            let checksum = ResumableFileUploader.crc32(payload)
            var frame = Data(capacity: 20 + length)
            ResumableFileUploader.appendUInt32(ResumableFileUploader.frameMagic, to: &frame)
            ResumableFileUploader.appendUInt64(offset, to: &frame)
            ResumableFileUploader.appendUInt32(UInt32(length), to: &frame)
            ResumableFileUploader.appendUInt32(checksum, to: &frame)
            frame.append(payload)

            lastSentOffset = offset
            lastSentLength = length
            awaitingAck = true
            armWatchdog(45.0, reason: "等待车机确认数据块超时")
            conn.send(content: frame, completion: .contentProcessed { [weak self] error in
                guard let self = self, self.connection === conn else { return }
                if let error = error {
                    self.transientFailure("发送数据失败：\(error.localizedDescription)")
                }
            })
        } catch {
            finish(false, "读取文件失败：\(error.localizedDescription)")
        }
    }

    private func transientFailure(_ reason: String) {
        guard !finished else { return }
        teardownConnection()
        reconnectAttempts += 1
        if reconnectAttempts > 6 {
            finish(false, "上传中断：\(reason)。车机已保留临时文件，重新点击上传可从断点继续")
            return
        }
        let percent = Int(progressFraction * 100.0)
        report("连接中断，正在自动续传…（\(percent)% 已确认，第 \(reconnectAttempts) 次重连）", progressFraction, force: true)
        queue.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self = self, !self.finished else { return }
            self.openConnection()
        }
    }

    private func finish(_ success: Bool, _ message: String) {
        guard !finished else { return }
        finished = true
        teardownConnection()
        if let handle = fileHandle { try? handle.close() }
        fileHandle = nil
        if scopedAccess, let url = sourceURL {
            url.stopAccessingSecurityScopedResource()
        }
        scopedAccess = false
        let callback = onFinished
        onFinished = nil
        onProgress = nil
        DispatchQueue.main.async { callback?(success, message) }
    }
}

// MARK: - Relay view controller

final class RelayViewController: UIViewController, CLLocationManagerDelegate {
    static let relayVersion = "v2.31"
    static let relayTCPPort: NWEndpoint.Port = 8888
    static let relayPortText = "8888"

    // Dashboard views.
    private let dashboardCard = DashboardCardView()
    private let tabBar = ModeTabBar()
    private let toastLabel = UILabel()
    private var selectedDemoMode: DemoDriveMode = .cruise
    private var toastHideWorkItem: DispatchWorkItem?
    private var serverStateText = "启动中…"
    // Resumable file upload uses its own binary TCP port, so the GPS relay
    // socket keeps flowing while a large file is transferred.
    private let fileUploader = ResumableFileUploader()
    private var isFileUploadActive = false
    private var lastCarIP: String?
    private var carReceiveBuffers: [ObjectIdentifier: Data] = [:]

    private var palette: DashboardPalette { DashboardPalette(traitCollection) }

    // MARK: Core
    let locManager = CLLocationManager()
    var lastHeading: Double = -1.0
    var lastHeadingAcc: Double = -1.0
    var uploadProgressLabel: UILabel!
    var filePicker: UIDocumentPickerViewController?
    var listener: NWListener?
    var udpListener: NWListener?
    var connections: [NWConnection] = []
    var lastCarSpeed: Double = 0.0
    var lastCarRxTs: TimeInterval = 0
    // Event-driven compass push: Core Location heading callbacks are forwarded
    // immediately (max ~20 Hz) instead of waiting for the 0.5 s GPS timer.
    private var lastPositionBroadcastAt: TimeInterval = 0
    private var headingBroadcastWork: DispatchWorkItem?
    private var headingBroadcastGeneration = 0

    // Optional telemetry beyond the existing speed + gyroZ protocol. Missing
    // keys stay honest ("--") while the speed remains live.
    private var lastCarRPM: Double?
    private var lastCarGear: String?
    private var lastCarFuelPercent: Double?
    private var lastCarFuelEstimated: Bool = false
    private var lastCarRangeKm: Double?
    private var lastCarVoltage: Double?

    // MARK: Lifecycle

    override var preferredStatusBarStyle: UIStatusBarStyle {
        palette.useLight ? .darkContent : .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = palette.background
        buildUI()

        locManager.delegate = self
        locManager.desiredAccuracy = kCLLocationAccuracyBest
        locManager.distanceFilter = kCLDistanceFilterNone
        locManager.activityType = .otherNavigation
        locManager.allowsBackgroundLocationUpdates = true
        locManager.pausesLocationUpdatesAutomatically = false
        if locManager.authorizationStatus == .notDetermined {
            locManager.requestWhenInUseAuthorization()
        }
        locManager.startUpdatingLocation()
        // 1° resolution makes small turns visible while rejecting sensor jitter.
        locManager.headingFilter = 1
        locManager.startUpdatingHeading()

        startServer()
        startDiscoveryListener()

        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.broadcastPosition()
            self?.refreshUI()
        }
        Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.pruneDeadConnections()
        }
        refreshUI()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = view.bounds
        guard bounds.width > 1, bounds.height > 1 else { return }
        let contentWidth = min(bounds.width, 500.0)
        let u = contentWidth / 1044.0
        let offsetX = (bounds.width - contentWidth) / 2.0
        let safe = view.safeAreaInsets

        let margin = max(16.0, 52.5 * u)
        let tabHeight = max(48.0, 106.0 * u)
        let tabBottom = bounds.height - safe.bottom - max(3.0, 6.0 * u)
        let tabY = tabBottom - tabHeight
        let cardX = offsetX + margin
        let cardW = min(bounds.width - 2.0 * max(12.0, margin), contentWidth - 2.0 * margin)
        // No caption above the card anymore: start just below the safe area.
        let cardTop = safe.top + max(8.0, 20.0 * u)
        let cardBottom = tabY - max(4.0, 12.0 * u)
        let cardH = max(240.0, cardBottom - cardTop)

        dashboardCard.frame = CGRect(x: cardX, y: cardTop, width: cardW, height: cardH)
        tabBar.frame = CGRect(x: cardX, y: tabY, width: cardW, height: tabHeight)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle else { return }
        guard isViewLoaded else { return }
        view.backgroundColor = palette.background
        setNeedsStatusBarAppearanceUpdate()
        refreshUI()
    }

    // MARK: UI construction

    private func buildUI() {
        view.addSubview(dashboardCard)

        tabBar.selectedIndex = selectedDemoMode.rawValue
        tabBar.onSelect = { [weak self] index in
            guard let self = self else { return }
            if index == 0 {
                self.pickFile()
                return
            }
            guard let mode = DemoDriveMode(rawValue: index) else { return }
            self.selectedDemoMode = mode
            self.refreshUI()
            if self.isLiveTelemetry(now: Date().timeIntervalSince1970) {
                self.showToast("当前优先显示车机实时车速；断开后将预览「\(mode.title)」")
            }
        }
        view.addSubview(tabBar)

        uploadProgressLabel = UILabel()
        uploadProgressLabel.font = .systemFont(ofSize: 13)
        uploadProgressLabel.textColor = palette.secondary
        uploadProgressLabel.textAlignment = .center
        uploadProgressLabel.text = ""
        uploadProgressLabel.numberOfLines = 0

        toastLabel.numberOfLines = 0
        toastLabel.textAlignment = .center
        toastLabel.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        toastLabel.textColor = .white
        toastLabel.clipsToBounds = true
        toastLabel.isHidden = true
        toastLabel.accessibilityIdentifier = "toastLabel"
        view.addSubview(toastLabel)
    }

    private func showToast(_ message: String) {
        guard isViewLoaded, !message.isEmpty else { return }
        toastHideWorkItem?.cancel()
        toastLabel.layer.removeAllAnimations()
        toastLabel.text = message
        toastLabel.backgroundColor = palette.useLight ? dashColor(0x1F353D, alpha: 0.96) : dashColor(0x26343D, alpha: 0.96)
        let maxWidth = max(120.0, view.bounds.width - 72.0)
        let textSize = toastLabel.sizeThatFits(CGSize(width: maxWidth - 32.0, height: CGFloat.greatestFiniteMagnitude))
        let width = min(maxWidth, textSize.width + 32.0)
        let height = textSize.height + 18.0
        let anchorY = tabBar.frame.minY > 0 ? tabBar.frame.minY : view.bounds.height - 80.0
        toastLabel.frame = CGRect(x: view.bounds.midX - width / 2.0, y: max(8.0, anchorY - height - 12.0),
                                  width: width, height: height)
        toastLabel.layer.cornerRadius = min(14.0, height / 2.0)
        toastLabel.alpha = 1.0
        toastLabel.isHidden = false
        view.bringSubviewToFront(toastLabel)
        let work = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.25, animations: { self?.toastLabel.alpha = 0.0 },
                           completion: { _ in self?.toastLabel.isHidden = true })
        }
        toastHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: work)
    }

    private func showUploadMessage(_ message: String) {
        uploadProgressLabel.text = message
        showToast(message)
    }

    // MARK: Connection state and dashboard refresh

    private func isLiveTelemetry(now: TimeInterval) -> Bool {
        return !connections.isEmpty && lastCarRxTs > 0 && now - lastCarRxTs < 10.0
    }

    private func currentGPSAccuracy() -> Double? {
        guard let loc = locManager.location, loc.coordinate.latitude != 0,
              loc.horizontalAccuracy.isFinite, loc.horizontalAccuracy > 0 else { return nil }
        return loc.horizontalAccuracy
    }

    private func currentGPSCoordinates() -> (latitude: Double, longitude: Double)? {
        guard let loc = locManager.location, loc.coordinate.latitude != 0,
              loc.coordinate.latitude.isFinite, loc.coordinate.longitude.isFinite else { return nil }
        return (loc.coordinate.latitude, loc.coordinate.longitude)
    }

    private func currentHeading(for location: CLLocation? = nil) -> Double? {
        if let loc = location ?? locManager.location, loc.course.isFinite, loc.course >= 0 {
            return loc.course
        }
        if lastHeading.isFinite, lastHeading >= 0 { return lastHeading }
        return nil
    }

    private func liveSnapshot() -> DashboardSnapshot {
        let speed = lastCarSpeed.isFinite ? max(0.0, lastCarSpeed) : nil
        // v2.29: bridge supplies live rpm / gear / range / voltage. Keep them
        // optional so an unavailable channel is displayed as unknown, not zero.
        return DashboardSnapshot(speedKmh: speed, rpm: lastCarRPM, gear: lastCarGear,
                                 fuelPercent: lastCarFuelPercent, fuelPercentEstimated: lastCarFuelEstimated,
                                 rangeKm: lastCarRangeKm,
                                 batteryVoltage: lastCarVoltage,
                                 gpsAccuracyMeters: currentGPSAccuracy(),
                                 headingDegrees: currentHeading(),
                                 gpsLatitude: nil, gpsLongitude: nil,
                                 portText: RelayViewController.relayPortText, localIPText: "",
                                 connectionText: "已连接", isConnected: true, isOnline: true)
    }

    func refreshUI() {
        guard isViewLoaded else { return }
        let currentPalette = palette
        let now = Date().timeIntervalSince1970
        let connected = !connections.isEmpty
        let live = isLiveTelemetry(now: now)
        var snapshot = live ? liveSnapshot() : DashboardSnapshot.standby()
        // Connection state and the lower three metrics always describe the
        // real phone/relay, independent of the preview mode above.
        snapshot.gpsAccuracyMeters = currentGPSAccuracy()
        snapshot.headingDegrees = currentHeading()
        if let coordinate = currentGPSCoordinates() {
            snapshot.gpsLatitude = coordinate.latitude
            snapshot.gpsLongitude = coordinate.longitude
        } else {
            snapshot.gpsLatitude = nil
            snapshot.gpsLongitude = nil
        }
        snapshot.portText = RelayViewController.relayPortText
        snapshot.localIPText = getLocalIp()
        snapshot.isConnected = connected
        snapshot.connectionText = connected ? "已连接" : "已经断开"
        dashboardCard.apply(snapshot)
        view.backgroundColor = currentPalette.background
        if tabBar.selectedIndex != selectedDemoMode.rawValue {
            tabBar.selectedIndex = selectedDemoMode.rawValue
        }
    }

    // MARK: Numeric helpers for optional telemetry

    private func numericValue(in json: [String: Any], keys: [String]) -> Double? {
        for key in keys {
            if let number = json[key] as? NSNumber {
                let value = number.doubleValue
                if value.isFinite { return value }
            } else if let text = json[key] as? String, let value = Double(text), value.isFinite {
                return value
            }
        }
        return nil
    }

    private func gearValue(in json: [String: Any]) -> String? {
        for key in ["gear", "gearText", "gear_text", "gearLabel", "档位"] {
            if let text = json[key] as? String {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            } else if let number = json[key] as? NSNumber {
                return String(format: "%.0f", number.doubleValue)
            }
        }
        return nil
    }

    // MARK: Local IP

    func getLocalIp() -> String {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&ifaddr) == 0 {
            var ptr = ifaddr
            while let p = ptr {
                let iface = p.pointee
                if let sa = iface.ifa_addr,
                   (iface.ifa_flags & UInt32(IFF_UP)) == UInt32(IFF_UP),
                   Int32(sa.pointee.sa_family) == AF_INET,
                   let name = String(validatingUTF8: iface.ifa_name),
                   !name.hasPrefix("lo") {
                    var addr = UnsafeRawPointer(sa).load(as: sockaddr_in.self)
                    if addr.sin_addr.s_addr != INADDR_ANY {
                        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                        if inet_ntop(AF_INET, &addr.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil {
                            let s = String(cString: buf)
                            if !s.hasPrefix("127.") {
                                if name.hasPrefix("en") {
                                    address = s
                                } else if address == nil {
                                    address = s
                                }
                            }
                        }
                    }
                }
                ptr = p.pointee.ifa_next
            }
            freeifaddrs(ifaddr)
        }
        return address ?? "未获取到（检查 WiFi）"
    }

    // MARK: TCP server

    func startServer() {
        do {
            listener = try NWListener(using: .tcp, on: RelayViewController.relayTCPPort)
            listener?.stateUpdateHandler = { [weak self] state in
                guard let self = self else { return }
                switch state {
                case .ready:
                    self.serverStateText = "中继就绪（端口 \(RelayViewController.relayPortText)）"
                case .failed(let error):
                    self.serverStateText = "启动失败：\(error.localizedDescription)"
                case .cancelled:
                    self.serverStateText = "中继已停止"
                default:
                    break
                }
                self.refreshUI()
            }
            listener?.newConnectionHandler = { [weak self] conn in
                self?.handleConnection(conn)
            }
            listener?.start(queue: .main)
        } catch {
            serverStateText = "启动失败：\(error.localizedDescription)"
            refreshUI()
        }
    }

    func handleConnection(_ conn: NWConnection) {
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self = self, let conn = conn else { return }
            switch state {
            case .ready:
                // Only a genuinely ready TCP connection counts as connected.
                if !self.connections.contains(where: { $0 === conn }) {
                    self.connections.append(conn)
                }
                self.carReceiveBuffers[ObjectIdentifier(conn)] = Data()
                self.refreshUI()
                self.receiveData(on: conn)
            case .failed, .cancelled:
                self.connections.removeAll { $0 === conn }
                self.carReceiveBuffers.removeValue(forKey: ObjectIdentifier(conn))
                self.refreshUI()
            default:
                break
            }
        }
        conn.start(queue: .main)
    }

    func receiveData(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, _ in
            guard let self = self else { return }
            if let data = data, !data.isEmpty {
                self.consumeCarData(data, from: conn)
            }
            if !isComplete {
                self.receiveData(on: conn)
            } else {
                self.connections.removeAll { $0 === conn }
                self.carReceiveBuffers.removeValue(forKey: ObjectIdentifier(conn))
                self.refreshUI()
            }
        }
    }

    /// The car sends newline-delimited JSON. Buffer until '\n' so telemetry can
    /// never be lost when TCP coalesces or splits messages.
    private func consumeCarData(_ data: Data, from conn: NWConnection) {
        let key = ObjectIdentifier(conn)
        var buffer = carReceiveBuffers[key] ?? Data()
        buffer.append(data)
        let newline = Data([0x0A])
        while let range = buffer.range(of: newline) {
            let line = buffer.subdata(in: buffer.startIndex..<range.lowerBound)
            buffer.removeSubrange(buffer.startIndex...range.lowerBound)
            guard !line.isEmpty,
                  let json = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            handleMessage(json)
        }
        carReceiveBuffers[key] = buffer
    }

    func handleMessage(_ json: [String: Any]) {
        lastCarRxTs = Date().timeIntervalSince1970
        if let speed = numericValue(in: json, keys: ["speed"]) {
            lastCarSpeed = max(0.0, speed)
        }
        lastCarRPM = numericValue(in: json, keys: ["rpm", "engineRpm", "engine_rpm"])
        lastCarGear = gearValue(in: json)
        lastCarFuelPercent = numericValue(in: json, keys: ["fuelLevel", "fuel_level", "fuelPercent", "fuel_percent"])
        if let estimated = json["fuelEstimated"] as? Bool {
            lastCarFuelEstimated = estimated
        } else if let number = json["fuelEstimated"] as? NSNumber {
            lastCarFuelEstimated = number.boolValue
        } else {
            lastCarFuelEstimated = false
        }
        lastCarRangeKm = numericValue(in: json, keys: ["range", "rangeKm", "range_km", "remainingRange"])
        lastCarVoltage = numericValue(in: json, keys: ["voltage", "batteryVoltage", "battery_voltage", "carVoltage"])
        if let carIP = json["carIp"] as? String, !carIP.isEmpty {
            lastCarIP = carIP
        }
        refreshUI()
        broadcastPosition()
    }

    func pruneDeadConnections() {
        let now = Date().timeIntervalSince1970
        if lastCarRxTs > 0 && now - lastCarRxTs > 10 {
            for connection in connections {
                connection.cancel()
                carReceiveBuffers.removeValue(forKey: ObjectIdentifier(connection))
            }
            connections.removeAll()
            lastCarRxTs = 0
            refreshUI()
        }
    }

    // MARK: UDP discovery

    func startDiscoveryListener() {
        do {
            let params = NWParameters.udp
            udpListener = try NWListener(using: params, on: 8889)
            udpListener?.newConnectionHandler = { [weak self] conn in
                conn.stateUpdateHandler = { [weak self] state in
                    if case .ready = state {
                        self?.receiveDiscovery(conn)
                    }
                }
                conn.start(queue: .main)
            }
            udpListener?.start(queue: .main)
        } catch {
            print("udp listener error: \(error)")
        }
    }

    func receiveDiscovery(_ conn: NWConnection) {
        conn.receiveMessage { [weak self] data, _, _, error in
            guard let self = self else { return }
            if let d = data,
               let text = String(data: d, encoding: .utf8),
               text.contains("GPSRELAY-DISCOVER") {
                let reply = "GPSRELAY-HERE".data(using: .utf8)
                conn.send(content: reply, completion: .contentProcessed { _ in })
            }
            if error == nil {
                self.receiveDiscovery(conn)
            }
        }
    }

    // MARK: GPS broadcast

    func broadcastPosition() {
        guard !connections.isEmpty else { return }
        guard let loc = locManager.location, loc.coordinate.latitude != 0 else { return }
        // Any regular broadcast already carries the latest heading. Invalidate
        // a pending trailing compass push so it cannot send a duplicate.
        headingBroadcastGeneration += 1
        headingBroadcastWork = nil
        lastPositionBroadcastAt = Date().timeIntervalSince1970

        let response: [String: Any] = [
            "lat": loc.coordinate.latitude,
            "lon": loc.coordinate.longitude,
            "bearing": loc.course >= 0 ? loc.course : -1,
            "heading": lastHeading,
            "hacc": lastHeadingAcc,
            "accuracy": loc.horizontalAccuracy,
            "speed": lastCarSpeed,
            "ver": RelayViewController.relayVersion,
            "ts": Int(loc.timestamp.timeIntervalSince1970 * 1000),
            "fixMs": Int(Date().timeIntervalSince1970 * 1000)
        ]

        if let data = try? JSONSerialization.data(withJSONObject: response) {
            for conn in connections {
                conn.send(content: data, completion: .contentProcessed { _ in })
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // The dashboard is refreshed by the 0.5 s timer; this callback keeps
        // the latest CLLocation hot for the relay and the details sheet.
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        if newHeading.trueHeading >= 0 {
            lastHeading = newHeading.trueHeading
        } else if newHeading.headingAccuracy >= 0 {
            lastHeading = newHeading.magneticHeading
        }
        lastHeadingAcc = newHeading.headingAccuracy
        // Compass data is independent of GPS speed. Push it on the event itself
        // rather than waiting for the telemetry timer; still require a usable
        // magnetic/true heading and accuracy (the car rejects hacc <=0 or >=30).
        guard lastHeading >= 0, lastHeadingAcc > 0, lastHeadingAcc < 30 else { return }
        broadcastHeadingSoon()
    }

    /// Coalesces rapid Core Location callbacks to at most ~20 updates/second.
    /// A trailing update is scheduled so the final direction after a quick turn
    /// is never lost even when callbacks arrive faster than the minimum gap.
    private func broadcastHeadingSoon() {
        guard !connections.isEmpty else { return }
        guard let loc = locManager.location, loc.coordinate.latitude != 0 else { return }
        let minimumGap: TimeInterval = 0.05
        let now = Date().timeIntervalSince1970
        let wait = minimumGap - (now - lastPositionBroadcastAt)
        if wait <= 0 {
            broadcastPosition()
            return
        }
        guard headingBroadcastWork == nil else { return }
        let generation = headingBroadcastGeneration
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.headingBroadcastGeneration == generation else { return }
            self.headingBroadcastWork = nil
            self.broadcastPosition()
        }
        headingBroadcastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Permission state is surfaced in the details sheet.
    }

    func degToDir(_ deg: Double) -> String {
        return dashDirectionName(deg)
    }

    // MARK: File upload to head unit (resumable binary channel)

    @objc func pickFile() {
        guard !isFileUploadActive else {
            showToast("正在上传文件，请稍候…")
            return
        }
        guard !connections.isEmpty else {
            showToast("未连接车机，无法上传")
            return
        }
        guard let host = lastCarIP, !host.isEmpty else {
            showToast("车机端未上报文件通道地址，请把车机端升级到最新版")
            return
        }
        filePicker = UIDocumentPickerViewController(documentTypes: ["public.data"], in: .import)
        filePicker?.delegate = self
        if let picker = filePicker {
            present(picker, animated: true)
        }
    }
}

extension RelayViewController: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        uploadFile(url)
    }

    private func uploadFile(_ url: URL) {
        guard !isFileUploadActive else {
            showUploadMessage("正在上传文件，请稍候…")
            return
        }
        guard !connections.isEmpty else {
            showUploadMessage("未连接车机，无法上传")
            return
        }
        guard let host = lastCarIP, !host.isEmpty else {
            showUploadMessage("上传失败：车机端未上报文件通道地址，请升级车机端")
            return
        }
        isFileUploadActive = true
        fileUploader.start(url: url, carHost: host, onProgress: { [weak self] message, _ in
            self?.showUploadMessage(message)
        }, onFinished: { [weak self] _, message in
            guard let self = self else { return }
            self.isFileUploadActive = false
            self.showUploadMessage(message)
        })
    }
}

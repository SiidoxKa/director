import ARKit
import SwiftUI

// Sun tracker: the live camera with the selected day's sun path, the March
// equinox and both solstices, hour markers, a compass horizon and a time
// scrubber. The overlay is drawn in 2D from per-frame ARKit projections.
struct SkyARView: View {
    let latitude: Double
    let longitude: Double
    let timeZone: TimeZone
    var name: String?
    @State private var date: Date
    @State private var offset = 0.0
    @State private var dragStart: Double?
    @State private var visible = Set(SunTrack.Kind.allCases)
    @State private var track: SunTrack
    @StateObject private var projector = SkyProjector()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.directorTheme) private var theme

    init(date: Date, latitude: Double, longitude: Double, timeZone: TimeZone, name: String? = nil) {
        self.latitude = latitude
        self.longitude = longitude
        self.timeZone = timeZone
        self.name = name
        _date = State(initialValue: date)
        _track = State(
            initialValue: SunTrack.build(date: date, latitude: latitude, longitude: longitude, timeZone: timeZone))
    }

    var body: some View {
        ZStack {
            if ARWorldTrackingConfiguration.isSupported {
                SkyCamera(projector: projector).ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
                ContentUnavailableView(
                    "AR is unavailable", systemImage: "arkit",
                    description: Text("Use a supported physical iPhone for sky paths.")
                ).foregroundStyle(.white)
            }
            SkyOverlayCanvas(overlay: projector.overlay).ignoresSafeArea().allowsHitTesting(false)
            // Dragging sideways corrects compass error against the real sun.
            Color.clear.contentShape(Rectangle()).ignoresSafeArea()
                .gesture(
                    DragGesture(minimumDistance: 4).onChanged { value in
                        let start = dragStart ?? offset
                        dragStart = start
                        offset = (start + value.translation.width * 0.08).rounded(toPlaces: 1)
                    }.onEnded { _ in dragStart = nil }
                )
                .accessibilityHidden(true)
            if let turn = projector.overlay.sunTurn { turnHint(turn) }
            VStack(spacing: 0) {
                topBar
                Spacer()
                panel
            }
        }
        .statusBarHidden(false)
        .preferredColorScheme(.dark)
        .onAppear { configure() }
        .onChange(of: date) { old, new in
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = timeZone
            if !cal.isDate(old, inSameDayAs: new) {
                track = SunTrack.build(date: new, latitude: latitude, longitude: longitude, timeZone: timeZone)
            }
            configure()
        }
        .onChange(of: offset) { _, _ in configure() }
        .sensoryFeedback(.selection, trigger: Int(date.timeIntervalSince1970 / 3600))
        .sensoryFeedback(.selection, trigger: visible)
        // A tick per whole degree of compass correction, and a firm one on reset.
        .sensoryFeedback(trigger: Int(offset.rounded())) { _, new in new == 0 ? .impact(weight: .medium) : .selection }
        .onChange(of: visible) { _, _ in configure() }
    }

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal
    }
    private var sun: SkyPosition { Astro.sun(date, latitude: latitude, longitude: longitude) }
    private var plan: DayPlan {
        DayPlanCache.plan(date: date, latitude: latitude, longitude: longitude, timeZone: timeZone)
    }
    private func configure() {
        projector.configure(
            track: track, sun: sun, moon: Lunar.position(date, latitude: latitude, longitude: longitude),
            offset: offset, visible: visible, timeZone: timeZone)
    }

    private var topBar: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name ?? String(localized: "Sun tracker"))
                    .font(.system(.title3, design: .rounded).weight(.semibold)).lineLimit(1)
                if let status = projector.status {
                    Text(status).font(.caption).foregroundStyle(.white.opacity(0.8))
                } else if let heading = projector.overlay.heading {
                    Text("Facing \(Int(heading.rounded()))°").font(.caption).monospacedDigit()
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            Spacer()
            Button {
                offset = 0
            } label: {
                Label {
                    Text(verbatim: String(format: "Δ %+.1f°", offset)).monospacedDigit()
                } icon: {
                    Image(systemName: "hand.draw")
                }.font(.footnote.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 40)
                    .background(.white.opacity(0.16), in: Capsule())
            }.buttonStyle(.plain).accessibilityLabel("Compass correction")
                .accessibilityValue(String(format: "%.1f°", offset)).accessibilityHint("Resets the correction")
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 40, height: 40)
                    .background(.white.opacity(0.16), in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("Done")
        }
        .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 10)
        .background(.ultraThinMaterial.opacity(0.95))
        .background(.black.opacity(0.25))
    }

    private var panel: some View {
        VStack(spacing: 14) {
            HStack {
                stepButton("chevron.left", label: "Previous day", days: -1)
                Spacer()
                VStack(spacing: 2) {
                    Text(date, format: .dateTime.day().month(.abbreviated).year())
                        .font(.system(.title3, design: .rounded).weight(.semibold))
                    Text(date, format: .dateTime.hour().minute()).font(.system(.headline, design: .rounded))
                        .monospacedDigit()
                }.environment(\.timeZone, timeZone)
                Spacer()
                stepButton("chevron.right", label: "Next day", days: 1)
            }
            VStack(spacing: 4) {
                Slider(
                    value: Binding(get: { minutes }, set: { setMinutes($0) }), in: 0...1439, step: 5
                ).tint(SkyOverlayCanvas.color(.day)).accessibilityLabel("Time of day")
                HStack {
                    ForEach([0, 3, 6, 9, 12, 15, 18, 21], id: \.self) { hour in
                        Text(verbatim: String(format: "%02d", hour)).font(.caption2).monospacedDigit()
                            .foregroundStyle(.white.opacity(0.6))
                        if hour != 21 { Spacer(minLength: 0) }
                    }
                }
            }
            HStack(alignment: .top) {
                readout("Elevation", String(format: "%.1f°", sun.elevation))
                readout("Azimuth", String(format: "%.1f°", sun.azimuth))
                readout("Sunrise", time("Sunrise"))
                readout("Sunset", time("Sunset"))
            }
            HStack(spacing: 8) {
                legend(.day, "Selected day")
                legend(.equinox, "Mar 20")
                legend(.juneSolstice, "Jun 21")
                legend(.decemberSolstice, "Dec 21")
                Spacer(minLength: 0)
                Button {
                    date = Date()
                } label: {
                    Image(systemName: "clock.arrow.circlepath").font(.title3).frame(width: 40, height: 40)
                }.accessibilityLabel("Now")
            }
        }
        .foregroundStyle(.white).padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 8)
        .background(.ultraThinMaterial, in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
        .background(.black.opacity(0.35), in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
        .ignoresSafeArea(edges: .bottom)
    }

    private var minutes: Double {
        let start = calendar.startOfDay(for: date)
        return min(1439, max(0, date.timeIntervalSince(start) / 60))
    }
    private func setMinutes(_ value: Double) {
        date = calendar.startOfDay(for: date).addingTimeInterval(value * 60)
    }
    private func stepButton(_ symbol: String, label: LocalizedStringKey, days: Int) -> some View {
        Button {
            date = calendar.date(byAdding: .day, value: days, to: date) ?? date
        } label: {
            Image(systemName: symbol).font(.title2.weight(.semibold)).frame(width: 44, height: 44)
        }.accessibilityLabel(label)
    }
    private func time(_ event: String) -> String {
        guard let date = plan.sunEvents.first(where: { $0.name == event })?.date else { return "—" }
        return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone))
    }
    private func readout(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.white.opacity(0.65))
            Text(verbatim: value).font(.system(.headline, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText()).animation(.snappy, value: value)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    private func legend(_ kind: SunTrack.Kind, _ title: LocalizedStringKey) -> some View {
        Button {
            if visible.contains(kind) { visible.remove(kind) } else { visible.insert(kind) }
        } label: {
            HStack(spacing: 4) {
                Circle().fill(SkyOverlayCanvas.color(kind)).frame(width: 8, height: 8)
                Text(title).font(.caption2.weight(.semibold))
            }.padding(.horizontal, 8).frame(minHeight: 28)
                .background(.white.opacity(visible.contains(kind) ? 0.16 : 0.04), in: Capsule())
                .opacity(visible.contains(kind) ? 1 : 0.5)
        }.buttonStyle(.plain).accessibilityAddTraits(visible.contains(kind) ? .isSelected : [])
    }
    private func turnHint(_ turn: Double) -> some View {
        HStack {
            if turn > 0 { Spacer() }
            Label {
                Text("Sun \(Int(abs(turn).rounded()))°")
            } icon: {
                Image(systemName: turn > 0 ? "arrow.right" : "arrow.left")
            }.font(.footnote.weight(.bold)).foregroundStyle(SkyOverlayCanvas.color(.day)).padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(SkyOverlayCanvas.color(.day).opacity(0.6), lineWidth: 1))
            if turn < 0 { Spacer() }
        }.padding(.horizontal, 16).allowsHitTesting(false)
    }
}

// Draws the projected sky. Colours follow the usual sun-path convention:
// selected day yellow, equinox green, June solstice red, December blue.
struct SkyOverlayCanvas: View {
    let overlay: SkyOverlay
    static func color(_ kind: SunTrack.Kind) -> Color {
        switch kind {
        case .day: Color(hex: 0xFFD60A)
        case .equinox: Color(hex: 0x30D158)
        case .juneSolstice: Color(hex: 0xFF453A)
        case .decemberSolstice: Color(hex: 0x64D2FF)
        }
    }
    var body: some View {
        Canvas { context, _ in
            for line in overlay.horizon {
                context.stroke(polyline(line), with: .color(.black.opacity(0.25)), lineWidth: 4)
                context.stroke(polyline(line), with: .color(.white.opacity(0.7)), lineWidth: 1.5)
            }
            for bearing in overlay.bearings {
                let cardinal = bearing.label.count <= 2 && !bearing.label.hasSuffix("°")
                chip(
                    &context, bearing.label, at: CGPoint(x: bearing.point.x, y: bearing.point.y + 16), bold: cardinal,
                    fill: cardinal ? .white : .black.opacity(0.45), ink: cardinal ? .black : .white.opacity(0.85))
            }
            for track in overlay.tracks {
                let color = Self.color(track.kind)
                let day = track.kind == .day
                let width: CGFloat = day ? 3.5 : 2
                for segment in track.night {
                    context.stroke(
                        polyline(segment), with: .color(color.opacity(0.5)),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [1, 6]))
                }
                for segment in track.segments {
                    // A soft dark halo keeps thin coloured paths readable over bright sky.
                    context.stroke(
                        polyline(segment), with: .color(.black.opacity(0.28)),
                        style: StrokeStyle(lineWidth: width + 3, lineCap: .round, lineJoin: .round))
                    context.stroke(
                        polyline(segment), with: .color(color.opacity(day ? 1 : 0.8)),
                        style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                }
                // Sunrise and sunset sit on the horizon: a half sun with an up or down arrow.
                for event in track.horizonEvents {
                    let r: CGFloat = day ? 9 : 6
                    var half = Path()
                    half.addArc(
                        center: event.point, radius: r, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                    half.closeSubpath()
                    context.fill(half, with: .color(color))
                    let arrow = event.rising ? "↑ " : "↓ "
                    chip(
                        &context, arrow + event.label, at: CGPoint(x: event.point.x, y: event.point.y - r - 14),
                        bold: day, fill: day ? color : .black.opacity(0.5), ink: day ? .black : color)
                }
                for marker in track.markers {
                    let r: CGFloat = day ? 5 : 2.5
                    let dot = CGRect(x: marker.point.x - r, y: marker.point.y - r, width: 2 * r, height: 2 * r)
                    context.fill(Path(ellipseIn: dot), with: .color(day ? .white : color))
                    if day {
                        context.stroke(Path(ellipseIn: dot), with: .color(color), lineWidth: 2)
                    }
                    if !marker.label.isEmpty {
                        chip(&context, marker.label, at: CGPoint(x: marker.point.x + r + 6, y: marker.point.y), leading: true)
                    }
                }
            }
            if let moon = overlay.moon {
                context.fill(
                    Path(ellipseIn: CGRect(x: moon.x - 10, y: moon.y - 10, width: 20, height: 20)),
                    with: .color(.white.opacity(0.9)))
            }
            if let sun = overlay.sun {
                // A warm glow around the disc, then the disc with a white rim.
                let glow = CGRect(x: sun.x - 40, y: sun.y - 40, width: 80, height: 80)
                context.fill(
                    Path(ellipseIn: glow),
                    with: .radialGradient(
                        Gradient(colors: [Self.color(.day).opacity(0.55), Self.color(.day).opacity(0)]),
                        center: sun, startRadius: 12, endRadius: 40))
                let disc = CGRect(x: sun.x - 16, y: sun.y - 16, width: 32, height: 32)
                context.fill(Path(ellipseIn: disc), with: .color(Self.color(.day)))
                context.stroke(Path(ellipseIn: disc), with: .color(.white), lineWidth: 2.5)
            }
        }
    }
    private func polyline(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        return path
    }
    private func chip(
        _ context: inout GraphicsContext, _ text: String, at point: CGPoint, bold: Bool = false, leading: Bool = false,
        fill: Color = .black.opacity(0.5), ink: Color = .white
    ) {
        let resolved = context.resolve(
            Text(verbatim: text).font(.system(size: 11, weight: bold ? .bold : .semibold, design: .rounded))
                .foregroundColor(ink))
        let size = resolved.measure(in: CGSize(width: 200, height: 40))
        let origin = CGPoint(x: leading ? point.x : point.x - size.width / 2 - 5, y: point.y - size.height / 2 - 2.5)
        let rect = CGRect(origin: origin, size: CGSize(width: size.width + 10, height: size.height + 5))
        context.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(fill))
        context.draw(resolved, at: CGPoint(x: rect.midX, y: rect.midY))
    }
}

extension Double {
    fileprivate func rounded(toPlaces places: Int) -> Double {
        let factor = pow(10, Double(places))
        return (self * factor).rounded() / factor
    }
}

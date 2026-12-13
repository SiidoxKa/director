import CoreLocation
import SwiftUI
import UIKit
import WidgetKit
import XCTest

// Draws every Director widget, each family and state, in the three rendering modes,
// outside a widget host. ImageRenderer cannot run the system's own tinting, so the
// tinted (accented) and Lock Screen (vibrant) looks are emulated the way the system
// builds them: the container background is dropped and the content keeps only its
// brightness, as white over a sample Home or Lock Screen. Dark ink or colour that
// only reads as colour therefore fades here as it would on the device.
//
// With DIRECTOR_WIDGET_SHOTS set (TEST_RUNNER_DIRECTOR_WIDGET_SHOTS for xcodebuild),
// one contact sheet per widget is written there as PNG; otherwise the test only checks
// that nothing renders empty.
@MainActor
final class WidgetRenderTests: XCTestCase {
    private enum Kind {
        case system  // Home Screen: glass container, 16 pt content margins
        case accessory  // Lock Screen: no container
        case activity  // Live Activity on the Lock Screen: its own dark tint
    }

    private struct Shot {
        let label: String
        let size: CGSize
        let kind: Kind
        let view: AnyView
    }

    private static let modes: [(String, WidgetRenderingMode)] = [
        ("Full colour", .fullColor), ("Tinted (accented)", .accented), ("Lock Screen (vibrant)", .vibrant),
    ]
    // iPhone 18 Pro (402 pt wide) widget sizes.
    private static let small = CGSize(width: 170, height: 170)
    private static let medium = CGSize(width: 364, height: 170)
    private static let circular = CGSize(width: 76, height: 76)
    private static let rectangular = CGSize(width: 172, height: 76)
    private static let inline = CGSize(width: 257, height: 26)

    private let now = ISO8601DateFormatter().date(from: "2026-12-10T15:20:00Z")!

    // Day light before golden hour (the placeholder's sample), a golden hour in progress,
    // and no location yet.
    private var daylight: LightEntry { .sample(now) }
    private var golden: LightEntry {
        let today = GoldenHourDay(
            sunrise: now.addingTimeInterval(-30_000), morningGoldenEnd: now.addingTimeInterval(-27_000),
            goldenStart: now.addingTimeInterval(-900), sunset: now.addingTimeInterval(1_500),
            blueEnd: now.addingTimeInterval(3_100))
        return LightEntry(date: now, day: LightDay(today: today, yesterday: nil, tomorrow: nil), elevation: 2)
    }
    private var noLocation: LightEntry { LightEntry(date: now, day: nil, elevation: nil) }

    private func states(_ make: (LightEntry) -> some View) -> [(String, AnyView)] {
        [
            ("Daylight", AnyView(make(daylight))), ("Golden hour", AnyView(make(golden))),
            ("No location", AnyView(make(noLocation))),
            ("Placeholder", AnyView(make(daylight).redacted(reason: .placeholder))),
        ]
    }

    func testEveryWidgetRendersInEveryMode() throws {
        var sheets: [(String, [Shot])] = []
        for (family, size, kind, name) in [
            (WidgetFamily.systemSmall, Self.small, Kind.system, "small"),
            (.systemMedium, Self.medium, .system, "medium"),
            (.accessoryCircular, Self.circular, .accessory, "circular"),
            (.accessoryRectangular, Self.rectangular, .accessory, "rectangular"),
            (.accessoryInline, Self.inline, .accessory, "inline"),
        ] {
            let shots = states { GoldenHourContent(entry: $0, family: family) }.map {
                Shot(label: $0.0, size: size, kind: kind, view: $0.1)
            }
            sheets.append(("golden-hour-\(name)", shots))
        }
        sheets.append(
            (
                "light-dial",
                states { LightDialView(entry: $0) }.map {
                    Shot(label: $0.0, size: Self.small, kind: .system, view: $0.1)
                }
            ))
        sheets.append(
            (
                "light-today",
                states { LightTodayView(entry: $0) }.map {
                    Shot(label: $0.0, size: Self.medium, kind: .system, view: $0.1)
                }
            ))
        let casablanca = CLLocation(latitude: 33.57, longitude: -7.59)
        sheets.append(
            (
                "moon",
                [
                    Shot(
                        label: "With location", size: Self.small, kind: .system,
                        view: AnyView(MoonWidgetView(entry: MoonEntry(date: now, location: casablanca)))),
                    Shot(
                        label: "No location (placeholder)", size: Self.small, kind: .system,
                        view: AnyView(MoonWidgetView(entry: MoonEntry(date: now, location: nil)))),
                    Shot(
                        label: "Placeholder redacted", size: Self.small, kind: .system,
                        view: AnyView(
                            MoonWidgetView(entry: MoonEntry(date: now, location: nil)).redacted(reason: .placeholder))),
                ]
            ))
        sheets.append(
            (
                "quick-tools",
                [
                    Shot(label: "Tools", size: Self.small, kind: .system, view: AnyView(QuickToolsView())),
                    Shot(
                        label: "Placeholder", size: Self.small, kind: .system,
                        view: AnyView(QuickToolsView().redacted(reason: .placeholder))),
                ]
            ))
        // The Live Activity is drawn by the system in full colour only.
        let state = GoldenHourAttributes.ContentState(
            goldenStart: now.addingTimeInterval(-900), sunset: now.addingTimeInterval(1_500),
            blueEnd: now.addingTimeInterval(3_100))
        let live = [false, true].map { after in
            Shot(
                label: after ? "After sunset (stale)" : "Before sunset", size: CGSize(width: 370, height: 120),
                kind: .activity,
                view: AnyView(
                    LiveLockScreenView(place: "Casablanca", state: state, phase: LivePhase(state, afterSunset: after))))
        }

        let folder = ProcessInfo.processInfo.environment["DIRECTOR_WIDGET_SHOTS"].map { URL(fileURLWithPath: $0) }
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        for (name, shots) in sheets {
            let sheet = try contactSheet(title: name, shots: shots, modes: Self.modes)
            if let folder { try sheet.pngData()?.write(to: folder.appendingPathComponent("\(name).png")) }
        }
        let liveSheet = try contactSheet(title: "live-activity", shots: live, modes: [("Full colour", .fullColor)])
        if let folder { try liveSheet.pngData()?.write(to: folder.appendingPathComponent("live-activity.png")) }
    }

    // MARK: Rendering

    private func contactSheet(title: String, shots: [Shot], modes: [(String, WidgetRenderingMode)]) throws
        -> UIImage
    {
        var rows: [[UIImage]] = []
        for shot in shots {
            var row: [UIImage] = []
            for (_, mode) in modes {
                let image = try render(shot, mode: mode)
                row.append(image)
            }
            rows.append(row)
        }
        let sheet = VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: title).font(.headline)
            HStack(spacing: 16) {
                Text(verbatim: "").frame(width: 150)
                ForEach(modes.indices, id: \.self) {
                    Text(verbatim: modes[$0].0).font(.caption.bold()).frame(width: shots[0].size.width + 24)
                }
            }
            ForEach(shots.indices, id: \.self) { index in
                HStack(spacing: 16) {
                    Text(verbatim: shots[index].label).font(.caption).frame(width: 150, alignment: .leading)
                    ForEach(rows[index].indices, id: \.self) { column in
                        Image(uiImage: rows[index][column]).resizable().frame(
                            width: shots[index].size.width + 24, height: shots[index].size.height + 24)
                    }
                }
            }
        }
        .padding(20)
        .background(Color(white: 0.85))
        .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        return try XCTUnwrap(renderer.uiImage, "\(title) sheet did not render")
    }

    // One widget in one mode, framed by 12 pt of its surroundings (a Home Screen tint or a
    // Lock Screen wallpaper) so the edges of the glass show.
    private func render(_ shot: Shot, mode: WidgetRenderingMode) throws -> UIImage {
        let scale: CGFloat = 3
        let padding: CGFloat = shot.kind == .system ? 16 : 0
        let content = shot.view
            .padding(padding)
            .frame(width: shot.size.width, height: shot.size.height)
            .environment(\.widgetRenderingMode, mode)
            .environment(\.colorScheme, .dark)
        let contentRenderer = ImageRenderer(content: content)
        contentRenderer.scale = scale
        contentRenderer.isOpaque = false
        let rendered = try XCTUnwrap(contentRenderer.cgImage, "\(shot.label) did not render")
        let pixels = mode == .fullColor ? rendered : try brightnessOnly(rendered)
        XCTAssertTrue(try hasInk(pixels), "\(shot.label) rendered empty in \(mode)")

        let outer = CGSize(width: shot.size.width + 24, height: shot.size.height + 24)
        let backdrop = ZStack {
            surroundings(shot.kind, mode: mode)
            if shot.kind == .system {
                Group {
                    if mode == .fullColor {
                        WidgetStyle.background(golden: shot.label.hasPrefix("Golden"))
                    } else {
                        Color.white.opacity(mode == .accented ? 0.10 : 0.14)
                    }
                }
                .frame(width: shot.size.width, height: shot.size.height)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            } else if shot.kind == .activity {
                Color(hex: 0x05070B).frame(width: shot.size.width, height: shot.size.height)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
        .frame(width: outer.width, height: outer.height)
        let backdropRenderer = ImageRenderer(content: backdrop)
        backdropRenderer.scale = scale
        let base = try XCTUnwrap(backdropRenderer.uiImage)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: outer, format: format).image { context in
            base.draw(at: .zero)
            let rect = CGRect(x: 12, y: 12, width: shot.size.width, height: shot.size.height)
            UIImage(cgImage: pixels, scale: scale, orientation: .up).draw(in: rect)
        }
    }

    // What the widget sits on: a tinted Home Screen, or a typical photo wallpaper behind
    // the Lock Screen (mid tones, where vibrant text is hardest to read).
    @ViewBuilder private func surroundings(_ kind: Kind, mode: WidgetRenderingMode) -> some View {
        switch (kind, mode) {
        case (.system, .accented): Color(red: 0.11, green: 0.16, blue: 0.24)
        case (.system, _):
            LinearGradient(colors: [Color(white: 0.30), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
        default:
            LinearGradient(
                colors: [Color(red: 0.36, green: 0.42, blue: 0.52), Color(red: 0.22, green: 0.20, blue: 0.26)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    // The tinted and vibrant modes keep only brightness: each pixel becomes white with an
    // opacity of its luminance times its own opacity (Rec. 709 weights).
    private func brightnessOnly(_ image: CGImage) throws -> CGImage {
        let width = image.width
        let height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        try data.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(
                CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: space, bitmapInfo: info))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        for index in stride(from: 0, to: data.count, by: 4) {
            let alpha = Double(data[index + 3]) / 255
            guard alpha > 0 else { continue }
            // Premultiplied: un-premultiply, take luminance, then premultiply white by the result.
            let r = Double(data[index]) / 255 / alpha
            let g = Double(data[index + 1]) / 255 / alpha
            let b = Double(data[index + 2]) / 255 / alpha
            let luminance = min(1, 0.2126 * r + 0.7152 * g + 0.0722 * b)
            let value = UInt8((luminance * alpha * 255).rounded())
            data[index] = value
            data[index + 1] = value
            data[index + 2] = value
            data[index + 3] = value
        }
        return try data.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(
                CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: space, bitmapInfo: info))
            return try XCTUnwrap(context.makeImage())
        }
    }

    private func hasInk(_ image: CGImage) throws -> Bool {
        let width = image.width
        let height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        try data.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(
                CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return stride(from: 3, to: data.count, by: 4).contains { data[$0] > 40 }
    }
}

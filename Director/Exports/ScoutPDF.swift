import Foundation
import UIKit

// Rendering takes immutable snapshots; no SwiftData model crosses the export worker boundary.
enum ScoutPDF {
    static func write(locations: [ReportLocation], identity: ReportIdentity, to url: URL) throws {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        try renderer.writePDF(to: url) { context in
            let writer = Writer(context: context, identity: identity)
            writer.page()
            writer.text(identity.title, size: 30, bold: true)
            writer.text(identity.crew, size: 12)
            writer.text(identity.person, size: 12)
            writer.text(Date().formatted(.dateTime.locale(Locale(identifier: identity.language))), size: 11)
            if let image = LocalFiles.image(identity.coverPath) { writer.image(image, maxHeight: 460) }
            writer.text(writer.label("Location scout report"), size: 18, bold: true)
            for location in locations {
                writer.page()
                writer.text(location.name, size: 25, bold: true)
                writer.text(location.address, size: 12)
                writer.text(location.status, size: 11)
                writer.text(location.contacts, size: 12)
                if let shoot = location.shoot {
                    var format = Date.FormatStyle(date: .complete, time: .shortened)
                    format.locale = Locale(identifier: identity.language)
                    format.timeZone = TimeZone(identifier: location.timeZone) ?? .current
                    writer.text(shoot.formatted(format) + " · " + location.timeZone, size: 12)
                }
                if let data = location.mapData, let image = UIImage(data: data) { writer.image(image, maxHeight: 230) }
                if let lat = location.latitude, let lon = location.longitude {
                    writer.text("GPS: \(lat), \(lon)", size: 11)
                    if identity.isPro {
                        let date = location.shoot ?? Date()
                        let zone = TimeZone(identifier: location.timeZone) ?? .current
                        let plan = DayPlan(date: date, latitude: lat, longitude: lon, timeZone: zone)
                        let sun = Astro.sun(date, latitude: lat, longitude: lon)
                        let moon = Lunar.position(date, latitude: lat, longitude: lon)
                        writer.diagram(sun: sun, moon: moon)
                        writer.text(
                            "\(writer.label("Sun")): \(Int(sun.azimuth))° / \(Int(sun.elevation))° · \(writer.label("Moon")): \(Int(moon.azimuth))° / \(Int(moon.elevation))°",
                            size: 11)
                        if let ratio = Astro.shadowRatio(elevation: sun.elevation) {
                            writer.text(
                                "\(writer.label("Shadow ratio")): \(ratio.formatted(.number.precision(.fractionLength(2))))×",
                                size: 11)
                        }
                        let time = DateFormatter()
                        time.locale = Locale(identifier: identity.language)
                        time.timeZone = zone
                        time.timeStyle = .short
                        for event in plan.sunEvents + plan.moonEvents {
                            writer.text(
                                "\(writer.label(event.name)): \(time.string(from:event.date))",
                                size: 10)
                        }
                        if let heading = location.heading {
                            for (name, date) in plan.lighting(heading: heading) {
                                writer.text(
                                    "\(writer.label(name)): \(time.string(from:date))",
                                    size: 10)
                            }
                        }
                        writer.text(
                            writer.label(
                                "Times assume a level, unobstructed horizon. Terrain, atmosphere and compass accuracy affect what you see."
                            ), size: 9)
                    }
                }
                if !location.shots.isEmpty {
                    writer.text(writer.label("Shot list"), size: 17, bold: true)
                    for line in location.shots { writer.text(line, size: 11) }
                }
                writer.text(writer.label("Tech scout checklist"), size: 17, bold: true)
                for line in location.checklist { writer.text(line, size: 11) }
                writer.text(writer.label("Notes"), size: 17, bold: true)
                writer.text(location.notes, size: 12)
                for media in location.media {
                    autoreleasepool {
                        if let image = LocalFiles.image(media.path) {
                            writer.image(image, maxHeight: 440)
                            writer.text(media.caption, size: 10)
                        }
                    }
                }
            }
        }
    }
    private final class Writer {
        let context: UIGraphicsPDFRendererContext
        let identity: ReportIdentity
        var y: CGFloat = 0
        var number = 0
        init(context: UIGraphicsPDFRendererContext, identity: ReportIdentity) {
            self.context = context
            self.identity = identity
        }
        func label(_ key: String) -> String { AppText.get(key, language: identity.language) }
        func page() {
            context.beginPage()
            number += 1
            y = 88
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 595, height: 842))
            let company = identity.isPro && !identity.company.isEmpty ? identity.company : "DIRECTOR"
            (company as NSString).draw(
                in: CGRect(x: 44, y: 28, width: 420, height: 32),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 13), .foregroundColor: UIColor.black])
            if identity.isPro, let data = identity.logo, let logo = UIImage(data: data) {
                let scale = min(70 / logo.size.width, 40 / logo.size.height)
                logo.draw(in: CGRect(x: 480, y: 20, width: logo.size.width * scale, height: logo.size.height * scale))
            }
            ("\(number) · \(label("Scout report"))" + (identity.isPro ? "" : " · DIRECTOR FREE") as NSString)
                .draw(
                    at: CGPoint(x: 44, y: 810),
                    withAttributes: [
                        .font: UIFont.monospacedSystemFont(ofSize: 9, weight: .regular),
                        .foregroundColor: UIColor.darkGray,
                    ])
            if !identity.isPro {
                let cg = context.cgContext
                cg.saveGState()
                cg.translateBy(x: 120, y: 430)
                cg.rotate(by: -0.5)
                ("DIRECTOR • FREE" as NSString).draw(
                    at: .zero,
                    withAttributes: [
                        .font: UIFont.boldSystemFont(ofSize: 40),
                        .foregroundColor: UIColor.gray.withAlphaComponent(0.16),
                    ])
                cg.restoreGState()
            }
        }
        func space(_ height: CGFloat) { if y + height > 788 { page() } }
        func text(_ text: String, size: CGFloat, bold: Bool = false) {
            guard !text.isEmpty else { return }
            // Break arbitrarily long notes, not just line-delimited paragraphs.
            for paragraph in text.components(separatedBy: "\n") {
                let characters = Array(paragraph)
                let limit = max(40, Int(5000 / size))
                if characters.isEmpty {
                    space(8)
                    y += 8
                    continue
                }
                for start in stride(from: 0, to: characters.count, by: limit) {
                    drawText(String(characters[start..<min(characters.count, start + limit)]), size: size, bold: bold)
                }
            }
        }
        func drawText(_ text: String, size: CGFloat, bold: Bool) {
            let font =
                bold
                ? UIFont.boldSystemFont(ofSize: size) : UIFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
            let height =
                (text as NSString).boundingRect(
                    with: CGSize(width: 507, height: 10000), options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attributes, context: nil
                ).height + 9
            space(min(height, 700))
            (text as NSString).draw(in: CGRect(x: 44, y: y, width: 507, height: height), withAttributes: attributes)
            y += height
        }
        func image(_ image: UIImage, maxHeight: CGFloat) {
            let scale = min(507 / image.size.width, maxHeight / image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            space(size.height + 16)
            image.draw(in: CGRect(x: 44, y: y, width: size.width, height: size.height))
            y += size.height + 16
        }
        func diagram(sun: SkyPosition, moon: SkyPosition) {
            space(155)
            let cg = context.cgContext
            let center = CGPoint(x: 120, y: y + 75)
            UIColor.gray.setStroke()
            cg.setLineWidth(1)
            cg.strokeEllipse(in: CGRect(x: center.x - 55, y: center.y - 55, width: 110, height: 110))
            for (position, color) in [(sun, UIColor.orange), (moon, UIColor.blue)] {
                cg.setStrokeColor(color.cgColor)
                cg.setLineWidth(3)
                cg.move(to: center)
                cg.addLine(
                    to: CGPoint(
                        x: center.x + 55 * Astro.sinD(position.azimuth), y: center.y - 55 * Astro.cosD(position.azimuth)
                    ))
                cg.strokePath()
            }
            ("N ↑" as NSString).draw(
                at: CGPoint(x: center.x - 10, y: y), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 12)])
            (label("Sun / Moon directions · True north") as NSString).draw(
                in: CGRect(x: 200, y: y + 35, width: 330, height: 70),
                withAttributes: [.font: UIFont.systemFont(ofSize: 12)])
            y += 155
        }
    }
}

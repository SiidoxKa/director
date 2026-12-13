import CoreLocation
import SwiftUI
import WeatherKit

// Home's hero: a countdown to the next moment of light at the known place, or
// the lens the viewfinder will open on when no place is known yet.
struct HomeHero: View {
    let now: Date
    let today: GoldenHourDay?
    let tomorrowSunrise: Date?
    let setup: CameraSetup
    @Environment(\.directorMood) private var mood
    @Environment(\.directorTheme) private var theme
    private var catalog: CameraCatalog? { try? CameraCatalog.result.get() }

    var body: some View {
        if let today, let light = HomeLight(now: now, today: today, tomorrowSunrise: tomorrowSunrise) {
            let count = HomeLight.countdown(from: now, to: light.target)
            DirectorHero(label: light.title, lines: lines(today)) {
                DirectorHeroNumber(whole: count.whole, rest: count.rest)
                    .contentTransition(.numericText())
            } pill: {
                DirectorStatusPill(
                    text: light.status, dot: mood == .golden ? DirectorGlass.amber : DirectorGlass.daylight)
            }
        } else {
            DirectorHero(label: String(localized: "Ready to frame"), lines: [frameLine]) {
                DirectorHeroNumber(whole: setup.focal.formatted(), rest: " mm")
            } pill: {
                DirectorStatusPill(text: cameraLine, dot: theme.accent)
            }
        }
    }

    private func lines(_ today: GoldenHourDay) -> [String] {
        guard let sunrise = today.sunrise, let sunset = today.sunset else { return [] }
        let rise = sunrise.formatted(date: .omitted, time: .shortened)
        let set = sunset.formatted(date: .omitted, time: .shortened)
        return [String(localized: "Sunrise \(rise) · Sunset \(set)")]
    }
    private var cameraLine: String { HomeSetupText.camera(setup, catalog) }
    private var frameLine: String { HomeSetupText.frame(setup, catalog) }
}

// The remembered viewfinder setup in words, shared by the hero and the card.
enum HomeSetupText {
    static func camera(_ setup: CameraSetup, _ catalog: CameraCatalog?) -> String {
        [cameraName(setup, catalog), lensName(setup, catalog)].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    static func cameraName(_ setup: CameraSetup, _ catalog: CameraCatalog?) -> String {
        catalog.flatMap { setup.camera($0)?.name } ?? String(localized: "Custom camera")
    }
    static func lensName(_ setup: CameraSetup, _ catalog: CameraCatalog?) -> String {
        catalog?.lensSets.first { $0.id == setup.lensID }?.name ?? ""
    }
    static func frame(_ setup: CameraSetup, _ catalog: CameraCatalog?) -> String {
        let ratio = String(format: "%.2f:1", setup.aspect)
        guard let angle = horizontalAngle(setup, catalog) else { return ratio }
        return ratio + String(format: " · H %.1f°", angle)
    }
    static func horizontalAngle(_ setup: CameraSetup, _ catalog: CameraCatalog?) -> Double? {
        guard let catalog else { return nil }
        return FramingMath.fov(sensor: setup.aperture(catalog).0, focal: setup.effectiveFocal)
    }
}

// The viewfinder at a glance: the camera, lens set and frame it will open on.
struct ViewfinderCard: View {
    let setup: CameraSetup
    private var catalog: CameraCatalog? { try? CameraCatalog.result.get() }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DirectorCardHeader(title: "Viewfinder") { CardChevron() }
            DirectorCardRow(
                title: Text("Camera"), value: Text(verbatim: HomeSetupText.cameraName(setup, catalog)))
            let lens = HomeSetupText.lensName(setup, catalog)
            if !lens.isEmpty {
                DirectorHairline()
                DirectorCardRow(title: Text("Lens set"), value: Text(verbatim: lens))
            }
            DirectorHairline()
            DirectorCardRow(
                title: Text("Frame"), subtitle: Text(verbatim: HomeSetupText.frame(setup, catalog)),
                value: Text(verbatim: setup.focal.formatted() + " mm"))
        }
        .directorCard()
    }
}

// Today's light at the known place: sunrise, the golden hours, sunset and the
// end of the blue hour, with the moments already past faded.
struct LightTodayCard: View {
    let now: Date
    let today: GoldenHourDay?
    @Environment(\.directorTheme) private var theme
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DirectorCardHeader(title: "Light today") { CardChevron() }
            if let today {
                let rows: [(LocalizedStringKey, Date?)] = [
                    ("Sunrise", today.sunrise), ("Morning golden hour ends", today.morningGoldenEnd),
                    ("Golden hour", today.goldenStart), ("Sunset", today.sunset), ("Blue hour ends", today.blueEnd),
                ]
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { DirectorHairline() }
                    DirectorCardRow(
                        title: Text(row.0),
                        value: row.1.map { Text($0, style: .time) } ?? Text(verbatim: "—")
                    )
                    .opacity((row.1.map { $0 < now } ?? false) ? 0.55 : 1)
                }
            } else {
                DirectorCardRow(
                    title: Text(DirectorTab.sun.title), subtitle: Text("Plan the light for your next shot."))
            }
        }
        .directorCard()
    }
}

// The header's quiet sign that a whole card opens a tool.
private struct CardChevron: View {
    @Environment(\.directorTheme) private var theme
    var body: some View {
        Image(systemName: "chevron.forward").foregroundStyle(theme.secondary).accessibilityHidden(true)
    }
}

// Recent locations as glass rows with a round badge (the latest photo when there
// is one), or one quiet row inviting the first scout.
struct RecentLocations: View {
    let locations: [ScoutLocation]
    let open: () -> Void
    @Environment(\.directorTheme) private var theme
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DirectorCardHeader(title: "Recent locations").padding(.horizontal, 4).padding(.top, 4)
            if locations.isEmpty {
                row {
                    DirectorBadge(symbol: "photo.on.rectangle")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your scouted places appear here").font(.callout.weight(.semibold))
                        Text("Save a location with photos to see it on Home.").font(.footnote)
                            .foregroundStyle(theme.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                ForEach(locations) { location in
                    row {
                        LocationBadge(location: location)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(location.name).font(.callout.weight(.semibold)).lineLimit(1)
                            Text(verbatim: location.project?.title ?? String(localized: "Library")).font(.footnote)
                                .foregroundStyle(theme.secondary).lineLimit(1)
                        }
                    }
                }
            }
        }
    }
    private func row<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        Button {
            Haptics.tap()
            open()
        } label: {
            HStack(spacing: 13) {
                content()
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.secondary).accessibilityHidden(true)
            }
            .foregroundStyle(theme.text)
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .directorGlass(cornerRadius: 24)
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .pressable(0.98)
        .accessibilityElement(children: .combine)
    }
}

// A location's round badge: its latest photo, or a pin glyph, with a dot in the
// location's own pin colour.
struct LocationBadge: View {
    let location: ScoutLocation
    @Environment(\.directorTheme) private var theme
    var body: some View {
        let path = location.media.sorted { $0.capturedAt > $1.capturedAt }.first?.cleanRelativePath
        Group {
            if let image = LocalFiles.thumbnail(path) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 40, height: 40).clipShape(Circle())
                    .overlay(Circle().strokeBorder(theme.glassBorder, lineWidth: 1))
            } else {
                DirectorBadge(symbol: "mappin.and.ellipse")
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Circle().fill(location.pinColor).frame(width: 10, height: 10)
                .overlay(Circle().strokeBorder(theme.background, lineWidth: 2))
        }
        .accessibilityHidden(true)
    }
}

// Today's weather from WeatherKit: the condition now and at golden hour, which
// is what decides a shoot. Pro only, per the free/Pro contract; free users see
// the card locked. Apple Weather attribution is shown wherever the data is.
struct HomeWeatherCard: View {
    let location: CLLocation?
    let goldenHour: Date?
    let imperial: Bool
    let isPro: Bool
    let openPro: () -> Void
    @Environment(\.directorTheme) private var theme
    @State private var current: CurrentWeather?
    @State private var golden: HourWeather?
    @State private var days: [DayWeather] = []
    @State private var attribution: WeatherAttribution?
    @State private var failed = false
    @State private var offline = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DirectorCardHeader(title: "Weather")
            if !isPro {
                Button {
                    Haptics.tap()
                    openPro()
                } label: {
                    row(symbol: "cloud.sun", detail: "Sunny, cloudy or rain for your shoot day", trailing: "lock")
                }
                .buttonStyle(.plain).accessibilityIdentifier("home-weather-locked")
            } else if let current {
                HStack(spacing: 13) {
                    DirectorBadge(symbol: current.symbolName)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: current.condition.description).font(.callout.weight(.semibold))
                        Text(
                            "Clouds \(Int((current.cloudCover * 100).rounded()))% · Wind \(windText(current.wind.speed))"
                        ).font(.footnote).foregroundStyle(theme.secondary).monospacedDigit()
                    }
                    Spacer(minLength: 8)
                    Text(verbatim: temperature(current.temperature)).font(.title3.weight(.semibold)).monospacedDigit()
                }
                .padding(.vertical, 10).accessibilityElement(children: .combine)
                if let golden {
                    DirectorHairline()
                    DirectorCardRow(
                        title: Text("At golden hour: \(golden.condition.description)"),
                        subtitle: Text(
                            "Clouds \(Int((golden.cloudCover * 100).rounded()))% · Rain \(Int((golden.precipitationChance * 100).rounded()))%"
                        ))
                }
                // The week ahead, so a shoot day can be picked by the weather.
                if !days.isEmpty {
                    DirectorHairline()
                    WeekStrip(days: days, imperial: imperial).padding(.vertical, 8)
                }
                if let attribution {
                    HStack {
                        AsyncImage(url: attribution.combinedMarkLightURL) { image in
                            image.resizable().scaledToFit()
                        } placeholder: {
                            Text("Apple Weather").font(.caption2)
                        }.frame(width: 92, height: 14)
                        Spacer()
                        Link("Weather data sources", destination: attribution.legalPageURL).font(.caption2)
                    }.foregroundStyle(theme.secondary).padding(.top, 4)
                }
            } else if failed {
                // Tap to try again; the message says offline only when the network is the cause.
                Button {
                    Haptics.tap()
                    Task { await load() }
                } label: {
                    row(
                        symbol: offline ? "wifi.slash" : "cloud.sun",
                        detail: offline
                            ? "Weather is unavailable offline. Tap to retry."
                            : "Weather is unavailable right now. Tap to retry.", trailing: "arrow.clockwise")
                }.buttonStyle(.plain)
            } else {
                row(
                    symbol: "cloud.sun",
                    detail: location == nil
                        ? "Open Sun & Moon and use your location to see the weather." : "Loading forecast…",
                    trailing: nil)
            }
        }
        .foregroundStyle(theme.text)
        .directorCard()
        .task(id: key) { await load() }
    }
    private var key: String {
        guard let location else { return "none-\(isPro)" }
        return
            "\((location.coordinate.latitude * 100).rounded()),\((location.coordinate.longitude * 100).rounded())-\(isPro)"
    }
    private func load() async {
        guard isPro, let location else { return }
        failed = false
        do {
            async let weather = WeatherService.shared.weather(for: location)
            async let credit = WeatherService.shared.attribution
            let (forecast, source) = try await (weather, credit)
            let target = goldenHour ?? Date()
            let nearest = forecast.hourlyForecast.min {
                abs($0.date.timeIntervalSince(target)) < abs($1.date.timeIntervalSince(target))
            }
            withAnimation(.smooth) {
                current = forecast.currentWeather
                days = Array(forecast.dailyForecast)
                attribution = source
                golden =
                    goldenHour != nil && nearest.map { abs($0.date.timeIntervalSince(target)) < 3601 } == true
                    ? nearest : nil
            }
        } catch {
            offline = (error as NSError).domain == NSURLErrorDomain
            failed = true
        }
    }
    private func temperature(_ value: Measurement<UnitTemperature>) -> String {
        value.converted(to: imperial ? .fahrenheit : .celsius)
            .formatted(.measurement(width: .narrow, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
    private func windText(_ value: Measurement<UnitSpeed>) -> String {
        value.converted(to: imperial ? .milesPerHour : .kilometersPerHour)
            .formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
    private func row(symbol: String, detail: LocalizedStringKey, trailing: String?) -> some View {
        HStack(spacing: 13) {
            DirectorBadge(symbol: symbol)
            Text(detail).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let trailing {
                Image(systemName: trailing).font(.footnote.weight(.semibold)).foregroundStyle(theme.secondary)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(theme.text)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

import SwiftData
import SwiftUI

// Sun & Moon: a centred hero with the sun's elevation at the selected time and
// the kind of light, Sky AR and GPS as pills, then glass cards for the place, a
// light timeline to scrub through the day, the map, the day's light events and
// the moon. Pro adds any place and date, AR, weather, reminders and the Lock
// Screen countdown. The dim glow turns to sunset amber while it is golden hour
// now at the chosen place.
struct SunView: View {
    @Environment(\.directorTheme) private var theme
    @State private var showPaywall = false
    let openPro: () -> Void
    var saved: ScoutLocation? = nil
    @EnvironmentObject private var entitlement: EntitlementManager
    @EnvironmentObject private var store: DirectorStore
    @Query private var locations: [ScoutLocation]
    @StateObject private var sensors = FieldSensors()
    @State private var date = Date()
    @State private var latitude: Double?
    @State private var longitude: Double?
    @State private var zone = TimeZone.current
    // True while the times follow this iPhone's own zone (GPS); false once a place's zone is known.
    @State private var zoneIsDevice = true
    @State private var search = ""
    @State private var results: [FoundPlace] = []
    @State private var error: String?
    @State private var ar = false
    @State private var manual = false
    @State private var reminderMinutes = 30
    @State private var selectedName: String?
    @State private var selectedID: String?
    @State private var latitudeText = ""
    @State private var longitudeText = ""
    @State private var showCoordinates = false
    var body: some View {
        PhasePage {
            if let lat = latitude, let lon = longitude { hero(lat: lat, lon: lon).padding(.top, 8) }
            actions
            placeCard
            if let lat = latitude, let lon = longitude {
                planning(lat: lat, lon: lon)
            } else {
                ContentUnavailableView(
                    "Choose a location", systemImage: "location",
                    description: Text("Use GPS, a saved location, an address or manual coordinates.")
                ).directorGlass()
            }
            if let message = sensors.message {
                Text(LocalizedStringKey(message)).font(.caption).foregroundStyle(theme.secondary)
            }
        }
        .environment(\.directorMood, DirectorMood(latitude: latitude, longitude: longitude))
        .sheet(isPresented: $showPaywall) { PaywallView().directorAppearance() }
        .navigationTitle("Sun & Moon")
        // A tick each time the scrubbed time crosses an hour.
        .sensoryFeedback(.selection, trigger: Int(date.timeIntervalSince1970 / 3600))
        .task {
            sensors.start(motion: false, heading: false)
            if let saved, entitlement.isPro {
                latitude = saved.latitude
                longitude = saved.longitude
                zone = TimeZone(identifier: saved.timeZoneIdentifier) ?? .current
                zoneIsDevice = false
                selectedName = saved.name
                selectedID = saved.id.uuidString
                date = saved.plannedShoot ?? Date()
                manual = true
            } else {
                useGPS()
            }
        }
        .onChange(of: sensors.location) { _, _ in if !manual { useGPS() } }
        .onChange(of: entitlement.isPro) { _, pro in
            if !pro {
                ar = false
                manual = false
                date = Date()
                useGPS()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            if !entitlement.isPro { date = Date() }
        }
        .onDisappear { sensors.stop() }
        .fullScreenCover(isPresented: $ar) {
            if let latitude, let longitude {
                SkyARView(date: date, latitude: latitude, longitude: longitude, timeZone: zone, name: selectedName)
                    .directorAppearance()
            }
        }
        .alert("Light planning", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    // MARK: Hero

    // The sun's elevation at the selected time, large; the kind of light and the
    // time in the pill; the next event and the numbers that matter on set below.
    private func hero(lat: Double, lon: Double) -> some View {
        let sun = Astro.sun(date, latitude: lat, longitude: lon)
        let phase = LightPhase(elevation: sun.elevation)
        let style = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone)
        let phaseName = String(localized: String.LocalizationValue(phase.title))
        return DirectorHero(
            label: selectedName ?? String(localized: "Current location"), lines: heroLines(sun: sun, lat: lat, lon: lon)
        ) {
            DirectorHeroNumber(whole: "\(Int(sun.elevation.rounded()))", rest: "°")
                .contentTransition(.numericText()).animation(.snappy, value: Int(sun.elevation.rounded()))
        } pill: {
            DirectorStatusPill(
                text: "\(phaseName) · \(date.formatted(style))",
                dot: phase == .golden ? DirectorGlass.amber : DirectorGlass.daylight)
        }
    }

    private func heroLines(sun: SkyPosition, lat: Double, lon: Double) -> [String] {
        var lines: [String] = []
        if let next = nextEvent {
            let time = next.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone))
            lines.append(String(localized: String.LocalizationValue(next.short)) + " " + time)
        }
        let azimuth = "\(Int(sun.azimuth.rounded()))°"
        if let shadow = Astro.shadowRatio(elevation: sun.elevation) {
            let ratio = shadow.formatted(.number.precision(.fractionLength(1))) + "×"
            lines.append(String(localized: "Azimuth \(azimuth) · Shadow \(ratio)"))
        } else {
            let plan = DayPlanCache.plan(date: date, latitude: lat, longitude: lon, timeZone: zone)
            lines.append(String(localized: "Azimuth \(azimuth) · Day length \(dayLength(plan))"))
        }
        return lines
    }

    // Sky AR and GPS, side by side like Home's actions.
    private var actions: some View {
        HStack(spacing: 10) {
            Button {
                Haptics.tap()
                if entitlement.isPro { ar = true } else { showPaywall = true }
            } label: {
                Label("Sky AR", systemImage: entitlement.isPro ? "camera.viewfinder" : "lock")
                    .lineLimit(1).minimumScaleFactor(0.7)
            }.buttonStyle(DirectorSolidPillStyle())
            Button {
                Haptics.tap()
                manual = false
                sensors.start(motion: false, heading: false)
                useGPS()
            } label: {
                Label("Current GPS", systemImage: "location").lineLimit(1).minimumScaleFactor(0.7)
            }.buttonStyle(DirectorGlassPillStyle())
        }
        .frame(maxWidth: 560).frame(maxWidth: .infinity)
    }

    // MARK: Place

    private var placeCard: some View {
        FieldCard {
            DirectorCardHeader(title: "Place")
            if entitlement.isPro {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(theme.secondary)
                    TextField("Search address", text: $search).submitLabel(.search).onSubmit(runSearch)
                    if !search.isEmpty {
                        Button("Search", action: runSearch).font(.subheadline.weight(.semibold))
                    }
                }.padding(.horizontal, 14).frame(minHeight: 44)
                    .background(theme.wash, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                ForEach(results) { place in
                    Button {
                        latitude = place.latitude
                        longitude = place.longitude
                        zone = place.timeZone
                        zoneIsDevice = false
                        selectedName = place.name
                        selectedID = nil
                        manual = true
                        results = []
                    } label: {
                        Label(place.name, systemImage: "mappin").frame(maxWidth: .infinity, alignment: .leading)
                    }.foregroundStyle(theme.text).frame(minHeight: 40)
                }
                HStack {
                    Menu {
                        ForEach(locations) { l in
                            Button(l.name) {
                                latitude = l.latitude
                                longitude = l.longitude
                                zone = TimeZone(identifier: l.timeZoneIdentifier) ?? .current
                                zoneIsDevice = false
                                selectedName = l.name
                                selectedID = l.id.uuidString
                                manual = true
                                date = l.plannedShoot ?? Date()
                            }
                        }
                    } label: {
                        Label("Saved Scout locations", systemImage: "bookmark")
                    }.disabled(locations.isEmpty)
                    Spacer(minLength: 8)
                    Button {
                        withAnimation(.snappy) { showCoordinates.toggle() }
                    } label: {
                        Label("Coordinates and time zone", systemImage: "globe")
                            .labelStyle(.iconOnly).frame(width: 44, height: 44)
                    }.accessibilityLabel("Coordinates and time zone")
                }.font(.subheadline.weight(.semibold)).foregroundStyle(theme.accent)
                if showCoordinates { coordinates }
            } else {
                ProFeatureRow(
                    title: "Plan beyond today", detail: "Any place and date, AR paths, reminders and weather",
                    action: { showPaywall = true })
            }
        }
    }

    private var coordinates: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Latitude", text: $latitudeText).keyboardType(.numbersAndPunctuation)
                TextField("Longitude", text: $longitudeText).keyboardType(.numbersAndPunctuation)
                Button("Apply") {
                    guard let lat = Double(latitudeText.replacingOccurrences(of: ",", with: ".")),
                        let lon = Double(longitudeText.replacingOccurrences(of: ",", with: ".")),
                        abs(lat) <= 90,
                        abs(lon) <= 180
                    else {
                        error = String(localized: "Enter a valid latitude and longitude.")
                        return
                    }
                    latitude = lat
                    longitude = lon
                    selectedName = nil
                    selectedID = nil
                    manual = true
                    lookUpZone(latitude: lat, longitude: lon)
                }.font(.subheadline.weight(.semibold))
            }.textFieldStyle(.roundedBorder)
            Picker(
                "Time zone",
                selection: Binding(
                    get: { zone },
                    set: {
                        zone = $0
                        zoneIsDevice = false
                    })
            ) {
                ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { id in
                    if let tz = TimeZone(identifier: id) { Text(verbatim: id).tag(tz) }
                }
            }
        }.transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func runSearch() {
        Task {
            do { results = try await PlaceLookup.search(search) } catch {
                self.error = String(
                    localized: "Address search is unavailable offline. Enter coordinates or drop a pin.")
            }
        }
    }

    private func useGPS() {
        selectedName = nil
        selectedID = nil
        latitude = sensors.location?.coordinate.latitude
        longitude = sensors.location?.coordinate.longitude
        zone = .current
        zoneIsDevice = true
    }

    // A dropped pin or typed coordinates take the place's own time zone, so a remote
    // place's times and "today" are its local ones. Offline the zone stays as it was, and
    // the line under the timeline says which zone that is.
    private func lookUpZone(latitude lat: Double, longitude lon: Double) {
        Task {
            guard let found = await PlaceLookup.timeZone(latitude: lat, longitude: lon),
                latitude == lat, longitude == lon
            else { return }
            zone = found
            zoneIsDevice = false
        }
    }

    // MARK: Planning

    private func planning(lat: Double, lon: Double) -> some View {
        let plan = DayPlanCache.plan(date: date, latitude: lat, longitude: lon, timeZone: zone)
        return VStack(alignment: .leading, spacing: 16) {
            timeCard(plan: plan, lat: lat, lon: lon)
            SkyMap(
                latitude: lat, longitude: lon, date: date, timeZone: zone, lines: entitlement.isPro,
                onPin: { coordinate in
                    if entitlement.isPro {
                        latitude = coordinate.latitude
                        longitude = coordinate.longitude
                        selectedName = nil
                        selectedID = nil
                        manual = true
                        lookUpZone(latitude: coordinate.latitude, longitude: coordinate.longitude)
                    } else {
                        showPaywall = true
                    }
                }
            ).frame(height: 260).clipShape(RoundedRectangle(cornerRadius: DirectorGlass.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: DirectorGlass.cardRadius, style: .continuous)
                        .strokeBorder(theme.glassBorder, lineWidth: 1).allowsHitTesting(false))
            HStack(spacing: 14) {
                legendDot(Color(hex: 0xFF9F0A), "Sun")
                legendDot(Color(hex: 0x64D2FF), "Moon")
                legendDot(theme.secondary, "Rise and set")
            }.font(.caption).foregroundStyle(theme.secondary)
            eventsCard(plan: plan)
            moonCard(plan: plan, lat: lat, lon: lon)
            if entitlement.isPro {
                WeatherCard(
                    latitude: lat, longitude: lon, date: date, imperial: store.profile?.unitsRaw == "imperial",
                    timeZone: zone)
                remindersCard(lat: lat, lon: lon)
            } else {
                FieldCard {
                    ProFeatureRow(
                        title: "Weather and golden hour reminders", detail: "Unlock Pro to plan your shoot day",
                        action: { showPaywall = true })
                }
            }
            Text(
                "Times assume a level, unobstructed horizon. Terrain, atmosphere and compass accuracy affect what you see."
            ).font(.caption).foregroundStyle(theme.secondary)
        }
    }

    private func timeCard(plan: DayPlan, lat: Double, lon: Double) -> some View {
        FieldCard {
            DirectorCardHeader(title: "Shoot date and time")
            HStack {
                DatePicker(
                    "Shoot date and time",
                    selection: Binding(
                        get: { date },
                        set: { value in
                            if entitlement.isPro || Calendar.current.isDateInToday(value) {
                                date = value
                            } else {
                                showPaywall = true
                            }
                        })
                ).labelsHidden().environment(\.timeZone, zone)
                Spacer(minLength: 0)
            }
            LightTimeline(plan: plan, latitude: lat, longitude: lon, date: $date, timeZone: zone)
            HStack {
                ForEach([0, 6, 12, 18], id: \.self) { hour in
                    Text(verbatim: String(format: "%02d", hour)).font(.caption2).monospacedDigit()
                    if hour != 18 { Spacer(minLength: 0) }
                }
                Spacer(minLength: 0)
                Text(verbatim: "24").font(.caption2).monospacedDigit()
            }.foregroundStyle(theme.secondary)
            zoneLine.font(.caption).foregroundStyle(theme.secondary)
        }
    }

    // Which clock the times are in, with the offset used on the chosen day.
    private var zoneLine: Text {
        let offset = ZoneOffset.text(zone, at: date)
        return zoneIsDevice
            ? Text("Times in this iPhone's time zone, \(zone.identifier) (\(offset))")
            : Text("Times in \(zone.identifier) (\(offset))")
    }

    private func eventsCard(plan: DayPlan) -> some View {
        FieldCard {
            DirectorCardHeader(title: "Today's light") {
                Text(
                    "Solar noon \(plan.noon.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone)))"
                ).font(.caption)
                    .foregroundStyle(theme.secondary)
            }
            VStack(spacing: 0) {
                ForEach(Array(plan.sunEvents.enumerated()), id: \.element.id) { index, event in
                    if index > 0 { DirectorHairline() }
                    HStack(spacing: 12) {
                        Circle().fill(LightPhase.color(for: event.name)).frame(width: 8, height: 8)
                        Text(LocalizedStringKey(event.name)).font(.callout)
                        Spacer(minLength: 8)
                        Text(event.date, style: .time).font(.callout.weight(.semibold)).monospacedDigit()
                    }.padding(.vertical, 10).opacity(event.date < date ? 0.55 : 1)
                }
            }
            if plan.sunEvents.isEmpty {
                Text("No horizon crossings on this date (polar day or night).").foregroundStyle(theme.secondary)
            }
            Text("Day length: \(dayLength(plan))").font(.caption).foregroundStyle(theme.secondary)
        }.environment(\.timeZone, zone)
    }

    private func moonCard(plan: DayPlan, lat: Double, lon: Double) -> some View {
        let moon = Lunar.position(date, latitude: lat, longitude: lon)
        let phase = Lunar.phase(date)
        return FieldCard {
            DirectorCardHeader(title: "Moon")
            HStack(spacing: 13) {
                DirectorBadge(symbol: moonSymbol(phase.fraction), size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(LocalizedStringKey(Lunar.phaseName(phase.fraction))).font(.callout.weight(.semibold))
                    Text("Illumination \(Int(phase.illumination*100))%").font(.subheadline)
                        .foregroundStyle(theme.secondary).monospacedDigit()
                    Text("Azimuth \(Int(moon.azimuth))° · Elevation \(Int(moon.elevation))°").font(.caption)
                        .foregroundStyle(theme.secondary).monospacedDigit()
                }
                Spacer(minLength: 0)
            }
            ForEach(plan.moonEvents) { event in
                DirectorHairline()
                HStack {
                    Image(systemName: event.name == "Moonrise" ? "moonrise" : "moonset")
                        .foregroundStyle(theme.secondary).accessibilityHidden(true)
                    Text(LocalizedStringKey(event.name)).font(.callout)
                    Spacer()
                    Text(event.date, style: .time).font(.callout.weight(.semibold)).monospacedDigit()
                }.accessibilityElement(children: .combine)
            }
            if plan.moonEvents.isEmpty {
                Text("No moonrise or moonset during this local day.").font(.caption).foregroundStyle(theme.secondary)
            }
        }.environment(\.timeZone, zone)
    }

    private func remindersCard(lat: Double, lon: Double) -> some View {
        FieldCard {
            DirectorCardHeader(title: "Golden hour alerts")
            Stepper("Reminder: \(reminderMinutes) min before", value: $reminderMinutes, in: 0...180, step: 5)
            Button("Set golden hour reminder") {
                Task {
                    do {
                        try await GoldenReminder.schedule(
                            locationID: selectedID ?? "\(lat),\(lon)",
                            name: selectedName ?? String(localized: "Selected location"), date: date, latitude: lat,
                            longitude: lon, timeZone: zone, minutes: reminderMinutes)
                        Haptics.success()
                        error = String(localized: "Reminder scheduled.")
                    } catch { self.error = error.localizedDescription }
                }
            }.primaryAction()
            Button {
                Task {
                    do {
                        try await GoldenHourActivityController.start(
                            place: selectedName ?? String(localized: "Selected location"), date: date,
                            latitude: lat, longitude: lon, timeZone: zone)
                        Haptics.success()
                        error = String(localized: "Golden hour countdown is on your Lock Screen.")
                    } catch {
                        Haptics.error()
                        self.error = error.localizedDescription
                    }
                }
            } label: {
                Label("Golden hour on Lock Screen", systemImage: "platter.filled.bottom.iphone")
                    .frame(maxWidth: .infinity)
            }.secondaryAction()
        }
    }

    // MARK: Helpers

    private func legendDot(_ color: Color, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
        }
    }
    private func dayLength(_ plan: DayPlan) -> String {
        "\(Int(plan.dayLength/3600))h \(Int(plan.dayLength.truncatingRemainder(dividingBy: 3600)/60))m"
    }
    // The next sunrise, golden hour or sunset after the selected time.
    private var nextEvent: (short: String, date: Date, rising: Bool)? {
        guard let latitude, let longitude else { return nil }
        let plan = DayPlanCache.plan(date: date, latitude: latitude, longitude: longitude, timeZone: zone)
        let names = ["Sunrise", "Evening golden hour begins", "Sunset"]
        guard
            let event = plan.sunEvents.filter({ names.contains($0.name) && $0.date > date }).min(by: {
                $0.date < $1.date
            })
        else { return nil }
        let short = event.name == "Evening golden hour begins" ? "Golden hour" : event.name
        return (short, event.date, event.name == "Sunrise")
    }
    private func moonSymbol(_ phase: Double) -> String {
        if phase < 0.03 || phase > 0.97 { return "moonphase.new.moon" }
        if phase < 0.22 { return "moonphase.waxing.crescent" }
        if phase < 0.28 { return "moonphase.first.quarter" }
        if phase < 0.47 { return "moonphase.waxing.gibbous" }
        if phase < 0.53 { return "moonphase.full.moon" }
        if phase < 0.72 { return "moonphase.waning.gibbous" }
        if phase < 0.78 { return "moonphase.last.quarter" }
        return "moonphase.waning.crescent"
    }
}

// The kind of light at a sun elevation, using the same thresholds as DayPlan:
// below −6° night, −6° to −4° blue hour, −4° to 6° golden hour, above 6° day.
enum LightPhase: Equatable {
    case night, blue, golden, day
    init(elevation: Double) {
        switch elevation {
        case ..<(-6): self = .night
        case ..<(-4): self = .blue
        case ..<6: self = .golden
        default: self = .day
        }
    }
    var title: String {
        switch self {
        case .night: "Night"
        case .blue: "Blue hour"
        case .golden: "Golden hour"
        case .day: "Daylight"
        }
    }
    // One flat colour per phase for the timeline bands.
    var band: Color {
        switch self {
        case .night: Color(hex: 0x1B2A4A)
        case .blue: Color(hex: 0x3A6FD8)
        case .golden: Color(hex: 0xFFA733)
        case .day: Color(hex: 0x8FC9FF)
        }
    }
    static func color(for event: String) -> Color {
        if event.contains("golden") { return LightPhase.golden.band }
        if event.contains("blue") { return LightPhase.blue.band }
        if event == "Sunrise" || event == "Sunset" { return Color(hex: 0xFF6A1F) }
        // Dawn and dusk: a grey-blue that stays visible on both white and black.
        return Color(hex: 0x6E7B99)
    }
}

// The day as coloured bands (night, blue, golden, day) sampled from the sun's
// elevation every 15 minutes, with a thumb to scrub the selected time.
struct LightTimeline: View {
    let plan: DayPlan
    let latitude: Double
    let longitude: Double
    @Binding var date: Date
    var timeZone: TimeZone = .current
    private var span: TimeInterval { max(1, plan.end.timeIntervalSince(plan.start)) }
    private var fraction: Double { min(1, max(0, date.timeIntervalSince(plan.start) / span)) }
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .leading) {
                Canvas { context, size in
                    let steps = 96
                    let step = size.width / CGFloat(steps)
                    for i in 0..<steps {
                        let t = plan.start.addingTimeInterval(span * (Double(i) + 0.5) / Double(steps))
                        let e = Astro.sun(t, latitude: latitude, longitude: longitude).elevation
                        let rect = CGRect(x: CGFloat(i) * step, y: 0, width: step + 0.5, height: size.height)
                        context.fill(Path(rect), with: .color(LightPhase(elevation: e).band))
                    }
                }
                .clipShape(Capsule())
                Circle().fill(.white).frame(width: 28, height: 28)
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                    .overlay(Circle().stroke(.black.opacity(0.08)))
                    .offset(x: CGFloat(fraction) * (w - 28))
            }
            .frame(height: 28)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    let f = min(1, max(0, (value.location.x - 14) / max(1, w - 28)))
                    date = plan.start.addingTimeInterval(min(span - 60, span * f))
                })
        }
        .frame(height: 28)
        .accessibilityElement()
        .accessibilityLabel("Time scrubber")
        .accessibilityValue(date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone)))
        .accessibilityAdjustableAction { direction in
            let delta: TimeInterval = direction == .increment ? 900 : -900
            let next = date.addingTimeInterval(delta)
            if next >= plan.start && next < plan.end { date = next }
        }
    }
}

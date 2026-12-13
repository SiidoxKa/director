import CoreLocation
import SwiftData
import SwiftUI

// Home in Steady's grammar: the date and a round settings button on top, one
// centred hero about the light (a countdown to the next golden hour, sunrise or
// the end of the light that is on), the two main actions as pills, then glass
// cards for the viewfinder, today's light, the weather and recent locations. A
// floating glass bar opens each tool. The glow turns to sunset amber while the
// sun here is in a golden-hour window.
struct HomeView: View {
    var isCovered = false
    var zoom: Namespace.ID? = nil
    let openTool: (DirectorTab) -> Void
    let openSettings: () -> Void
    @Environment(\.directorTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject private var store: DirectorStore
    @Query(sort: \ScoutLocation.createdAt, order: .reverse) private var locations: [ScoutLocation]
    @StateObject private var sensors = FieldSensors()
    @EnvironmentObject private var entitlement: EntitlementManager
    @State private var paywall = false
    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let now = clock(context.date)
                let mood = DirectorMood(
                    latitude: place?.coordinate.latitude, longitude: place?.coordinate.longitude, now: now)
                ScrollView {
                    // Wide screens (iPhone Duo unfolded, iPad) put the cards in two columns.
                    ViewThatFits(in: .horizontal) {
                        layout(now: now, wide: true).frame(minWidth: 820)
                        layout(now: now, wide: false)
                    }
                    .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 24)
                    .frame(maxWidth: 1100).frame(maxWidth: .infinity)
                }
                // The bar floats over the content; the inset keeps the last card clear of it.
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    HomeLauncherBar(zoom: zoom, open: openTool)
                }
                .directorScreenBackground(.full, mood: mood)
                .environment(\.directorMood, mood)
            }
            // Home draws its own top row instead of a toolbar: on iPhone Duo, iOS moves
            // toolbars into a side bar where a light glyph vanishes.
            .toolbar(.hidden, for: .navigationBar)
            .task {
                // Never prompt on launch; only refresh light when access was already given.
                let status = CLLocationManager().authorizationStatus
                if status == .authorizedWhenInUse || status == .authorizedAlways {
                    sensors.start(motion: false, heading: false)
                }
            }
            .onDisappear { sensors.stop() }
            .sheet(isPresented: $paywall) { PaywallView().directorAppearance() }
        }
        .accessibilityIdentifier("director-home")
    }

    // The place Home knows about: the device's last fix, if location was already allowed.
    private var place: CLLocation? {
        #if DEBUG
            if let pinned = HomeLightDebug.pinned { return pinned.location }
        #endif
        return sensors.location
    }
    private func clock(_ date: Date) -> Date {
        #if DEBUG
            if let pinned = HomeLightDebug.pinned { return pinned.now }
        #endif
        return date
    }

    @ViewBuilder private func layout(now: Date, wide: Bool) -> some View {
        let today = lightDay(now)
        VStack(alignment: .leading, spacing: 16) {
            topRow(now).entrance(0)
            HomeHero(now: now, today: today, tomorrowSunrise: tomorrowSunrise(now), setup: setup)
                .padding(.top, 30).entrance(0)
            actions.padding(.top, 14).padding(.bottom, 2).frame(maxWidth: 560).frame(maxWidth: .infinity)
                .entrance(1)
            if wide {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        viewfinderCard
                        lightCard(now: now, today: today)
                    }
                    VStack(spacing: 16) {
                        weatherCard
                        recent
                    }
                }.entrance(2)
            } else {
                viewfinderCard.entrance(2)
                lightCard(now: now, today: today).entrance(3)
                weatherCard.entrance(4)
                recent.entrance(5)
            }
        }
    }

    private var setup: CameraSetup { store.lastViewfinderSelection?.setup ?? CameraSetup() }

    // Today's light events at the known place, from the cached day plan.
    private func lightDay(_ now: Date) -> GoldenHourDay? {
        guard let place else { return nil }
        let plan = DayPlanCache.plan(
            date: now, latitude: place.coordinate.latitude, longitude: place.coordinate.longitude, timeZone: .current)
        func event(_ name: String) -> Date? { plan.sunEvents.first { $0.name == name }?.date }
        return GoldenHourDay(
            sunrise: event("Sunrise"), morningGoldenEnd: event("Morning golden hour ends"),
            goldenStart: event("Evening golden hour begins"), sunset: event("Sunset"),
            blueEnd: event("Evening golden hour ends / blue hour begins"))
    }
    private func tomorrowSunrise(_ now: Date) -> Date? {
        guard let place, let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now) else { return nil }
        return DayPlanCache.plan(
            date: tomorrow, latitude: place.coordinate.latitude, longitude: place.coordinate.longitude,
            timeZone: .current
        ).sunEvents.first { $0.name == "Sunrise" }?.date
    }

    // MARK: Top row and actions

    private func topRow(_ now: Date) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Text(now, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                .font(.subheadline.weight(.medium))
                .foregroundStyle(theme.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if !isCovered {
                Button(action: openSettings) {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(DirectorRoundButtonStyle())
                .accessibilityLabel("Settings").accessibilityIdentifier("settings")
            }
        }
        .padding(.leading, 4)
        .frame(minHeight: 44)
    }

    // The two main ways in, side by side; stacked at accessibility text sizes.
    private var actions: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button {
                openTool(.viewfinder)
            } label: {
                Label(DirectorTab.viewfinder.title, systemImage: DirectorTab.viewfinder.symbol)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .buttonStyle(DirectorSolidPillStyle())
            Button {
                openTool(.scout)
            } label: {
                Label(DirectorTab.scout.title, systemImage: DirectorTab.scout.symbol)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .buttonStyle(DirectorGlassPillStyle())
        }
    }

    // MARK: Cards

    private var viewfinderCard: some View {
        Button {
            openTool(.viewfinder)
        } label: {
            ViewfinderCard(setup: setup)
        }
        .pressable(0.98)
        .accessibilityHint(Text(DirectorTab.viewfinder.detail))
    }

    private func lightCard(now: Date, today: GoldenHourDay?) -> some View {
        Button {
            openTool(.sun)
        } label: {
            LightTodayCard(now: now, today: today)
        }
        .pressable(0.98)
        .accessibilityHint(Text(DirectorTab.sun.detail))
    }

    // Today's evening golden hour at the known place, for the weather card.
    private var goldenHour: Date? { lightDay(Date())?.goldenStart }

    // While a tool covers Home, keep these out of VoiceOver and idle.
    @ViewBuilder private var weatherCard: some View {
        if !isCovered {
            HomeWeatherCard(
                location: sensors.location, goldenHour: goldenHour,
                imperial: store.profile?.unitsRaw == "imperial", isPro: entitlement.isPro,
                openPro: { paywall = true })
        }
    }
    @ViewBuilder private var recent: some View {
        if !isCovered { RecentLocations(locations: Array(locations.prefix(3)), open: { openTool(.scout) }) }
    }
}

// The floating glass capsule that opens each tool from Home: thin glyphs with
// tiny labels, Home itself marked by a darker inner capsule. Each tool's item
// is where that tool zooms out from.
private struct HomeLauncherBar: View {
    let zoom: Namespace.ID?
    let open: (DirectorTab) -> Void
    @Environment(\.directorTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 4) {
            item(title: "Home", symbol: "house")
                .background(Capsule().fill(Color.black.opacity(colorScheme == .dark ? 0.28 : 0.06)))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isSelected)
            ForEach(DirectorTab.allCases) { tool in
                Button {
                    open(tool)
                } label: {
                    item(title: tool.title, symbol: tool.symbol)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(tool.title))
                .accessibilityHint(Text(tool.detail))
                .accessibilityIdentifier("home-\(tool.rawValue)")
                .modifier(ZoomSource(id: tool, namespace: zoom))
            }
        }
        .padding(6)
        .directorGlass(cornerRadius: DirectorGlass.pill)
        .frame(maxWidth: 460)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
    }

    private func item(title: LocalizedStringKey, symbol: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 19, weight: .regular)).frame(height: 24)
            Text(title).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(theme.text)
        .frame(maxWidth: .infinity, minHeight: 50)
        .contentShape(Capsule())
    }
}

// Marks a launcher item as the origin of the zoom into its tool.
private struct ZoomSource: ViewModifier {
    let id: DirectorTab
    let namespace: Namespace.ID?
    func body(content: Content) -> some View {
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace)
        } else {
            content
        }
    }
}

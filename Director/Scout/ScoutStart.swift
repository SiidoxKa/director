import SwiftData
import SwiftUI

// Fast entry into quick scouting: nearest saved locations first, or one tap to
// create a Library location at the current position. Works offline; without a
// recent GPS fix the new location keeps unknown coordinates.
struct ScoutStart: View {
    let openPro: () -> Void
    let done: () -> Void
    @Query(sort: \ScoutLocation.createdAt, order: .reverse) private var locations: [ScoutLocation]
    @EnvironmentObject private var entitlement: EntitlementManager
    @Environment(\.modelContext) private var context
    @StateObject private var sensors = FieldSensors()
    @State private var started: ScoutLocation?
    @State private var error: String?
    var body: some View {
        List {
            Section {
                Button {
                    createHere()
                } label: {
                    Label("New location here", systemImage: "mappin.and.ellipse").font(.headline)
                }.frame(minHeight: 44).accessibilityIdentifier("scout-new-here")
                Text(
                    fix == nil
                        ? "No GPS fix yet. The location is saved without coordinates."
                        : "Uses your current GPS position."
                )
                .font(.caption)
            }.directorRows()
            Section("Choose current location") {
                ForEach(sorted) { location in
                    Button {
                        Haptics.tap()
                        started = location
                    } label: {
                        HStack {
                            Text(location.name)
                            Spacer()
                            if let meters = distance(location) {
                                Text(ScoutDistance.label(meters)).font(.caption).monospacedDigit()
                            }
                        }
                    }
                }
                if locations.isEmpty { Text("No saved locations yet.") }
            }.directorRows()
        }.directorList()
            .navigationTitle("Start scouting")
            .navigationDestination(item: $started) { location in
                ViewfinderView(openPro: openPro, location: location, quick: true).navigationTitle(location.name)
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done", action: done) } }
            .onAppear { sensors.start(motion: false, heading: false) }
            .onDisappear { sensors.stop() }
            .alert("Could not save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: {
                Text(error ?? "")
            }
    }
    private var fix: (latitude: Double, longitude: Double)? {
        guard let location = sensors.location, abs(location.timestamp.timeIntervalSinceNow) < 120 else { return nil }
        return (location.coordinate.latitude, location.coordinate.longitude)
    }
    private func distance(_ location: ScoutLocation) -> Double? {
        ScoutDistance.meters(from: fix?.latitude, fix?.longitude, to: location.latitude, location.longitude)
    }
    private var sorted: [ScoutLocation] {
        locations.sorted { a, b in
            let (x, y) = (distance(a) ?? .infinity, distance(b) ?? .infinity)
            return x == y ? a.createdAt > b.createdAt : x < y
        }
    }
    private func createHere() {
        let name = String(localized: "Scout \(Date().formatted(date: .abbreviated, time: .shortened))")
        do {
            let location = try ScoutRepository.addLocation(
                name: name, latitude: fix?.latitude, longitude: fix?.longitude, project: nil,
                isPro: entitlement.isPro, context: context)
            ReviewPrompt.shared.noteLocationSaved(context: context)
            Haptics.success()
            started = location
            guard let lat = location.latitude, let lon = location.longitude else { return }
            // The address is a convenience: offline scouting keeps the coordinates.
            Task {
                guard let (address, zone) = await PlaceLookup.reverse(latitude: lat, longitude: lon),
                    location.address.isEmpty
                else { return }
                location.address = address
                location.timeZoneIdentifier = zone.identifier
                try? context.save()
            }
        } catch ScoutError.limit {
            openPro()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

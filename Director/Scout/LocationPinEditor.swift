import SwiftData
import SwiftUI

struct LocationPinEditor: View {
    @Bindable var location: ScoutLocation
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @StateObject private var sensors = FieldSensors()
    @State private var latitude = ""
    @State private var longitude = ""
    @State private var zone = TimeZone.current.identifier
    // True once the user picks a zone: saving then keeps it instead of looking one up.
    @State private var zonePicked = false
    @State private var saving = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Group {
                    TextField("Latitude", text: $latitude).keyboardType(.numbersAndPunctuation)
                    TextField("Longitude", text: $longitude).keyboardType(.numbersAndPunctuation)
                    Button("Use current GPS") {
                        sensors.start(motion: false, heading: false)
                        if let fix = sensors.location {
                            latitude = String(fix.coordinate.latitude)
                            longitude = String(fix.coordinate.longitude)
                        }
                    }
                    if let lat = Double(latitude), let lon = Double(longitude), abs(lat) <= 90, abs(lon) <= 180 {
                        SkyMap(
                            latitude: lat, longitude: lon, date: location.plannedShoot ?? Date(),
                            timeZone: TimeZone(identifier: zone) ?? .current, lines: false,
                            onPin: { c in
                                latitude = String(c.latitude)
                                longitude = String(c.longitude)
                            }
                        ).frame(height: 320)
                    }
                    Picker(
                        "Time zone",
                        selection: Binding(
                            get: { zone },
                            set: {
                                zone = $0
                                zonePicked = true
                            })
                    ) {
                        ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text(verbatim: $0).tag($0) }
                    }
                    Text(
                        "Set the location’s time zone for accurate local shoot times, especially across daylight saving changes."
                    ).font(.caption)
                }.directorRows()
            }.directorList().navigationTitle("Edit GPS pin").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.disabled(saving)
                }
            }
            .task {
                latitude = location.latitude.map { String($0) } ?? ""
                longitude = location.longitude.map { String($0) } ?? ""
                zone = location.timeZoneIdentifier
            }
            .onDisappear { sensors.stop() }
            .onChange(of: sensors.location) { _, fix in
                if let fix {
                    latitude = String(fix.coordinate.latitude)
                    longitude = String(fix.coordinate.longitude)
                }
            }
            .alert("Could not save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }
    private func save() async {
        guard !saving else { return }
        guard let lat = Double(latitude.replacingOccurrences(of: ",", with: ".")),
            let lon = Double(longitude.replacingOccurrences(of: ",", with: ".")), abs(lat) <= 90, abs(lon) <= 180
        else {
            error = String(localized: "Enter a valid latitude and longitude.")
            return
        }
        saving = true
        defer { saving = false }
        // A new or moved pin takes the place's own time zone, unless one was picked here.
        // Offline or slow, the zone stays as it is.
        if !zonePicked, lat != location.latitude || lon != location.longitude,
            let found = await PlaceLookup.timeZone(latitude: lat, longitude: lon, within: .seconds(3))
        {
            zone = found.identifier
        }
        location.latitude = lat
        location.longitude = lon
        location.timeZoneIdentifier = zone
        do {
            try context.save()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

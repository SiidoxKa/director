import SwiftData
import SwiftUI

struct NewLocation: View {
    let project: ScoutProject?
    let openPro: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var entitlement: EntitlementManager
    @StateObject private var sensors = FieldSensors()
    @State private var name = ""
    @State private var address = ""
    @State private var latitude = ""
    @State private var longitude = ""
    @State private var zone = TimeZone.current.identifier
    // The coordinates `zone` was looked up for, so saving them needs no second lookup.
    @State private var zoneFor: [Double]?
    @State private var saving = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Group {
                    TextField("Location name", text: $name).accessibilityIdentifier("location-name")
                    TextField("Address", text: $address)
                    Button("Use current GPS") {
                        sensors.start(motion: false, heading: false)
                        if let fix = sensors.location {
                            latitude = String(fix.coordinate.latitude)
                            longitude = String(fix.coordinate.longitude)
                            Task {
                                if let result = await PlaceLookup.reverse(
                                    latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude)
                                {
                                    address = result.0
                                    zone = result.1.identifier
                                    zoneFor = [fix.coordinate.latitude, fix.coordinate.longitude]
                                }
                            }
                        }
                    }
                    TextField("Latitude", text: $latitude).keyboardType(.numbersAndPunctuation)
                    TextField("Longitude", text: $longitude).keyboardType(.numbersAndPunctuation)
                    Text("GPS coordinates save offline. Address lookup needs a connection.").font(.caption)
                }.directorRows()
            }.directorList().navigationTitle("New location").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(saving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("save-location")
                }
            }
            .onChange(of: sensors.location) { _, fix in
                if latitude.isEmpty, let fix {
                    latitude = String(fix.coordinate.latitude)
                    longitude = String(fix.coordinate.longitude)
                    Task {
                        if let result = await PlaceLookup.reverse(
                            latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude)
                        {
                            address = result.0
                            zone = result.1.identifier
                            zoneFor = [fix.coordinate.latitude, fix.coordinate.longitude]
                        }
                    }
                }
            }
            .onDisappear { sensors.stop() }
            .alert("Could not save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }
    private func save() async {
        guard !saving else { return }
        let lat = Double(latitude.replacingOccurrences(of: ",", with: "."))
        let lon = Double(longitude.replacingOccurrences(of: ",", with: "."))
        if !latitude.isEmpty || !longitude.isEmpty {
            guard let lat, let lon, abs(lat) <= 90, abs(lon) <= 180 else {
                error = String(localized: "Enter a valid latitude and longitude.")
                return
            }
        }
        saving = true
        defer { saving = false }
        // Typed coordinates take the place's own time zone; offline or slow, the zone stays.
        if let lat, let lon, zoneFor != [lat, lon],
            let found = await PlaceLookup.timeZone(latitude: lat, longitude: lon, within: .seconds(3))
        {
            zone = found.identifier
            zoneFor = [lat, lon]
        }
        do {
            _ = try ScoutRepository.addLocation(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines), latitude: lat, longitude: lon,
                project: project, isPro: entitlement.isPro, context: context, address: address, timeZone: zone)
            ReviewPrompt.shared.noteLocationSaved(context: context)
            Haptics.success()
            dismiss()
        } catch ScoutError.limit { openPro() } catch {
            context.rollback()
            self.error = error.localizedDescription
        }
    }
}

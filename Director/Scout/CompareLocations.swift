import SwiftUI

struct CompareLocations: View {
    @EnvironmentObject private var entitlement: EntitlementManager
    let locations: [ScoutLocation]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Group {
                if entitlement.isPro {
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 20) {
                            ForEach(locations) { l in
                                ScrollView {
                                    VStack(alignment: .leading, spacing: 16) {
                                        Text(l.name).font(.title2.bold())
                                        if let image = LocalFiles.thumbnail(l.media.first?.cleanRelativePath) {
                                            Image(uiImage: image).resizable().scaledToFit()
                                        }
                                        Text(l.address)
                                        Text(LocalizedStringKey(l.statusRaw.capitalized))
                                        Text("Rating: \(l.rating) / 5").monospacedDigit()
                                        if let lat = l.latitude, let lon = l.longitude, let date = l.plannedShoot {
                                            let p = Astro.sun(date, latitude: lat, longitude: lon)
                                            // The shoot time in the location's own zone, not this iPhone's.
                                            let zone = TimeZone(identifier: l.timeZoneIdentifier) ?? .current
                                            Text(
                                                date.formatted(
                                                    Date.FormatStyle(date: .numeric, time: .shortened, timeZone: zone)))
                                            Text("Sun elevation \(Int(p.elevation))°")
                                            Text("Sun azimuth \(Int(p.azimuth))°")
                                        }
                                        ForEach(l.checklist) { item in
                                            Label(
                                                LocalizedStringKey(
                                                    ChecklistKind(rawValue: item.kindRaw)?.title ?? item.kindRaw),
                                                systemImage: item.isChecked ? "checkmark.square" : "square")
                                            Text(item.notes).font(.caption)
                                        }
                                        Text(l.notes)
                                        Text(l.contactName)
                                        Text(l.phone)
                                    }.padding(18).frame(width: 300, alignment: .leading).directorGlass()
                                        .padding(.vertical, 12)
                                }
                            }
                        }.padding(.horizontal, 20)
                    }
                } else {
                    ContentUnavailableView("Compare requires Pro", systemImage: "lock")
                }
            }.directorScreenBackground().navigationTitle("Compare locations").toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }
}
extension ChecklistKind {
    var title: String {
        switch self {
        case .power: "Power / supply type"
        case .truckParking: "Truck parking"
        case .toilets: "Toilets"
        case .greenRoom: "Green room / makeup"
        case .noise: "Noise level"
        case .mobileSignal: "Mobile signal"
        case .accessHours: "Access hours"
        case .loadIn: "Load-in / stairs / elevator"
        case .permits: "Permits required"
        case .fee: "Location fee"
        case .security: "Security"
        }
    }
}

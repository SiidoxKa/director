import MapKit
import SwiftData
import SwiftUI

struct LocationList: View {
    @State private var showPaywall = false
    let project: ScoutProject?
    let openPro: () -> Void
    @Query(sort: \ScoutLocation.createdAt, order: .reverse) private var all: [ScoutLocation]
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var entitlement: EntitlementManager
    @State private var status = "all"
    @State private var type = ""
    @State private var rating = 0
    @State private var map = false
    @State private var filters = false
    @State private var add = false
    @State private var compareMode = false
    @State private var selected: Set<UUID> = []
    @State private var compare = false
    @State private var deletion: ScoutLocation?
    @State private var error: String?
    var locations: [ScoutLocation] {
        all.filter {
            $0.project?.id == project?.id && (status == "all" || $0.statusRaw == status)
                && (type.isEmpty || $0.type.localizedCaseInsensitiveContains(type)) && $0.rating >= rating
        }
    }
    var body: some View {
        List {
            Section {
                Toggle("Map view", isOn: $map)
                DisclosureGroup("Filter locations", isExpanded: $filters) {
                    Picker("Status", selection: $status) {
                        Text("All statuses").tag("all")
                        ForEach(LocationStatus.allCases, id: \.self) {
                            Text(LocalizedStringKey($0.rawValue.capitalized)).tag($0.rawValue)
                        }
                    }
                    TextField("Filter by location type", text: $type)
                    Stepper("Minimum rating: \(rating)", value: $rating, in: 0...5)
                }
                Button {
                    if entitlement.isPro { compareMode.toggle() } else { showPaywall = true }
                } label: {
                    Label("Compare locations", systemImage: entitlement.isPro ? "square.split.2x1" : "lock")
                }
                if compareMode {
                    Button("Compare \(selected.count) selected") { compare = true }.disabled(selected.count < 2)
                }
            }.directorRows()
            if map {
                Map {
                    ForEach(locations) { l in
                        if let lat = l.latitude, let lon = l.longitude {
                            Annotation(l.name, coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)) {
                                NavigationLink {
                                    LocationDetail(location: l, openPro: openPro)
                                } label: {
                                    Image(systemName: "mappin.circle.fill").font(.title).foregroundStyle(l.pinColor)
                                }
                            }
                        }
                    }
                }.frame(height: 320).directorRows()
            }
            Section("Locations") {
                ForEach(locations) { l in
                    if compareMode {
                        Button {
                            if selected.contains(l.id) {
                                selected.remove(l.id)
                            } else if selected.count < 3 {
                                selected.insert(l.id)
                            }
                        } label: {
                            HStack {
                                row(l)
                                Spacer()
                                Image(systemName: selected.contains(l.id) ? "checkmark.circle.fill" : "circle")
                            }
                        }
                    } else {
                        NavigationLink {
                            LocationDetail(location: l, openPro: openPro)
                        } label: {
                            row(l)
                        }.swipeActions { Button("Delete", role: .destructive) { deletion = l } }
                    }
                }
            }.directorRows()
            if locations.isEmpty { Text("No matching locations yet.").directorRows() }
        }.directorList().sensoryFeedback(.selection, trigger: status).sensoryFeedback(.selection, trigger: rating)
            .sensoryFeedback(.selection, trigger: map).sheet(isPresented: $showPaywall) { PaywallView().directorAppearance() }.navigationTitle(
            project?.title ?? String(localized: "Location Library")
        )
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if FeatureAccess.canAddLocation(totalCount: all.count, isPro: entitlement.isPro) {
                        add = true
                    } else {
                        showPaywall = true
                    }
                } label: {
                    Label("New location", systemImage: "plus")
                }.accessibilityIdentifier("new-location")
            }
        }
        .onChange(of: locations.map(\.id)) { _, ids in selected.formIntersection(Set(ids)) }
        .onChange(of: entitlement.isPro) { _, pro in
            if !pro {
                compareMode = false
                compare = false
                selected.removeAll()
            }
        }
        .sheet(isPresented: $add) { NewLocation(project: project, openPro: openPro).directorAppearance() }
        .sheet(isPresented: $compare) {
            CompareLocations(locations: locations.filter { selected.contains($0.id) }).directorAppearance()
        }
        .confirmationDialog(
            "Delete this location and its media?",
            isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Haptics.warning()
                if let deletion {
                    do { try ScoutRepository.delete(deletion, context: context) } catch {
                        self.error = error.localizedDescription
                    }
                }
                deletion = nil
            }
        }
        .alert("Could not save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }
    private func row(_ l: ScoutLocation) -> some View {
        HStack {
            if let image = LocalFiles.thumbnail(l.media.first?.cleanRelativePath) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 72, height: 60).clipped()
            }
            VStack(alignment: .leading) {
                Text(l.name).font(.headline)
                Text(l.address).font(.caption).lineLimit(2)
                HStack {
                    Text(LocalizedStringKey(l.statusRaw.capitalized)).foregroundStyle(l.pinColor)
                    Text(verbatim: String(repeating: "★", count: max(0, min(5, l.rating))))
                }.font(.caption)
            }
        }
    }
}
extension ScoutLocation {
    var pinColor: Color {
        switch status {
        case .option: .orange
        case .confirmed: .green
        case .rejected: .red
        }
    }
}

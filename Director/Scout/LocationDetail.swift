import AVFoundation
import PhotosUI
import SwiftData
import SwiftUI

struct LocationDetail: View {
    @State private var showPaywall = false
    @Bindable var location: ScoutLocation
    let openPro: () -> Void
    @Query private var projects: [ScoutProject]
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var entitlement: EntitlementManager
    @EnvironmentObject private var store: DirectorStore
    @StateObject private var audio = AudioField()
    @StateObject private var sensors = FieldSensors()
    @State private var awaitingHeading = false
    @State private var quick = false
    @State private var capture = false
    @State private var pin = false
    @State private var export = false
    @State private var noise = false
    @State private var error: String?
    @State private var imports: [PhotosPickerItem] = []
    @State private var importing = false
    @State private var frame: ScoutMedia?
    @State private var shotSaveFailed = false
    var body: some View {
        Form {
            Section("Location") {
                TextField("Location name", text: $location.name)
                TextField("Address", text: $location.address)
                Picker(
                    "Project",
                    selection: Binding<UUID?>(
                        get: { location.project?.id }, set: { id in location.project = projects.first { $0.id == id } })
                ) {
                    Text("Library").tag(nil as UUID?)
                    ForEach(projects) { Text($0.title).tag(Optional($0.id)) }
                }
                Picker("Category", selection: $location.categoryRaw) {
                    ForEach(LocationCategory.allCases, id: \.self) {
                        Text(LocalizedStringKey($0.rawValue.capitalized)).tag($0.rawValue)
                    }
                }
                TextField("Type: house, beach, office…", text: $location.type)
                Picker("Status", selection: $location.statusRaw) {
                    ForEach(LocationStatus.allCases, id: \.self) {
                        Text(LocalizedStringKey($0.rawValue.capitalized)).tag($0.rawValue)
                    }
                }
                Picker("Rating", selection: $location.rating) {
                    Text("Unrated").tag(0)
                    ForEach(1...5, id: \.self) { Text(verbatim: String(repeating: "★", count: $0)).tag($0) }
                }
                Button("Edit GPS pin") { pin = true }
                if let lat = location.latitude, let lon = location.longitude {
                    SkyMap(
                        latitude: lat, longitude: lon, date: location.plannedShoot ?? Date(), timeZone: zone,
                        lines: entitlement.isPro
                    ).frame(height: 200)
                }
            }.directorRows()
            Section("Photos and frames") {
                HStack {
                    Button {
                        capture = true
                    } label: {
                        Label("Viewfinder", systemImage: "viewfinder")
                    }
                    Spacer()
                    Button {
                        if entitlement.isPro { quick = true } else { showPaywall = true }
                    } label: {
                        Label("Start scouting", systemImage: entitlement.isPro ? "camera.fill" : "lock")
                    }
                }.buttonStyle(.borderless).frame(minHeight: 52)
                PhotosPicker(selection: $imports, maxSelectionCount: 20, matching: .images) {
                    Label("Import photos", systemImage: "photo.badge.plus")
                }.disabled(importing)
                if importing { ProgressView() }
                if !location.media.isEmpty {
                    ScrollView(.horizontal) {
                        LazyHStack {
                            ForEach(location.media.sorted { $0.capturedAt > $1.capturedAt }) { media in
                                Button {
                                    frame = media
                                } label: {
                                    if let image = LocalFiles.thumbnail(media.cleanRelativePath) {
                                        Image(uiImage: image).resizable().scaledToFill().frame(width: 140, height: 100)
                                            .clipped()
                                    }
                                }.buttonStyle(.plain)
                            }
                        }
                    }.frame(height: 100)
                }
            }.directorRows()
            lightSection
            Section("Contacts") {
                TextField("Contact person", text: $location.contactName)
                TextField("Phone", text: $location.phone).keyboardType(.phonePad)
                TextField("Owner / manager", text: $location.owner)
                if let phone = phoneURL { Link("Call contact", destination: phone) }
                if let whatsapp = whatsAppURL { Link("Open WhatsApp", destination: whatsapp) }
            }.directorRows()
            ShotListSection(location: location, store: ShotStore.shared)
            Section("Tech scout checklist") {
                ForEach(location.checklist.sorted { $0.kindRaw < $1.kindRaw }) { item in ChecklistRow(item: item) }
                Button {
                    noise = true
                } label: {
                    Label("Measure relative noise", systemImage: "waveform")
                }.disabled(audio.recording)
            }.directorRows()
            Section("Notes") {
                TextEditor(text: $location.notes).frame(minHeight: 140).accessibilityLabel("Location notes")
            }.directorRows()
            Section("Voice notes") {
                Button {
                    if audio.recording { audio.stop() } else { Task { await audio.start() } }
                } label: {
                    Label(
                        audio.recording ? "Stop recording" : "Record voice note",
                        systemImage: audio.recording ? "stop.circle.fill" : "mic")
                }.frame(minHeight: 44)
                if audio.recording { Text("Recording \(Int(audio.elapsed)) / 120 seconds").monospacedDigit() }
                ForEach(location.voiceMemos.sorted { $0.recordedAt < $1.recordedAt }) { memo in
                    Button {
                        audio.play(memo.relativePath)
                    } label: {
                        HStack {
                            Image(systemName: "play.circle")
                            Text(memo.recordedAt, style: .time)
                            Spacer()
                            Text(verbatim: "\(Int(memo.duration)) s").monospacedDigit()
                        }
                    }.swipeActions {
                        Button("Delete", role: .destructive) {
                            Haptics.warning()
                            let path = memo.relativePath
                            audio.stopPlayback()
                            context.delete(memo)
                            do {
                                try context.save()
                                LocalFiles.remove([path])
                                // Never re-add a deleted memo whose save had not gone through yet.
                                if audio.finished == path { audio.finished = nil }
                            } catch {
                                context.rollback()
                                self.error = error.localizedDescription
                            }
                        }
                    }
                }
            }.directorRows()
            Section { Button("Export scout report") { export = true } }.directorRows()
        }.directorList().scrollDismissesKeyboard(.interactively)
            .sensoryFeedback(.selection, trigger: location.statusRaw)
            .sensoryFeedback(.selection, trigger: location.rating)
            .sensoryFeedback(.selection, trigger: location.categoryRaw)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        UIApplication.shared.sendAction(
                            #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                    }
                    .accessibilityLabel("Dismiss keyboard").accessibilityIdentifier("keyboard-dismiss")
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView().directorAppearance() }.navigationTitle(location.name)
            .task {
                for kind in ChecklistKind.allCases
                where !location.checklist.contains(where: { $0.kindRaw == kind.rawValue }) {
                    let item = ChecklistItem(kind: kind)
                    item.location = location
                    context.insert(item)
                }
                save()
            }
            .onChange(of: digest) { _, _ in save() }
            .onChange(of: entitlement.isPro) { _, pro in
                if !pro { quick = false }
            }
            .onChange(of: sensors.heading) { _, heading in
                if awaitingHeading, let heading {
                    location.shootingHeading = heading
                    awaitingHeading = false
                    sensors.stop()
                }
            }
            .onChange(of: audio.finished) { _, path in
                if let path { persistMemo(path) }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in
                if audio.recording { audio.stop() }
                audio.stopPlayback()
            }
            .onDisappear {
                if audio.recording { audio.stop() }
                if let path = audio.finished { persistMemo(path) }
                audio.stopPlayback()
                sensors.stop()
                save()
            }
            .task(id: imports) { await importPhotos() }
            .sheet(isPresented: $pin) { LocationPinEditor(location: location).directorAppearance() }
            .sheet(isPresented: $capture) {
                NavigationStack {
                    ViewfinderView(openPro: openPro, location: location).toolbar {
                        ToolbarItem(placement: .topBarTrailing) { Button("Done") { capture = false } }
                    }
                }.directorAppearance()
            }
            .fullScreenCover(isPresented: $quick) {
                NavigationStack {
                    ViewfinderView(openPro: openPro, location: location, quick: true).navigationTitle(location.name)
                        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { quick = false } } }
                }.directorAppearance()
            }
            .sheet(isPresented: $noise) {
                NoiseMeter { level in
                    location.checklist.first { $0.kindRaw == "noise" }?.measuredNoiseDBFS = level
                    save()
                }.directorAppearance()
            }
            .sheet(isPresented: $export) {
                ExportView(locations: [location], project: location.project).directorAppearance()
            }
            .sheet(item: $frame) { FrameReview(media: $0, openPro: openPro).directorAppearance() }
            .alert(
                "Location",
                isPresented: Binding(
                    get: { error != nil || audio.error != nil },
                    set: {
                        if !$0 {
                            error = nil
                            audio.error = nil
                        }
                    })
            ) {
                Button("OK") {
                    error = nil
                    audio.error = nil
                }
            } message: {
                Text(error ?? audio.error ?? "")
            }
            .onReceive(ShotStore.shared.$saveError.compactMap { $0 }.receive(on: DispatchQueue.main)) { _ in
                ShotStore.shared.saveError = nil
                shotSaveFailed = true
            }
            .alert("Could not save", isPresented: $shotSaveFailed) {
                Button("OK") {}
            } message: {
                Text("The change was not saved. Check available storage and try again.")
            }
    }
    private var zone: TimeZone { TimeZone(identifier: location.timeZoneIdentifier) ?? .current }
    private var digest: String {
        [
            location.name, location.address, location.type, location.categoryRaw, location.statusRaw,
            String(location.rating), location.contactName, location.phone, location.owner, location.notes,
            location.project?.id.uuidString ?? "", String(location.plannedShoot?.timeIntervalSince1970 ?? 0),
            String(location.shootingHeading ?? -1),
        ].joined(separator: "|")
    }
    private var phoneURL: URL? {
        let n = location.phone.filter { "0123456789+".contains($0) }
        return n.isEmpty ? nil : URL(string: "tel:\(n)")
    }
    private var whatsAppURL: URL? {
        let n = location.phone.filter { $0.isNumber }
        return n.isEmpty ? nil : URL(string: "https://wa.me/\(n)")
    }
    // Once the memo is saved the recorder forgets it, so leaving the screen cannot re-add a
    // memo the user deleted since. A failed save keeps it pending; leaving retries it.
    private func persistMemo(_ path: String) {
        if !location.voiceMemos.contains(where: { $0.relativePath == path }) {
            let memo = VoiceMemo(relativePath: path, duration: audio.elapsed)
            memo.recordedAt = Date().addingTimeInterval(-audio.elapsed)
            memo.location = location
            context.insert(memo)
        }
        do {
            try context.save()
            if audio.finished == path { audio.finished = nil }
        } catch { self.error = error.localizedDescription }
    }
    private func save() { do { try context.save() } catch { self.error = error.localizedDescription } }
    @ViewBuilder private var lightSection: some View {
        Section("Shoot day and light") {
            Toggle(
                "Planned shoot",
                isOn: Binding(get: { location.plannedShoot != nil }, set: { location.plannedShoot = $0 ? Date() : nil })
            )
            if location.plannedShoot != nil {
                DatePicker(
                    "Shoot date and time",
                    selection: Binding(get: { location.plannedShoot ?? Date() }, set: { location.plannedShoot = $0 })
                ).environment(\.timeZone, zone)
            }
            if !entitlement.isPro {
                ProFeatureRow(
                    title: "Light plan for this location",
                    detail: "Sun, moon, shadows, weather and best-light suggestions", action: { showPaywall = true })
            } else if let lat = location.latitude, let lon = location.longitude {
                let date = location.plannedShoot ?? Date()
                let sun = Astro.sun(date, latitude: lat, longitude: lon)
                let moon = Lunar.position(date, latitude: lat, longitude: lon)
                Text("Sun azimuth \(Int(sun.azimuth))° · Elevation \(Int(sun.elevation))°").monospacedDigit()
                Text("Moon azimuth \(Int(moon.azimuth))° · Illumination \(Int(Lunar.phase(date).illumination*100))%")
                    .monospacedDigit()
                if let ratio = Astro.shadowRatio(elevation: sun.elevation) {
                    Text("Shadow ratio \(ratio.formatted(.number.precision(.fractionLength(2))))×").monospacedDigit()
                }
                NavigationLink("Full Sun & Moon plan") { SunView(openPro: openPro, saved: location) }
                Slider(
                    value: Binding(get: { location.shootingHeading ?? 0 }, set: { location.shootingHeading = $0 }),
                    in: 0...359, step: 1
                ) { Text("Shooting direction") }
                Text("Shooting direction \(Int(location.shootingHeading ?? 0))°").monospacedDigit()
                Button("Use compass direction") {
                    awaitingHeading = true
                    sensors.start(motion: false)
                    if let heading = sensors.heading {
                        location.shootingHeading = heading
                        awaitingHeading = false
                    }
                }
                if let message = sensors.message { Text(LocalizedStringKey(message)).font(.caption) }
                if awaitingHeading { Text("Reading compass…").font(.caption) }
                if location.shootingHeading != nil {
                    ForEach(
                        DayPlanCache.plan(date: date, latitude: lat, longitude: lon, timeZone: zone).lighting(
                            heading: location.shootingHeading ?? 0), id: \.0
                    ) { name, time in
                        HStack {
                            Text(LocalizedStringKey(name))
                            Spacer()
                            Text(time, style: .time)
                        }
                    }.environment(\.timeZone, zone)
                }
                WeatherCard(
                    latitude: lat, longitude: lon, date: date, imperial: store.profile?.unitsRaw == "imperial",
                    timeZone: zone)
            } else {
                Text("Add coordinates or drop a pin to see this location’s light plan.").font(.caption)
            }
        }.directorRows()
    }
    private func importPhotos() async {
        guard !imports.isEmpty else { return }
        importing = true
        defer {
            importing = false
            imports = []
        }
        for item in imports {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { continue }
                try PhotoImport.save(data, to: location, context: context)
            } catch { self.error = error.localizedDescription }
        }
    }
}

private struct ChecklistRow: View {
    @EnvironmentObject private var store: DirectorStore
    @Bindable var item: ChecklistItem
    @Environment(\.modelContext) private var context
    var body: some View {
        VStack(alignment: .leading) {
            Toggle(
                LocalizedStringKey(ChecklistKind(rawValue: item.kindRaw)?.title ?? item.kindRaw), isOn: $item.isChecked
            ).accessibilityIdentifier("checklist-" + item.kindRaw)
            TextField("Notes", text: $item.notes)
            if let level = item.measuredNoiseDBFS { Text(verbatim: "\(Int(level)) dBFS").monospacedDigit() }
        }
        .onChange(of: item.notes) { _, _ in save() }.onChange(of: item.isChecked) { _, _ in save() }
        .sensoryFeedback(trigger: item.isChecked) { _, checked in checked ? .success : .selection }
    }
    private func save() {
        do { try context.save() } catch { store.saveError = error.localizedDescription }
    }
}

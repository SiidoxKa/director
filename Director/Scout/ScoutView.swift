import MapKit
import SwiftData
import SwiftUI

// Scout home in Steady's Bills grammar: the large title, a one-line summary and
// the main actions as pills, a map of every saved location, then recent
// locations and projects as glass rows with a round badge. When empty, a
// three-step guide. Each section has an uppercase tracked header whose trailing
// control opens the Library or adds a project.
struct ScoutView: View {
    let openPro: () -> Void
    // Set by a director://scout/new link: acts as the hero's New location button.
    var newLocationRequest: UUID? = nil
    @Query(sort: \ScoutProject.createdAt, order: .reverse) private var projects: [ScoutProject]
    @Query(sort: \ScoutLocation.createdAt, order: .reverse) private var locations: [ScoutLocation]
    @Environment(\.directorTheme) private var theme
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var entitlement: EntitlementManager
    @State private var pendingDelete: ScoutProject?
    @State private var error: String?
    @State private var newProject = false
    @State private var newLocation = false
    @State private var chooseScout = false
    @State private var library = false
    @State private var handledNewLocation: UUID?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScoutHero(
                    projectCount: projects.count, locationCount: locations.count,
                    isPro: entitlement.isPro,
                    start: { if entitlement.isPro { chooseScout = true } else { openPro() } },
                    newLocation: addLocation
                ).entrance(0)
                if !pinned.isEmpty {
                    section("Map") {
                        EmptyView()
                    } content: {
                        map
                    }.entrance(1)
                }
                section("Recent locations") {
                    Button("Library") { library = true }.accessibilityIdentifier("open-location-library")
                } content: {
                    if locations.isEmpty { guide } else { recent }
                }.entrance(2)
                section("Projects") {
                    Button {
                        Haptics.tap()
                        addProject()
                    } label: {
                        Label("New project", systemImage: "plus")
                    }.accessibilityIdentifier("new-project")
                } content: {
                    projectRows
                }.entrance(3)
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 24).frame(maxWidth: 960)
            .frame(maxWidth: .infinity)
        }
        .directorScreenBackground(.dim)
        .navigationTitle("Scout")
        .navigationDestination(isPresented: $library) { LocationList(project: nil, openPro: openPro) }
        .confirmationDialog(
            "Delete this project? Locations will stay in the Library.",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Haptics.warning()
                if let project = pendingDelete {
                    let cover = project.coverRelativePath
                    context.delete(project)
                    do {
                        try context.save()
                        if let cover { LocalFiles.remove([cover]) }
                    } catch { self.error = error.localizedDescription }
                }
                pendingDelete = nil
            }
        }
        .alert("Could not save", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
        .onChange(of: newLocationRequest, initial: true) { _, request in
            guard let request, request != handledNewLocation else { return }
            handledNewLocation = request
            library = false
            newProject = false
            chooseScout = false
            Task {
                // Let the tool finish opening (or a closing sheet go) before the sheet appears.
                try? await Task.sleep(for: .milliseconds(600))
                addLocation()
            }
        }
        .sheet(isPresented: $newProject) { ProjectEditor(project: nil).directorAppearance() }
        .sheet(isPresented: $newLocation) { NewLocation(project: nil, openPro: openPro).directorAppearance() }
        .sheet(isPresented: $chooseScout) {
            NavigationStack { ScoutStart(openPro: openPro, done: { chooseScout = false }) }.directorAppearance()
        }
    }

    private var pinned: [ScoutLocation] { locations.filter { $0.latitude != nil && $0.longitude != nil } }

    private func section<Trailing: View, Content: View>(
        _ title: LocalizedStringKey, @ViewBuilder trailing: @escaping () -> Trailing,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            DirectorCardHeader(title: title, trailing: trailing).padding(.horizontal, 4).padding(.top, 8)
            content()
        }
    }

    private func addProject() {
        if FeatureAccess.canAddProject(count: projects.count, isPro: entitlement.isPro) {
            newProject = true
        } else {
            openPro()
        }
    }

    private func addLocation() {
        if FeatureAccess.canAddLocation(totalCount: locations.count, isPro: entitlement.isPro) {
            newLocation = true
        } else {
            openPro()
        }
    }

    // A glass row with a round badge, as on Steady's Bills screen.
    private func glassRow<Badge: View, Detail: View>(
        @ViewBuilder badge: () -> Badge, @ViewBuilder detail: () -> Detail
    ) -> some View {
        HStack(spacing: 13) {
            badge()
            VStack(alignment: .leading, spacing: 2) { detail() }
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

    // MARK: Map

    private var map: some View {
        Map {
            ForEach(pinned) { l in
                Annotation(l.name, coordinate: CLLocationCoordinate2D(latitude: l.latitude!, longitude: l.longitude!)) {
                    NavigationLink {
                        LocationDetail(location: l, openPro: openPro)
                    } label: {
                        Image(systemName: "mappin.circle.fill").font(.title).symbolRenderingMode(.palette)
                            .foregroundStyle(.white, l.pinColor).shadow(radius: 2)
                    }
                }
            }
        }
        .frame(height: 220).clipShape(RoundedRectangle(cornerRadius: DirectorGlass.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DirectorGlass.cardRadius, style: .continuous)
                .strokeBorder(theme.glassBorder, lineWidth: 1).allowsHitTesting(false)
        )
        .overlay(alignment: .bottomTrailing) {
            Button {
                library = true
            } label: {
                Label("All locations", systemImage: "list.bullet").font(.caption.weight(.semibold))
                    .padding(.horizontal, 12).frame(minHeight: 32).directorGlass(cornerRadius: DirectorGlass.pill)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.horizontal, 10).padding(.vertical, 4)
        }
    }

    // MARK: Recent

    private var recent: some View {
        VStack(spacing: 10) {
            ForEach(locations.prefix(5)) { l in
                NavigationLink {
                    LocationDetail(location: l, openPro: openPro)
                } label: {
                    glassRow {
                        LocationBadge(location: l)
                    } detail: {
                        Text(l.name).font(.callout.weight(.semibold)).lineLimit(1)
                        Text(verbatim: l.project?.title ?? String(localized: "Library")).font(.footnote)
                            .foregroundStyle(theme.secondary).lineLimit(1)
                    }
                }.buttonStyle(.plain)
            }
        }
    }

    // MARK: Projects

    @ViewBuilder private var projectRows: some View {
        VStack(spacing: 10) {
            ForEach(projects) { project in
                NavigationLink {
                    ProjectView(project: project, openPro: openPro)
                } label: {
                    glassRow {
                        if let image = LocalFiles.thumbnail(project.coverRelativePath) {
                            Image(uiImage: image).resizable().scaledToFill().frame(width: 40, height: 40)
                                .clipShape(Circle()).overlay(Circle().strokeBorder(theme.glassBorder, lineWidth: 1))
                                .accessibilityHidden(true)
                        } else {
                            DirectorInitialBadge(name: project.title)
                        }
                    } detail: {
                        Text(project.title).font(.callout.weight(.semibold)).lineLimit(1)
                        (project.client.isEmpty
                            ? Text("\(project.locations.count) locations")
                            : Text(verbatim: project.client + " · ") + Text("\(project.locations.count) locations"))
                            .font(.footnote).monospacedDigit().foregroundStyle(theme.secondary).lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = project }
                }
            }
            if projects.isEmpty {
                Text("Group locations by production. Each project gets its own map, shot lists and PDF report.")
                    .font(.footnote).foregroundStyle(theme.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
        }
    }

    // MARK: Guide

    private var guide: some View {
        VStack(alignment: .leading, spacing: 8) {
            DirectorCardHeader(title: "How scouting works")
            step(1, "Start scouting", "Photos and frames are pinned with GPS, direction and time.", symbol: "camera")
            step(2, "Plan each location", "Shot list, light plan, contacts and a tech checklist.", symbol: "checklist")
            step(3, "Share the report", "A branded PDF or photo ZIP for your crew.", symbol: "square.and.arrow.up")
        }
        .directorCard()
    }

    private func step(_ number: Int, _ title: LocalizedStringKey, _ detail: LocalizedStringKey, symbol: String)
        -> some View
    {
        HStack(alignment: .center, spacing: 13) {
            DirectorBadge(symbol: symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold)).foregroundStyle(theme.text)
                Text(detail).font(.footnote).foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.padding(.vertical, 6).accessibilityElement(children: .combine)
    }
}

struct ProjectView: View {
    @Bindable var project: ScoutProject
    let openPro: () -> Void
    @State private var edit = false
    @State private var export = false
    var body: some View {
        LocationList(project: project, openPro: openPro)
            .navigationTitle(project.title)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        edit = true
                    } label: {
                        Image(systemName: "pencil")
                    }.accessibilityLabel("Edit project")
                    Button {
                        export = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }.accessibilityLabel("Export project report")
                }
            }
            .sheet(isPresented: $edit) { ProjectEditor(project: project).directorAppearance() }
            .sheet(isPresented: $export) {
                ExportView(locations: project.locations, project: project).directorAppearance()
            }
    }
}

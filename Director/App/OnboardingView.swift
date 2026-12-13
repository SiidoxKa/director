import SwiftUI

// Three screens, per the requirements: pick the camera you shoot on (it becomes
// the default, so the first viewfinder is already framed for it), what the light
// and scout tools do, then the Pro offer with a visible free option. Finishing
// opens the viewfinder straight away — the moment the app proves itself.
// Each page opens on a centred hero, as on Home, over the full glow; the offer
// page reuses the paywall without its own backdrop.
struct OnboardingView: View {
    let finish: () -> Void
    @State private var page = 0
    @State private var cameraID = "sony-fx3"
    @EnvironmentObject private var store: DirectorStore
    @Environment(\.directorTheme) private var theme
    @AppStorage("director.openViewfinderAfterOnboarding") private var openViewfinder = false
    private var catalog: CameraCatalog? { try? CameraCatalog.result.get() }

    var body: some View {
        VStack(spacing: 18) {
            TabView(selection: $page) {
                cameraPage.tag(0)
                slide(
                    "Plan the light and the scout",
                    "Golden hour, sun paths in AR and weather for any place and day. Save every location with photos, shot lists, contacts and checklists, even offline.",
                    symbol: "sun.horizon"
                ).tag(1)
                PaywallView(embedded: true, continueFree: complete).tag(2)
            }.tabViewStyle(.page(indexDisplayMode: .never))
            if page < 2 {
                HStack(spacing: 8) {
                    ForEach(0..<3) { index in
                        Capsule().fill(index == page ? theme.text : theme.secondary.opacity(0.5))
                            .frame(width: index == page ? 24 : 6, height: 6).accessibilityHidden(true)
                    }
                }
                Button {
                    Haptics.selection()
                    if page == 0 { store.update { $0.defaultCameraID = cameraID } }
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { page += 1 }
                } label: {
                    Text("Next")
                }.primaryAction().padding(.horizontal, 24).accessibilityIdentifier("onboarding-next")
                Button("Skip introduction", action: complete).frame(minHeight: 44).foregroundStyle(theme.secondary)
            }
        }
        .padding(.vertical, 20).foregroundStyle(theme.text)
        .directorScreenBackground(.full)
        .animation(.smooth, value: page)
        .interactiveDismissDisabled()
        .onChange(of: page) { _, value in
            if value == 2 { store.update { $0.defaultCameraID = cameraID } }
        }
    }

    private func complete() {
        Haptics.success()
        store.update { $0.defaultCameraID = cameraID }
        openViewfinder = true
        finish()
    }

    private var cameraPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // The hero: the question large, the chosen camera in the status pill.
                VStack(spacing: 12) {
                    Text(verbatim: "Director").font(.subheadline.weight(.medium)).foregroundStyle(theme.secondary)
                        .accessibilityHidden(true)
                    Text("What do you shoot on?").font(.largeTitle.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    if let name = catalog?.cameras.first(where: { $0.id == cameraID })?.name {
                        DirectorStatusPill(text: name, dot: theme.accent)
                    }
                    Text("Director frames with the real focal lengths of your camera. You can change it any time.")
                        .font(.footnote).foregroundStyle(theme.secondary)
                    Text("Sony FX3 and ARRI ALEXA 35 are free. Other cameras come with Pro and its free trial.")
                        .font(.footnote).foregroundStyle(theme.secondary)
                }
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 12).padding(.bottom, 6)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(catalog?.cameras ?? []) { camera in
                        let selected = camera.id == cameraID
                        Button {
                            Haptics.selection()
                            withAnimation(.snappy) { cameraID = camera.id }
                        } label: {
                            HStack {
                                Text(verbatim: camera.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 4)
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                } else if !FeatureAccess.allowsCamera(camera.id, isPro: false) {
                                    // Sets expectations: other bodies come with Pro or its free trial.
                                    Text("Pro").font(.caption2.weight(.bold)).padding(.horizontal, 6).padding(
                                        .vertical, 2
                                    )
                                    .background(theme.wash, in: Capsule())
                                }
                            }
                            .padding(12).frame(
                                maxWidth: .infinity, minHeight: 56, maxHeight: .infinity, alignment: .leading
                            )
                            .foregroundStyle(selected ? theme.accent : theme.text)
                            .directorGlass(cornerRadius: 20, tint: selected ? .accent : .none)
                        }.pressable(0.97).accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }.frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity).padding(24)
        }
    }

    private func slide(_ title: LocalizedStringKey, _ text: LocalizedStringKey, symbol: String) -> some View {
        ScrollView {
            // A centred hero: the tool's thin glyph in a round glass badge, then the words.
            VStack(spacing: 18) {
                DirectorBadge(symbol: symbol, size: 88)
                Text(title).font(.largeTitle.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text(text).font(.body).foregroundStyle(theme.secondary)
            }
            .multilineTextAlignment(.center).frame(maxWidth: 560).frame(maxWidth: .infinity).padding(28)
            .padding(.top, 40)
        }
    }
}

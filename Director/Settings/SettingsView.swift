import PhotosUI
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: DirectorStore
    @EnvironmentObject private var entitlement: EntitlementManager
    @EnvironmentObject private var lock: AppLock
    @Environment(\.directorTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @AppStorage(DirectorAppearance.key) private var appearance = "system"
    // One Dark mode switch. People who never used it (stored "system") get Dark, as in
    // Steady, so it shows on for them; turning it off stores "light". The legacy stored
    // nightMode flag mirrors the switch.
    private var darkModeBinding: Binding<Bool> {
        Binding(
            get: { DirectorAppearance.colorScheme(for: appearance) == .dark },
            set: { on in
                appearance = on ? "dark" : "light"
                store.update { $0.nightMode = on }
            })
    }
    @State private var logo: PhotosPickerItem?
    @State private var logoError = false
    @State private var paywall = false
    @State private var privacy = false
    @State private var defaultsSetup = CameraSetup()
    @State private var cameraDefaults = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Report identity") {
                    TextField("Your name", text: store.binding(\.personName, fallback: ""))
                        .textContentType(.name).accessibilityIdentifier("profile-name")
                    TextField("Company name", text: store.binding(\.companyName, fallback: ""))
                        .accessibilityIdentifier("company-name")
                    if let data = store.profile?.logoData, let image = UIImage(data: data) {
                        HStack {
                            Image(uiImage: image).resizable().scaledToFit().frame(width: 72, height: 72)
                                .accessibilityLabel("Report logo")
                            Button("Remove logo", role: .destructive) {
                                store.update { $0.logoData = nil }
                                logo = nil
                            }
                        }
                    }
                    PhotosPicker(selection: $logo, matching: .images) {
                        Label("Choose report logo", systemImage: "photo")
                    }.frame(minHeight: 44)
                }.directorRows()
                Section("On set") {
                    Toggle("Dark mode", isOn: darkModeBinding).accessibilityIdentifier("dark-mode")
                    Picker("Units", selection: store.binding(\.unitsRaw, fallback: "metric")) {
                        Text("Metric").tag("metric")
                        Text("Imperial").tag("imperial")
                    }
                    Button("Default camera and frame lines") {
                        defaultsSetup = CameraSetup()
                        if let id = store.profile?.defaultCameraID {
                            if id.hasPrefix("custom:") {
                                let parts = id.split(separator: ":")
                                if parts.count == 3 {
                                    defaultsSetup.cameraID = "custom"
                                    defaultsSetup.customWidth = Double(parts[1]) ?? 36
                                    defaultsSetup.customHeight = Double(parts[2]) ?? 24
                                }
                            } else {
                                defaultsSetup.cameraID = id
                            }
                        }
                        if let id = store.profile?.defaultAspectID {
                            defaultsSetup.aspectID =
                                Double(id) != nil && !["1.33", "1.66", "1.85", "2.0", "2.39"].contains(id)
                                ? "custom" : id
                            defaultsSetup.customAspect = Double(id) ?? 2
                        }
                        cameraDefaults = true
                    }
                    Button("Cancel all golden hour reminders") { GoldenReminder.cancelAll() }
                    Picker("Language", selection: store.binding(\.languageRaw, fallback: "system")) {
                        Text("System").tag("system")
                        Text(verbatim: "English").tag("en")
                        Text(verbatim: "Français").tag("fr")
                    }.accessibilityIdentifier("language")
                }.directorRows()
                Section {
                    Toggle(
                        (lock.method ?? .passcode).toggleTitle,
                        isOn: Binding(
                            get: { lock.isEnabled },
                            set: { on in
                                // Turning it on needs Face ID or the passcode first; a failed or
                                // cancelled check leaves it off.
                                if on {
                                    Task { if await lock.enable() { Haptics.success() } }
                                } else {
                                    lock.disable()
                                }
                            })
                    )
                    .disabled(lock.isAuthenticating || (lock.method == nil && !lock.isEnabled))
                    .accessibilityIdentifier("settings.appLock")
                } header: {
                    Text("Privacy & lock")
                } footer: {
                    Text(verbatim: lockFooter)
                }.directorRows()
                Section("Pro") {
                    LabeledContent("Access") { if entitlement.isPro { Text("Pro") } else { Text("Free") } }
                    Button("Explore Pro") { paywall = true }.accessibilityIdentifier("explore-pro")
                    Link(
                        "Manage subscription", destination: URL(string: "https://apps.apple.com/account/subscriptions")!
                    )
                    Button("Restore purchases") { Task { await entitlement.restore() } }
                        .disabled(entitlement.isPurchasing).accessibilityIdentifier("settings-restore")
                    if let message = entitlement.message {
                        Text(message.text).font(.footnote).foregroundStyle(theme.accent)
                    }
                }.directorRows()
                Section("About") {
                    if let url = AppConfiguration.privacyURL {
                        Link("Privacy Policy", destination: url)
                    } else {
                        Button("Privacy Policy") { privacy = true }
                    }
                    Link("Terms of Use", destination: AppConfiguration.termsURL)
                    if let url = AppConfiguration.supportURL {
                        Link("Contact support", destination: url)
                    } else {
                        LabeledContent("Contact support") { Text("Not configured") }
                    }
                    LabeledContent(
                        "Version",
                        value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
                    )
                    .monospacedDigit()
                }.directorRows()
            }.directorList()
                .sensoryFeedback(.selection, trigger: appearance)
                .sensoryFeedback(.selection, trigger: store.profile?.unitsRaw)
                .sensoryFeedback(.selection, trigger: store.profile?.languageRaw)
                .foregroundStyle(theme.text)
                .listRowSeparatorTint(theme.line)
                .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
                .sheet(isPresented: $paywall) { PaywallView().directorAppearance() }
                .sheet(
                    isPresented: $cameraDefaults,
                    onDismiss: {
                        let camera =
                            defaultsSetup.cameraID == "custom"
                            ? "custom:\(defaultsSetup.customWidth):\(defaultsSetup.customHeight)"
                            : defaultsSetup.cameraID
                        let aspect =
                            defaultsSetup.aspectID == "custom"
                            ? String(defaultsSetup.customAspect) : defaultsSetup.aspectID
                        store.update {
                            $0.defaultCameraID = camera
                            $0.defaultAspectID = aspect
                        }
                    }
                ) {
                    if case .success(let catalog) = CameraCatalog.result {
                        CameraOptions(
                            setup: $defaultsSetup, defaultsOnly: true, catalog: catalog, openPro: { paywall = true }
                        ).directorAppearance()
                    }
                }
                .sheet(isPresented: $privacy) { PrivacyView().directorAppearance() }
                .alert("Logo could not be loaded", isPresented: $logoError) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Choose another image and try again.")
                }
                .task(id: logo) { await loadLogo() }
        }
    }

    private var lockFooter: String {
        guard let method = lock.method else {
            return lock.isEnabled
                ? String(
                    localized: "Set a passcode on your iPhone to use this. Until then, Director opens without asking.")
                : String(localized: "Set a passcode on your iPhone to use this.")
        }
        switch method {
        case .passcode: return String(localized: "Director asks for your passcode before showing anything.")
        case .faceID: return String(localized: "Director asks for Face ID or your passcode before showing anything.")
        case .touchID: return String(localized: "Director asks for Touch ID or your passcode before showing anything.")
        }
    }

    @MainActor private func loadLogo() async {
        guard let item = logo else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                !Task.isCancelled,
                let image = UIImage(data: data), image.size.width > 0, image.size.height > 0
            else {
                if !Task.isCancelled { logoError = true }
                return
            }
            let scale = min(1, 1024 / max(image.size.width, image.size.height))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let normalized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            store.update { $0.logoData = normalized.pngData() }
        } catch { if !Task.isCancelled { logoError = true } }
    }
}

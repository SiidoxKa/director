import SwiftUI

struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.directorTheme) private var theme
    var body: some View {
        NavigationStack {
            PhasePage {
                Text("Your scout stays yours").font(.title.bold())
                FieldCard {
                    Text(
                        "Your profile, preferences and report logo stay on this device in local storage. There are no accounts, ads, analytics or tracking SDKs."
                    )
                    Text(
                        "Camera frames, location coordinates, compass direction, motion data and optional voice notes are stored locally when you use those tools. Permissions are requested at the relevant action. Photos you import keep available original capture tags."
                    )
                    Text(
                        "Apple processes purchases through StoreKit. Maps, address lookup and weather contact Apple services. Sharing sends only the report or files you choose through the system share sheet. Device backups may include your local app data."
                    )
                    Text(
                        "If you turn on Lock with Face ID, iOS checks your face, fingerprint or passcode; Director only learns whether the check passed and never receives biometric data."
                    )
                    Text("A published privacy policy and support contact must be configured before App Store release.")
                        .foregroundStyle(theme.accent)
                }
            }.foregroundStyle(theme.text)
                .navigationTitle("Privacy Policy").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}

import SwiftUI

// A padded glass card over the backdrop; `.accent` tints it with the icon blue.
struct FieldCard<Content: View>: View {
    var tint: DirectorGlassTint = .none
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }.directorCard(tint: tint)
    }
}

struct PhaseNotice: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let symbol: String
    @Environment(\.directorTheme) private var theme
    var body: some View {
        FieldCard {
            DirectorBadge(symbol: symbol, size: 48)
            Text(title).font(.title2.bold())
            Text(detail).foregroundStyle(theme.secondary)
        }
    }
}

struct ProFeatureRow: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let action: () -> Void
    @EnvironmentObject private var entitlement: EntitlementManager
    @Environment(\.directorTheme) private var theme
    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                DirectorBadge(symbol: entitlement.isPro ? "checkmark.seal" : "lock")
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.callout.weight(.semibold))
                    Text(detail).font(.footnote).foregroundStyle(theme.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.secondary).accessibilityHidden(true)
            }.foregroundStyle(theme.text).frame(minHeight: 52).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

// A scrolling page of cards over the glow. `backdrop` nil leaves the page clear
// for a host that already draws one (the paywall inside onboarding).
struct PhasePage<Content: View>: View {
    var backdrop: DirectorBackdrop.Intensity? = .dim
    @ViewBuilder var content: Content
    var body: some View {
        let page = ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .padding(.horizontal, 20).padding(.vertical, 16).frame(maxWidth: 960).frame(maxWidth: .infinity)
        }
        if let backdrop { page.directorScreenBackground(backdrop) } else { page }
    }
}

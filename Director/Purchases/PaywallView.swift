import StoreKit
import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var entitlement: EntitlementManager
    @Environment(\.directorTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID = "pro.yearly"
    @State private var privacy = false
    // Embedded as the last onboarding screen: no navigation bar, plus a clear free option.
    var embedded = false
    var continueFree: (() -> Void)? = nil
    private var selected: Product? { entitlement.products.first { $0.id == selectedID } }

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack {
                content
                    .navigationTitle("Director Pro").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.frame(minHeight: 44) }
                    }
            }
        }
    }

    private var content: some View {
        // Inside onboarding the host already draws the glow.
        PhasePage(backdrop: embedded ? nil : .full) {
            // A centred hero, as on Home: the promise large with its second half faded.
            DirectorHero(label: String(localized: "Director Pro")) {
                (Text("Plan the light.") + Text(verbatim: " ")
                    + Text("Keep the whole scout.").foregroundStyle(.primary.opacity(0.42)))
                    .font(.largeTitle.weight(.semibold)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } pill: {
                DirectorStatusPill(
                    text: String(localized: entitlement.isPro ? "Pro is active" : "One upgrade for all three tools."),
                    dot: theme.accent)
            }
            .padding(.top, embedded ? 8 : 4)
            FieldCard {
                VStack(alignment: .leading, spacing: 6) {
                    DirectorCardHeader(title: "Included")
                    feature("Every camera, lens and frame line", symbol: "viewfinder")
                    DirectorHairline()
                    feature("Sun and moon planning, AR and weather", symbol: "sun.horizon")
                    DirectorHairline()
                    feature("Unlimited scouting and branded PDF reports", symbol: "map")
                }
                Text("Work offline with local scouting records and on-device light calculations.")
                    .font(.footnote).foregroundStyle(theme.secondary)
            }
            ForEach(EntitlementManager.productIDs, id: \.self) { id in
                productRow(id)
            }
            if let message = entitlement.message {
                Text(message.text).font(.callout).foregroundStyle(theme.accent)
                    .accessibilityIdentifier("purchase-message")
            }
            if !entitlement.isPro {
                Button {
                    if let selected { Task { await entitlement.purchase(selected) } }
                } label: {
                    if entitlement.isPurchasing { ProgressView().tint(theme.background) } else { Text(purchaseTitle) }
                }
                .primaryAction()
                .disabled(selected == nil || entitlement.isPurchasing || !AppConfiguration.canPurchase)
                .accessibilityIdentifier("purchase")
                if let continueFree {
                    Button("Continue with free", action: continueFree).buttonStyle(DirectorGlassPillStyle())
                        .accessibilityIdentifier("continue-free")
                }
            }
            if !AppConfiguration.canPurchase {
                Text("Purchases are disabled until a published privacy-policy URL is configured.")
                    .font(.footnote).foregroundStyle(theme.secondary)
            }
            #if DEBUG
                // Kept out of UI-test runs, whose captures double as store and review screenshots.
                if !ProcessInfo.processInfo.arguments.contains("-director-ui-testing") {
                    Text("Development build: use the Local Purchases scheme for simulated transactions.")
                        .font(.footnote).foregroundStyle(theme.secondary)
                }
            #endif
            Text(
                "Subscriptions renew automatically unless cancelled at least 24 hours before renewal. Manage or cancel in Apple subscription settings. Lifetime is a one-time purchase."
            )
            .font(.footnote).foregroundStyle(theme.secondary)
            Button("Restore purchases") { Task { await entitlement.restore() } }
                .frame(minHeight: 44).disabled(entitlement.isPurchasing)
                .accessibilityIdentifier("restore-purchases")
            if entitlement.products.count < EntitlementManager.productIDs.count {
                Button("Retry loading options") { Task { await entitlement.loadProducts() } }
                    .frame(minHeight: 44).disabled(entitlement.isLoading || entitlement.isPurchasing)
            }
            HStack {
                Link("Terms of Use", destination: AppConfiguration.termsURL).frame(minHeight: 44)
                Spacer()
                if let url = AppConfiguration.privacyURL {
                    Link("Privacy Policy", destination: url).frame(minHeight: 44)
                } else {
                    Button("Privacy Policy") { privacy = true }.frame(minHeight: 44)
                }
            }.font(.footnote)
        }
        .foregroundStyle(theme.text)
        .sensoryFeedback(.selection, trigger: selectedID)
        .sensoryFeedback(trigger: entitlement.isPro) { _, pro in pro ? .success : nil }
        .sheet(isPresented: $privacy) { PrivacyView().directorAppearance() }
        .task { await entitlement.loadProducts() }
    }

    private func feature(_ title: LocalizedStringKey, symbol: String) -> some View {
        HStack(spacing: 13) {
            DirectorBadge(symbol: symbol)
            Text(title).font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }.padding(.vertical, 8).accessibilityElement(children: .combine)
    }

    // Trial-first wording only when StoreKit says this account is eligible.
    private var purchaseTitle: LocalizedStringKey {
        if selectedID == "pro.yearly", entitlement.trialEligible,
            selected?.subscription?.introductoryOffer?.paymentMode == .freeTrial
        {
            return "Start 7-day free trial"
        }
        return "Continue"
    }

    // "Best value": the yearly price per month and the saving against twelve
    // monthly payments, both from StoreKit's live, localized prices.
    private var yearlyValue: (perMonth: String, saving: Int)? {
        guard let yearly = entitlement.products.first(where: { $0.id == "pro.yearly" }),
            let monthly = entitlement.products.first(where: { $0.id == "pro.monthly" }), monthly.price > 0
        else { return nil }
        let perMonth = yearly.price / 12
        let saving = (1 - NSDecimalNumber(decimal: yearly.price / (monthly.price * 12)).doubleValue) * 100
        return (perMonth.formatted(yearly.priceFormatStyle), Int(saving.rounded(.down)))
    }

    private func productRow(_ id: String) -> some View {
        let product = entitlement.products.first { $0.id == id }
        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selectedID = id }
        } label: {
            FieldCard(tint: selectedID == id ? .accent : .none) {
                HStack {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(title(id)).font(.headline)
                            if id == "pro.yearly", let value = yearlyValue, value.saving > 0 {
                                Text("Best value · save \(value.saving)%").font(.caption2.weight(.bold))
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .foregroundStyle(theme.accentInk).background(theme.accent, in: Capsule())
                            }
                        }
                        if id == "pro.yearly", let value = yearlyValue {
                            Text("\(value.perMonth) per month, billed yearly").font(.caption)
                                .foregroundStyle(theme.secondary).monospacedDigit()
                        }
                        if id == "pro.yearly", entitlement.trialEligible,
                            let offer = product?.subscription?.introductoryOffer
                        {
                            Text(trialTitle(offer))
                                .font(.subheadline).foregroundStyle(theme.accent)
                        }
                        if let product {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text(product.displayPrice).monospacedDigit()
                                Text(period(id))
                            }.foregroundStyle(theme.secondary)
                        } else {
                            Text("Unavailable").foregroundStyle(theme.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: selectedID == id ? "checkmark.circle.fill" : "circle")
                        .font(.title2).foregroundStyle(selectedID == id ? theme.accent : theme.secondary)
                        .accessibilityHidden(true)
                }
            }.overlay(
                RoundedRectangle(cornerRadius: DirectorGlass.cardRadius, style: .continuous)
                    .strokeBorder(selectedID == id ? theme.accent : .clear, lineWidth: 2))
        }.pressable(0.98).foregroundStyle(theme.text)
            .disabled(product == nil || entitlement.isPurchasing)
            .accessibilityAddTraits(selectedID == id ? .isSelected : [])
            .accessibilityIdentifier(id)
    }

    private func title(_ id: String) -> LocalizedStringKey {
        switch id {
        case "pro.monthly": "Monthly"
        case "pro.yearly": "Yearly"
        default: "Lifetime"
        }
    }
    private func period(_ id: String) -> LocalizedStringKey {
        switch id {
        case "pro.monthly": "per month"
        case "pro.yearly": "per year after any trial"
        default: "one-time"
        }
    }
    private func trialTitle(_ offer: Product.SubscriptionOffer) -> LocalizedStringKey {
        let days = offer.period.unit == .week ? offer.period.value * 7 : offer.period.value
        return (offer.period.unit == .day || offer.period.unit == .week) && days * offer.periodCount == 7
            ? "7-day free trial" : "Introductory free trial"
    }
}

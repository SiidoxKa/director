import SwiftUI

// Scout's header under the large title, as on Steady's Bills screen: a one-line
// summary of what is on file, then the main way in (start a scout) as the solid
// pill and a new location as the glass pill.
struct ScoutHero: View {
    let projectCount: Int
    let locationCount: Int
    let isPro: Bool
    let start: () -> Void
    let newLocation: () -> Void
    @Environment(\.directorTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            (Text("\(locationCount) locations") + Text(verbatim: " · ") + Text("\(projectCount) projects"))
                .font(.subheadline).monospacedDigit().foregroundStyle(theme.secondary)
                .padding(.horizontal, 4)
            let layout =
                dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                Button {
                    Haptics.tap()
                    start()
                } label: {
                    Label("Start scouting", systemImage: isPro ? "camera" : "lock").lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .buttonStyle(DirectorSolidPillStyle()).accessibilityIdentifier("start-scouting")
                Button {
                    Haptics.tap()
                    newLocation()
                } label: {
                    Label("New location", systemImage: "plus").lineLimit(1).minimumScaleFactor(0.7)
                }
                .buttonStyle(DirectorGlassPillStyle()).accessibilityIdentifier("scout-new-location")
            }
        }
    }
}

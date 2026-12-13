import ActivityKit
import SwiftUI
import WidgetKit

// Lock Screen and Dynamic Island countdown: to sunset, then through blue hour.
// Nothing here reads the clock: a Live Activity is only redrawn when its content
// changes or its stale date passes, so every countdown is a system timer between the
// state's own dates (stopping at zero), and the switch to blue hour comes from the
// stale date, which the app sets at sunset. The content state is unchanged since
// build 16, so an activity started by build 16 keeps working.
// Drawn on the widgets' glass: the dark glow (amber until sunset), a tracked caption,
// the timer as the hero and the two times in glass droplets.
struct GoldenHourLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GoldenHourAttributes.self) { context in
            LiveLockScreenView(
                place: context.attributes.place, state: context.state,
                phase: LivePhase(context.state, afterSunset: context.isStale)
            )
            .activityBackgroundTint(Color(hex: 0x05070B))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let phase = LivePhase(context.state, afterSunset: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text(verbatim: context.attributes.place)
                    } icon: {
                        Image(systemName: phase.symbol).fontWeight(.light).foregroundStyle(WidgetStyle.amber)
                    }
                    .font(.caption).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    phase.timer
                        .font(.system(size: 22, weight: .semibold)).monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text("Golden hour") + Text(verbatim: " ") + Text(context.state.goldenStart, style: .time)
                        Spacer()
                        Text("Sunset") + Text(verbatim: " ") + Text(context.state.sunset, style: .time)
                    }
                    .font(.caption).foregroundStyle(WidgetStyle.secondaryWhite).monospacedDigit()
                }
            } compactLeading: {
                Image(systemName: phase.symbol).fontWeight(.light).foregroundStyle(WidgetStyle.amber)
            } compactTrailing: {
                phase.timer.monospacedDigit().multilineTextAlignment(.trailing).frame(maxWidth: 52)
            } minimal: {
                Image(systemName: phase.symbol).fontWeight(.light).foregroundStyle(WidgetStyle.amber)
            }
        }
    }
}

// What the activity shows, from its state alone: a countdown to sunset, or after sunset
// (the stale date) a countdown to the end of blue hour.
struct LivePhase {
    let title: LocalizedStringKey
    let target: Date
    let symbol: String
    let golden: Bool

    init(_ state: GoldenHourAttributes.ContentState, afterSunset: Bool) {
        if afterSunset {
            title = "Blue hour ends in"
            target = state.blueEnd ?? state.sunset
            symbol = "moon.stars"
            golden = false
        } else {
            title = "Sunset in"
            target = state.sunset
            symbol = "sun.horizon"
            golden = true
        }
    }

    // A system countdown that stops at zero at its moment, with no redraw needed.
    var timer: Text { Text(timerInterval: Date.distantPast...target, countsDown: true) }
}

struct LiveLockScreenView: View {
    let place: String
    let state: GoldenHourAttributes.ContentState
    let phase: LivePhase
    private let palette = GlassPalette(.fullColor)

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: place)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(2)
                    .textCase(.uppercase)
                    .foregroundStyle(palette.secondary)
                    .lineLimit(1)
                GlassTitle(
                    title: Text(phase.title), dot: phase.golden ? WidgetStyle.amber : WidgetStyle.daylight,
                    palette: palette)
                phase.timer
                    .font(.system(size: 34, weight: .semibold))
                    .tracking(-1)
                    .monospacedDigit()
                    .foregroundStyle(palette.primary)
            }
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                chip("Golden hour", "sun.horizon", state.goldenStart)
                chip("Sunset", "sunset", state.sunset)
            }
            .frame(width: 104)
        }
        .padding(16)
        .background { WidgetStyle.background(golden: phase.golden) }
    }

    private func chip(_ title: LocalizedStringKey, _ symbol: String, _ date: Date) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 12, weight: .light)).foregroundStyle(palette.secondary)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text(date, style: .time).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                .foregroundStyle(palette.primary)
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .glassDroplet(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(title) + Text(verbatim: " ") + Text(date, style: .time))
    }
}

import SwiftUI
import WidgetKit

// Four glass buttons that open Director straight into a tool. Each is a Link to
// one of the app's own director:// addresses; the app keeps its plan limits.
struct QuickToolsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuickTools", provider: QuickToolsProvider()) { entry in
            QuickToolsView()
        }
        .configurationDisplayName("Quick tools")
        .description("Open the viewfinder, sun and moon, scouting or a new location in one tap.")
        .supportedFamilies([.systemSmall])
    }
}

struct QuickToolsEntry: TimelineEntry {
    let date: Date
}

struct QuickToolsProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuickToolsEntry { QuickToolsEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (QuickToolsEntry) -> Void) {
        completion(QuickToolsEntry(date: Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickToolsEntry>) -> Void) {
        completion(Timeline(entries: [QuickToolsEntry(date: Date())], policy: .never))
    }
}

struct QuickToolsView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var palette: GlassPalette { GlassPalette(renderingMode) }

    private struct Tool: Identifiable {
        let link: DirectorDeepLink
        let title: LocalizedStringKey
        let symbol: String
        var id: String { link.rawValue }
    }

    private let tools = [
        Tool(link: .viewfinder, title: "Viewfinder", symbol: "camera.viewfinder"),
        Tool(link: .sun, title: "Sun & Moon", symbol: "sun.horizon"),
        Tool(link: .scout, title: "Scout", symbol: "map"),
        Tool(link: .newLocation, title: "New location", symbol: "plus"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: "DIRECTOR")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(2)
                .foregroundStyle(palette.secondary)
                .accessibilityHidden(true)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(tools) { button($0) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { WidgetStyle.background(golden: false) }
    }

    // The last button (New location) is the filled one, like Steady's Quick spend.
    private func button(_ tool: Tool) -> some View {
        let filled = tool.link == .newLocation && palette.fullColor
        return Link(destination: tool.link.url) {
            VStack(spacing: 4) {
                Image(systemName: tool.symbol)
                    .font(.system(size: 17, weight: .light))
                    .widgetAccentable()
                Text(tool.title)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(filled ? WidgetStyle.ink : palette.primary)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                if filled {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white)
                }
            }
            .glassDroplet(RoundedRectangle(cornerRadius: 16, style: .continuous), fillOpacity: filled ? 0 : 0.12)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .accessibilityLabel(Text(tool.title))
    }
}

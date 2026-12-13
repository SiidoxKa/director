import SwiftUI
import WidgetKit

// Every widget and the Live Activity Director ships. Kept alone in this file so the
// render tests can compile the widget views without a second entry point.
@main
struct DirectorWidgets: WidgetBundle {
    var body: some Widget {
        GoldenHourWidget()
        LightDialWidget()
        LightTodayWidget()
        MoonWidget()
        QuickToolsWidget()
        GoldenHourLiveActivity()
    }
}

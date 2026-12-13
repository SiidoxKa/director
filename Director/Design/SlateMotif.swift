import SwiftUI

// A shape taken from the app icon: the half sun resting on a horizon line,
// used by the viewfinder.

// The half sun on its horizon bar. `elevation` (degrees) lifts or sinks the
// sun so the mark shows the real light: above the bar by day, below at night.
struct SunHorizon: View, @preconcurrency Animatable {
    var elevation: Double = 0
    var color: Color = .white
    // Animating elevation lets the sun rise smoothly into place.
    var animatableData: Double {
        get { elevation }
        set { elevation = newValue }
    }
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let r = w * 0.32
            let barY = g.size.height * 0.72
            // ±30° maps to the full lift so mornings and evenings visibly move.
            // Upward travel stops once the disc is whole, so it is never cut flat at the top.
            let lift = min(max(-1, min(1, elevation / 30)) * r * 0.9, barY - r - 1)
            ZStack {
                Circle().fill(color).frame(width: r * 2, height: r * 2)
                    .position(x: w / 2, y: barY - lift)
                    .mask(Rectangle().frame(width: w, height: barY).position(x: w / 2, y: barY / 2))
                Capsule().fill(color).frame(width: w * 0.86, height: max(3, w * 0.055))
                    .position(x: w / 2, y: barY + max(3, w * 0.055) * 1.4)
            }
        }.aspectRatio(1.6, contentMode: .fit).accessibilityHidden(true)
    }
}

import SwiftUI

struct FrameOverlay: View {
    @Environment(\.directorTheme) private var theme
    let thirds: Bool
    let cross: Bool
    let safe: Bool
    let roll: Double?
    var golden = false
    var grid = false
    var titleSafe = false
    var body: some View {
        GeometryReader { g in
            Path { path in
                if thirds {
                    for fraction in [1.0 / 3, 2.0 / 3] {
                        let x = g.size.width * fraction
                        let y = g.size.height * fraction
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: g.size.height))
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: g.size.width, y: y))
                    }
                }
                // Golden section lines sit at 0.382 and 0.618 of each side.
                if golden {
                    for fraction in [0.381966, 0.618034] {
                        path.move(to: CGPoint(x: g.size.width * fraction, y: 0))
                        path.addLine(to: CGPoint(x: g.size.width * fraction, y: g.size.height))
                        path.move(to: CGPoint(x: 0, y: g.size.height * fraction))
                        path.addLine(to: CGPoint(x: g.size.width, y: g.size.height * fraction))
                    }
                }
                if grid {
                    for fraction in [0.25, 0.5, 0.75] {
                        path.move(to: CGPoint(x: g.size.width * fraction, y: 0))
                        path.addLine(to: CGPoint(x: g.size.width * fraction, y: g.size.height))
                        path.move(to: CGPoint(x: 0, y: g.size.height * fraction))
                        path.addLine(to: CGPoint(x: g.size.width, y: g.size.height * fraction))
                    }
                }
                if cross {
                    let c = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
                    path.move(to: CGPoint(x: c.x - 12, y: c.y))
                    path.addLine(to: CGPoint(x: c.x + 12, y: c.y))
                    path.move(to: CGPoint(x: c.x, y: c.y - 12))
                    path.addLine(to: CGPoint(x: c.x, y: c.y + 12))
                }
            }.stroke(.white.opacity(0.7), lineWidth: 1)
            // Safe areas are inset proportionally on both axes: 90% action, 80% title.
            if safe {
                Rectangle().stroke(.white.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [5]))
                    .padding(.horizontal, g.size.width * 0.05).padding(.vertical, g.size.height * 0.05)
            }
            if titleSafe {
                Rectangle().stroke(Color(hex: 0x7DBDFF).opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .padding(.horizontal, g.size.width * 0.1).padding(.vertical, g.size.height * 0.1)
            }
            if let roll {
                Rectangle().fill(abs(roll) < 2 ? Color.cyan : .orange).frame(
                    width: 100, height: 2
                )
                .rotationEffect(.degrees(-roll)).position(x: g.size.width / 2, y: g.size.height / 2)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

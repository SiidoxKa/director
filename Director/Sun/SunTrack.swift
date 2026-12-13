import Foundation

// Sun paths drawn by the AR tracker: the selected day plus the year's March
// equinox and both solstices, so a scout can see where the light sits at any
// season. Fixed calendar dates (20 March, 21 June, 21 December) are within a
// day of the astronomical events; the path shape changes by well under 0.5°.
struct SunTrack: Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case day, equinox, juneSolstice, decemberSolstice
    }
    struct Sample: Sendable, Equatable {
        let date: Date
        let azimuth: Double
        let elevation: Double
    }
    struct Path: Sendable {
        let kind: Kind
        let day: Date
        // Every 10 minutes across the local day, including night samples;
        // the renderer only joins samples above the horizon.
        let samples: [Sample]
        // Whole local hours with the sun above the horizon, for labels.
        let hours: [Sample]
        // Where the sun's upper limb meets a level horizon (−0.833°, refraction
        // included). Nil on polar days and nights.
        var sunrise: Sample? = nil
        var sunset: Sample? = nil
    }
    let paths: [Path]
    static let horizon = -0.833

    static func build(date: Date, latitude: Double, longitude: Double, timeZone: TimeZone) -> SunTrack {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let year = cal.component(.year, from: date)
        func day(_ month: Int, _ dayOfMonth: Int) -> Date {
            cal.date(from: DateComponents(year: year, month: month, day: dayOfMonth, hour: 12)) ?? date
        }
        let days: [(Kind, Date)] = [
            (.day, date), (.equinox, day(3, 20)), (.juneSolstice, day(6, 21)), (.decemberSolstice, day(12, 21)),
        ]
        return SunTrack(
            paths: days.map { kind, value in
                path(kind: kind, day: value, latitude: latitude, longitude: longitude, calendar: cal)
            })
    }

    private static func path(kind: Kind, day: Date, latitude: Double, longitude: Double, calendar: Calendar)
        -> Path
    {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        var samples: [Sample] = []
        var hours: [Sample] = []
        var time = start
        while time <= end {
            let p = Astro.sun(time, latitude: latitude, longitude: longitude)
            let sample = Sample(date: time, azimuth: p.azimuth, elevation: p.elevation)
            samples.append(sample)
            if calendar.component(.minute, from: time) == 0, p.elevation > 0, time < end { hours.append(sample) }
            time = time.addingTimeInterval(600)
        }
        // Refine each horizon crossing between 10-minute samples by bisection on time.
        var rise: Sample?
        var set: Sample?
        for (a, b) in zip(samples, samples.dropFirst()) {
            let horizon = Self.horizon
            let up = a.elevation < horizon && b.elevation >= horizon
            let down = a.elevation >= horizon && b.elevation < horizon
            guard up || down else { continue }
            var lo = a.date
            var hi = b.date
            for _ in 0..<24 {
                let mid = lo.addingTimeInterval(hi.timeIntervalSince(lo) / 2)
                let above = Astro.sun(mid, latitude: latitude, longitude: longitude).elevation >= Self.horizon
                if above == up { hi = mid } else { lo = mid }
            }
            let p = Astro.sun(hi, latitude: latitude, longitude: longitude)
            let crossing = Sample(date: hi, azimuth: p.azimuth, elevation: p.elevation)
            if up, rise == nil { rise = crossing }
            if down { set = crossing }
        }
        return Path(kind: kind, day: day, samples: samples, hours: hours, sunrise: rise, sunset: set)
    }
}

// Converts a sky direction into ARKit's world frame. With
// ARConfiguration.WorldAlignment.gravityAndHeading, +X points east, +Y up and
// −Z true north. Azimuth is clockwise from true north, elevation above the
// horizon. `headingOffset` rotates the sky clockwise to correct a compass
// error measured by the user against the real sun.
enum SkyDirection {
    static func vector(azimuth: Double, elevation: Double, headingOffset: Double = 0) -> SIMD3<Double> {
        let a = Astro.rad(azimuth + headingOffset)
        let e = Astro.rad(elevation)
        return SIMD3(cos(e) * sin(a), sin(e), -cos(e) * cos(a))
    }
    // Signed horizontal angle from the camera's facing direction to a sky
    // azimuth, in degrees within −180...180 (positive means turn right).
    static func turn(fromHeading heading: Double, toAzimuth azimuth: Double) -> Double {
        Astro.wrap(azimuth - heading + 180) - 180
    }
    // Compass heading of an ARKit world vector projected onto the horizon.
    static func heading(of v: SIMD3<Double>) -> Double {
        Astro.wrap(Astro.deg(atan2(v.x, -v.z)))
    }
}

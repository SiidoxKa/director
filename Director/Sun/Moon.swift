import Foundation

enum Lunar {
    // Meeus, Astronomical Algorithms, Ch.47. Fundamental arguments and the largest
    // periodic terms of Tables 47.A/B. Truncation is suitable for scout planning
    // (~0.1°); terrain and atmospheric refraction dominate horizon-event uncertainty.
    // Rows: D, M, M′, F, longitude (millionths of a degree), distance (thousandths km).
    static let lr: [[Double]] = [
        [0, 0, 1, 0, 6_288_774, -20_905_355], [2, 0, -1, 0, 1_274_027, -3_699_111],
        [2, 0, 0, 0, 658314, -2_955_968], [0, 0, 2, 0, 213618, -569925],
        [0, 1, 0, 0, -185116, 48888], [0, 0, 0, 2, -114332, -3149],
        [2, 0, -2, 0, 58793, 246158], [2, -1, -1, 0, 57066, -152138],
        [2, 0, 1, 0, 53322, -170733], [2, -1, 0, 0, 45758, -204586],
        [0, 1, -1, 0, -40923, -129620], [1, 0, 0, 0, -34720, 108743],
        [0, 1, 1, 0, -30383, 104755], [2, 0, 0, -2, 15327, 10321],
        [0, 0, 1, 2, -12528, 0], [0, 0, 1, -2, 10980, 79661],
        [4, 0, -1, 0, 10675, -34782], [0, 0, 3, 0, 10034, -23210],
        [4, 0, -2, 0, 8548, -21636], [2, 1, -1, 0, -7888, 24208],
        [2, 1, 0, 0, -6766, 30824], [1, 0, -1, 0, -5163, -8379],
        [1, 1, 0, 0, 4987, -16675], [2, -1, 1, 0, 4036, -12831],
        [2, 0, 2, 0, 3994, -10445], [4, 0, 0, 0, 3861, -11650],
        [2, 0, -3, 0, 3665, 14403], [0, 1, -2, 0, -2689, -7003],
        [2, 0, -1, 2, -2602, 0], [2, -1, -2, 0, 2390, 10056],
    ]
    static let b: [[Double]] = [
        [0, 0, 0, 1, 5_128_122], [0, 0, 1, 1, 280602], [0, 0, 1, -1, 277693],
        [2, 0, 0, -1, 173237], [2, 0, -1, 1, 55413], [2, 0, -1, -1, 46271],
        [2, 0, 0, 1, 32573], [0, 0, 2, 1, 17198], [2, 0, 1, -1, 9266],
        [0, 0, 2, -1, 8822], [2, -1, 0, -1, 8216], [2, 0, -2, -1, 4324],
        [2, 0, 1, 1, 4200], [2, 1, 0, -1, -3359], [2, -1, -1, 1, 2463],
        [2, -1, 0, 1, 2211], [2, -1, -1, -1, 2065], [0, 1, -1, -1, -1870],
        [4, 0, -1, -1, 1828], [0, 1, 0, 1, -1794], [0, 0, 0, 3, -1749],
        [0, 1, -1, 1, -1565], [1, 0, 0, 1, -1491], [0, 1, 1, 1, -1475],
        [0, 1, 1, -1, -1410], [0, 1, 0, -1, -1344], [1, 0, 0, -1, -1335],
        [0, 0, 3, 1, 1107], [4, 0, 0, -1, 1021], [4, 0, -1, 1, 833],
    ]
    static func ecliptic(_ date: Date) -> (longitude: Double, latitude: Double, distance: Double) {
        let t = Astro.centuries(date)
        let lp = 218.3164477 + 481267.88123421 * t - 0.0015786 * t * t + t * t * t / 538841 - pow(t, 4) / 65_194_000
        let d = 297.8501921 + 445267.1114034 * t - 0.0018819 * t * t + t * t * t / 545868 - pow(t, 4) / 113_065_000
        let m = 357.5291092 + 35999.0502909 * t - 0.0001536 * t * t + t * t * t / 24_490_000
        let mp = 134.9633964 + 477198.8675055 * t + 0.0087414 * t * t + t * t * t / 69699 - pow(t, 4) / 14_712_000
        let f = 93.2720950 + 483202.0175233 * t - 0.0036539 * t * t - t * t * t / 3_526_000 + pow(t, 4) / 863_310_000
        let e = 1 - 0.002516 * t - 0.0000074 * t * t
        func argument(_ row: [Double]) -> Double { row[0] * d + row[1] * m + row[2] * mp + row[3] * f }
        var lon = 0.0
        var lat = 0.0
        var distance = 0.0
        for row in lr {
            let factor = pow(e, abs(row[1]))
            lon += row[4] * factor * Astro.sinD(argument(row))
            distance += row[5] * factor * Astro.cosD(argument(row))
        }
        for row in b { lat += row[4] * pow(e, abs(row[1])) * Astro.sinD(argument(row)) }
        let a1 = 119.75 + 131.849 * t
        let a2 = 53.09 + 479264.290 * t
        let a3 = 313.45 + 481266.484 * t
        lon += 3958 * Astro.sinD(a1) + 1962 * Astro.sinD(lp - f) + 318 * Astro.sinD(a2)
        lat +=
            -2235 * Astro.sinD(lp) + 382 * Astro.sinD(a3) + 175 * Astro.sinD(a1 - f) + 175 * Astro.sinD(a1 + f) + 127
            * Astro.sinD(lp - mp) - 115 * Astro.sinD(lp + mp)
        return (Astro.wrap(lp + lon / 1e6), lat / 1e6, 385000.56 + distance / 1000)
    }
    static func equatorial(_ date: Date) -> Equatorial {
        let p = ecliptic(date)
        let l = Astro.rad(p.longitude)
        let b = Astro.rad(p.latitude)
        let e = Astro.rad(Astro.obliquity(Astro.centuries(date)))
        return Equatorial(
            ra: Astro.wrap(Astro.deg(atan2(sin(l) * cos(e) - tan(b) * sin(e), cos(l)))),
            dec: Astro.deg(asin(sin(b) * cos(e) + cos(b) * sin(e) * sin(l))), distanceKM: p.distance)
    }
    static func position(_ date: Date, latitude: Double, longitude: Double) -> SkyPosition {
        Astro.horizontal(equatorial(date), date: date, latitude: latitude, longitude: longitude)
    }
    static func phase(_ date: Date) -> (fraction: Double, illumination: Double) {
        let moon = ecliptic(date)
        let sun = Astro.solarElements(date)
        let elongation = Astro.wrap(moon.longitude - sun.longitude)
        let separation = acos(max(-1, min(1, Astro.cosD(moon.latitude) * Astro.cosD(elongation))))
        // Meeus Ch.48: finite Earth–Sun and Earth–Moon distances, not just elongation/2.
        let phaseAngle = atan2(149597870.7 * sin(separation), moon.distance - 149597870.7 * cos(separation))
        return (elongation / 360, (1 + cos(phaseAngle)) / 2)
    }
    // The phase's name (a localization key) for an age fraction from `phase(_:)`:
    // 0 new, 0.25 first quarter, 0.5 full, 0.75 last quarter. Shared with the widget.
    static func phaseName(_ fraction: Double) -> String {
        if fraction < 0.03 || fraction > 0.97 { return "New moon" }
        if fraction < 0.22 { return "Waxing crescent" }
        if fraction < 0.28 { return "First quarter" }
        if fraction < 0.47 { return "Waxing gibbous" }
        if fraction < 0.53 { return "Full moon" }
        if fraction < 0.72 { return "Waning gibbous" }
        if fraction < 0.78 { return "Last quarter" }
        return "Waning crescent"
    }
}

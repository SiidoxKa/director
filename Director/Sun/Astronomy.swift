import Foundation

struct SkyPosition: Sendable {
    let azimuth: Double
    let elevation: Double
}
struct Equatorial: Sendable {
    let ra: Double
    let dec: Double
    let distanceKM: Double
}
enum Astro {
    static func rad(_ d: Double) -> Double { d * .pi / 180 }
    static func deg(_ r: Double) -> Double { r * 180 / .pi }
    static func wrap(_ d: Double) -> Double {
        (d.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
    }
    static func sinD(_ d: Double) -> Double { sin(rad(d)) }
    static func cosD(_ d: Double) -> Double { cos(rad(d)) }
    static func jd(_ date: Date) -> Double { date.timeIntervalSince1970 / 86400 + 2440587.5 }
    static func centuries(_ date: Date) -> Double { (jd(date) - 2_451_545) / 36525 }
    static func obliquity(_ t: Double) -> Double {
        23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
    }
    // NOAA/Meeus: geometric longitude, anomaly, equation of centre, apparent longitude.
    // https://gml.noaa.gov/grad/solcalc/calcdetails.html (not an online dependency).
    static func solarElements(_ date: Date) -> (longitude: Double, dec: Double, equation: Double, ra: Double) {
        let t = centuries(date)
        let l = wrap(280.46646 + t * (36000.76983 + t * 0.0003032))
        let m = 357.52911 + t * (35999.05029 - 0.0001537 * t)
        let e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
        let c =
            sinD(m) * (1.914602 - t * (0.004817 + 0.000014 * t))
            + sinD(2 * m) * (0.019993 - 0.000101 * t) + sinD(3 * m) * 0.000289
        let omega = 125.04 - 1934.136 * t
        let lambda = l + c - 0.00569 - 0.00478 * sinD(omega)
        let eps = obliquity(t) + 0.00256 * cosD(omega)
        let y = pow(tan(rad(eps / 2)), 2)
        let eq =
            4
            * deg(
                y * sinD(2 * l) - 2 * e * sinD(m) + 4 * e * y * sinD(m) * cosD(2 * l)
                    - 0.5 * y * y * sinD(4 * l) - 1.25 * e * e * sinD(2 * m))
        return (
            wrap(lambda), deg(asin(sinD(eps) * sinD(lambda))), eq,
            wrap(deg(atan2(cosD(eps) * sinD(lambda), cosD(lambda))))
        )
    }
    static func sun(_ date: Date, latitude: Double, longitude: Double) -> SkyPosition {
        let s = solarElements(date)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let seconds = date.timeIntervalSince(cal.startOfDay(for: date))
        let minutes = (seconds / 60 + s.equation + 4 * longitude).truncatingRemainder(dividingBy: 1440)
        let hour = minutes / 4 - 180
        let el = deg(asin(max(-1, min(1, sinD(latitude) * sinD(s.dec) + cosD(latitude) * cosD(s.dec) * cosD(hour)))))
        let az = wrap(deg(atan2(sinD(hour), cosD(hour) * sinD(latitude) - tan(rad(s.dec)) * cosD(latitude))) + 180)
        return SkyPosition(azimuth: az, elevation: el)
    }
    static func horizontal(_ e: Equatorial, date: Date, latitude: Double, longitude: Double) -> SkyPosition {
        let t = centuries(date)
        let sidereal = wrap(
            280.46061837 + 360.98564736629 * (jd(date) - 2_451_545) + 0.000387933 * t * t - t * t * t / 38_710_000)
        let h = rad(wrap(sidereal + longitude - e.ra))
        let phi = rad(latitude)
        let dec = rad(e.dec)
        let geocentric = asin(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(h))
        // Lunar horizontal parallax: observer is one Earth radius closer to the horizon plane.
        let parallax = asin(6378.14 / e.distanceKM)
        let elevation = geocentric - asin(sin(parallax) * cos(geocentric))
        return SkyPosition(
            azimuth: wrap(deg(atan2(sin(h), cos(h) * sin(phi) - tan(dec) * cos(phi))) + 180), elevation: deg(elevation))
    }
    static func shadowRatio(elevation: Double) -> Double? {
        guard elevation > 0, elevation <= 90 else { return nil }
        return 1 / tan(rad(elevation))
    }
    static func angularDifference(_ a: Double, _ b: Double) -> Double { abs(wrap(a - b + 180) - 180) }
}

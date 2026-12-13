import CoreLocation
import SwiftUI
import WeatherKit

// Weather for the selected place: the conditions at the chosen shoot time
// (when it is inside the hourly forecast) and the 10-day forecast with the
// shoot day highlighted. Apple Weather attribution is shown with the data.
struct WeatherCard: View {
    let latitude: Double
    let longitude: Double
    let date: Date
    let imperial: Bool
    var timeZone: TimeZone = .current
    @Environment(\.directorTheme) private var theme
    @State private var hours: [HourWeather] = []
    @State private var days: [DayWeather] = []
    @State private var attribution: WeatherAttribution?
    @State private var state = "Loading forecast…"
    private var hour: HourWeather? {
        guard
            let candidate = hours.min(by: {
                abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
            }), abs(candidate.date.timeIntervalSince(date)) < 3601
        else { return nil }
        return candidate
    }
    var body: some View {
        FieldCard {
            DirectorCardHeader(title: "Weather") {
                if !days.isEmpty {
                    Text("\(days.count)-day forecast").font(.caption).foregroundStyle(theme.secondary)
                }
            }
            if let attribution, !days.isEmpty {
                if let hour {
                    HStack(spacing: 14) {
                        DirectorBadge(symbol: hour.symbolName)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: hour.condition.description).font(.callout.weight(.semibold))
                            Text(
                                "Clouds \(Int((hour.cloudCover * 100).rounded()))% · Rain \(Int((hour.precipitationChance * 100).rounded()))% · Wind \(wind(hour.wind.speed))"
                            ).font(.footnote).foregroundStyle(theme.secondary).monospacedDigit()
                        }
                        Spacer(minLength: 0)
                        Text(verbatim: temperature(hour.temperature)).font(.title3.weight(.semibold)).monospacedDigit()
                    }.accessibilityElement(children: .combine)
                    DirectorHairline()
                } else {
                    Text("No hourly forecast for this shoot time.").font(.caption).foregroundStyle(theme.secondary)
                }
                DailyForecastList(days: days, imperial: imperial, highlight: date, timeZone: timeZone)
                HStack {
                    AsyncImage(url: attribution.combinedMarkLightURL) { image in
                        image.resizable().scaledToFit()
                    } placeholder: {
                        Text("Apple Weather").font(.caption2)
                    }.frame(width: 92, height: 14)
                    Spacer()
                    Link("Weather data sources", destination: attribution.legalPageURL).font(.caption2)
                }.foregroundStyle(theme.secondary)
            } else {
                Text(LocalizedStringKey(state)).font(.callout).foregroundStyle(theme.secondary)
            }
        }.task(id: "\((latitude*1000).rounded()),\((longitude*1000).rounded())") {
            hours = []
            days = []
            state = "Loading forecast…"
            do {
                async let weather = WeatherService.shared.weather(
                    for: CLLocation(latitude: latitude, longitude: longitude))
                async let source = WeatherService.shared.attribution
                let (forecast, credit) = try await (weather, source)
                attribution = credit
                hours = Array(forecast.hourlyForecast)
                days = Array(forecast.dailyForecast)
            } catch {
                state =
                    (error as NSError).domain == NSURLErrorDomain
                    ? "Weather is unavailable offline. Your light plan is still available."
                    : "Weather is unavailable right now. Your light plan is still available."
            }
        }
    }
    private func temperature(_ value: Measurement<UnitTemperature>) -> String {
        value.converted(to: imperial ? .fahrenheit : .celsius)
            .formatted(.measurement(width: .narrow, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
    private func wind(_ value: Measurement<UnitSpeed>) -> String {
        value.converted(to: imperial ? .milesPerHour : .kilometersPerHour)
            .formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
}

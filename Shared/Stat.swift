import AppIntents
import Foundation

enum Stat: String, AppEnum, CaseIterable {
    case batterySoc = "soc", houseNow = "house", solarNow = "solar", batteryPower = "battery"
    case gridNow = "grid", batteryVoltage = "volts", batteryCurrent = "amps", temperature
    case gridV, frequency, bmsSoc, bmsAmps, bmsVolts, lemoen, empty

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Stat"
    static let caseDisplayRepresentations: [Stat: DisplayRepresentation] = [
        .batterySoc: "Inverter SOC", .batteryPower: "Battery power",
        .solarNow: "Solar now", .houseNow: "Using now", .gridNow: "Grid power",
        .batteryVoltage: "Battery voltage", .batteryCurrent: "Battery current",
        .temperature: "Battery temperature", .gridV: "Grid voltage", .frequency: "Load frequency",
        .bmsSoc: "BSLBATT SOC", .bmsAmps: "BSLBATT current", .bmsVolts: "BSLBATT voltage",
        .lemoen: "Lemoen power (estimated)", .empty: "(nothing)"
    ]

    func title(_ value: Double?) -> String {
        switch self {
        case .batterySoc: "Inverter SOC"
        case .houseNow: "Using now"
        case .solarNow: "Solar now"
        case .batteryPower: (value ?? 0) > 0 ? "Discharging" : (value ?? 0) < 0 ? "Charging" : "Battery power"
        case .gridNow: (value ?? 0) > 0 ? "Grid import" : (value ?? 0) < 0 ? "Grid export" : "Grid power"
        case .batteryVoltage: "Battery volts"
        case .batteryCurrent: "Battery current"
        case .temperature: "Battery temp"
        case .gridV: "Grid voltage"
        case .frequency: "Frequency"
        case .bmsSoc: "BSLBATT SOC"
        case .bmsAmps: "BSLBATT current"
        case .bmsVolts: "BSLBATT volts"
        case .lemoen: "Lemoen (est.)"
        case .empty: ""
        }
    }

    var symbol: String {
        switch self {
        case .batterySoc, .bmsSoc: "battery.75percent"
        case .houseNow: "house"
        case .solarNow: "sun.max"
        case .temperature: "thermometer.medium"
        case .gridNow, .gridV: "powerplug"
        case .frequency: "waveform.path"
        default: "bolt.batteryblock"
        }
    }

    func format(_ value: Double?) -> String {
        guard let value else { return "–" }
        switch self {
        case .batterySoc, .bmsSoc: return "\(Int(value.rounded()))%"
        case .batteryVoltage, .bmsVolts: return String(format: "%.2f V", value)
        case .gridV: return String(format: "%.1f V", value)
        case .batteryCurrent: return String(format: "%.2f A", value)
        case .bmsAmps: return String(format: "%.0f A", value)
        case .temperature: return String(format: "%.1f °C", value)
        case .frequency: return String(format: "%.2f Hz", value)
        case .empty: return ""
        default:
            let watts = self == .gridNow || self == .batteryPower ? abs(value) : value
            return abs(watts) >= 1000 ? String(format: "%.1f kW", watts / 1000) : "\(Int(watts.rounded())) W"
        }
    }
}

//
//  DisplayFormatter.swift
//  LeverPilot
//

import Foundation

public enum DisplayFormatter: Sendable {
    
    // MARK: - Unit Normalization
    
    /// Normalizes upstream unit tokens (e.g. `gr`, `sec`, `mL/s`) into LeverPilot's
    /// condensed canonical unit set (`g`, `s`, `bar`, `ml/s`, `°C`, `%`).
    public nonisolated static func normalizedUnit(_ raw: String?) -> String {
        guard let raw else { return "" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        switch trimmed.lowercased() {
        case "gr", "g":       return "g"
        case "sec", "s":      return "s"
        case "bar", "bars":   return "bar"
        case "ml/s":          return "ml/s"
        case "°c", "c":       return "°C"
        case "%":             return "%"
        default:              return trimmed
        }
    }
    
    /// Converts ASCII comparison operators (`>=`, `<=`) into typographic symbols (`≥`, `≤`).
    public nonisolated static func comparisonSymbol(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines) {
        case ">=": return "≥"
        case "<=": return "≤"
        default:   return raw
        }
    }
    
    // MARK: - Numeric Formatting
    
    /// Formats a number with fixed decimal places, sanitizing `-0.0` and non-finite values.
    public nonisolated static func decimal(_ value: Double, places: Int = 1) -> String {
        let safe = sanitize(value, threshold: places == 0 ? 0.5 : pow(10.0, -Double(places + 1)))
        return String(format: "%.\(places)f", safe)
    }
    
    /// Formats whole numbers without `.0` (e.g. `28`), preserving one decimal place when fractional (e.g. `2.2`).
    public nonisolated static func compactDecimal(_ value: Double) -> String {
        let safe = sanitize(value, threshold: 0.05)
        let roundedToTenth = (safe * 10.0).rounded() / 10.0
        if abs(roundedToTenth.truncatingRemainder(dividingBy: 1.0)) < 0.05 {
            return String(format: "%.0f", roundedToTenth)
        }
        return String(format: "%.1f", roundedToTenth)
    }
    
    // MARK: - Condensed Inline Strings (Single-Font Contexts)
    
    /// Formats a numeric value with its unit using LeverPilot's condensed spacing rule:
    /// single-glyph units (`g`, `s`, `°C`, `%`) attach tight; multi-letter units (`bar`, `ml/s`) take a space.
    public nonisolated static func inline(_ value: Double, places: Int = 1, unit rawUnit: String?) -> String {
        attach(number: decimal(value, places: places), unit: normalizedUnit(rawUnit))
    }
    
    /// Same condensed spacing rule using `compactDecimal` (e.g. `4g`, `1.5 ml/s`).
    public nonisolated static func inlineCompact(_ value: Double, unit rawUnit: String?) -> String {
        attach(number: compactDecimal(value), unit: normalizedUnit(rawUnit))
    }
    
    /// Formats a symbolic variable reference (`$key`) with its unit, always inserting a space so
    /// the unit never fuses onto the identifier (e.g. `$weight_EightyPercent g`).
    public nonisolated static func inlineVariable(_ key: String, unit rawUnit: String?) -> String {
        let unit = normalizedUnit(rawUnit)
        return unit.isEmpty ? "$\(key)" : "$\(key) \(unit)"
    }
    
    // MARK: - Domain Conveniences
    
    public nonisolated static func grams(_ value: Double, places: Int = 1) -> String {
        inline(value, places: places, unit: "g")
    }
    
    public nonisolated static func temperature(_ value: Double) -> String {
        inline(value, places: 0, unit: "°C")
    }
    
    public nonisolated static func bar(_ value: Double, places: Int = 1) -> String {
        inline(value, places: places, unit: "bar")
    }
    
    public nonisolated static func flow(_ value: Double, places: Int = 1) -> String {
        inline(value, places: places, unit: "ml/s")
    }
    
    public nonisolated static func seconds(_ value: Double, places: Int = 1) -> String {
        inline(value, places: places, unit: "s")
    }
    
    /// Fixed-width (`00.0s`) seconds clock for live HUD telemetry to prevent horizontal jitter.
    public nonisolated static func paddedSeconds(_ value: Double) -> String {
        let safe = max(0.0, sanitize(value, threshold: 0.05))
        return String(format: "%04.1fs", safe)
    }
    
    /// Condensed `m:ss` shot clock (e.g. `0:26`, `1:12`) with no leading zero or trailing `s`.
    public nonisolated static func shotClock(_ seconds: Double) -> String {
        let total = seconds.isFinite ? max(0, Int(seconds)) : 0
        return String(format: "%d:%02d", total / 60, total % 60)
    }
    
    public nonisolated static func brewRatio(dose: Double, output: Double) -> String {
        guard dose > 0, output.isFinite else { return "1:—" }
        return String(format: "1:%.1f", max(0.0, output) / dose)
    }
    
    public nonisolated static func counter(current: Int, total: Int) -> String {
        String(format: "%02d / %02d", current, total)
    }
    
    // MARK: - Internal Helpers
    
    private nonisolated static func attach(number: String, unit: String) -> String {
        guard !unit.isEmpty else { return number }
        switch unit {
        case "bar", "ml/s":
            return "\(number) \(unit)"
        default:
            return "\(number)\(unit)"
        }
    }
    
    private nonisolated static func sanitize(_ value: Double, threshold: Double) -> Double {
        guard value.isFinite else { return 0.0 }
        return abs(value) < threshold ? 0.0 : value
    }
}

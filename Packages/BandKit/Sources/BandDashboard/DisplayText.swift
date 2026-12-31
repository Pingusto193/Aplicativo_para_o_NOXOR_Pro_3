import BandCore
import Foundation

/// Datas e horários em português. Não dependem do idioma configurado no aparelho, para que o app
/// não misture idiomas na mesma tela.
public enum DateText {
    private static let months = [
        "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro",
        "outubro", "novembro", "dezembro",
    ]
    private static let shortMonths = [
        "jan.", "fev.", "mar.", "abr.", "mai.", "jun.", "jul.", "ago.", "set.", "out.", "nov.", "dez.",
    ]
    private static let weekdays = [
        "segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado", "domingo",
    ]
    private static let shortWeekdays = ["seg.", "ter.", "qua.", "qui.", "sex.", "sáb.", "dom."]
    private static let initials = ["S", "T", "Q", "Q", "S", "S", "D"]

    public static func weekday(_ day: LocalDay) -> String { weekdays[day.weekdayIndex] }
    public static func shortWeekday(_ day: LocalDay) -> String { shortWeekdays[day.weekdayIndex] }
    public static func weekdayInitial(_ day: LocalDay) -> String { initials[day.weekdayIndex] }
    public static func shortMonth(_ day: LocalDay) -> String { shortMonths[day.month - 1] }

    /// "quarta-feira, 30 de dezembro"
    public static func full(_ day: LocalDay) -> String {
        "\(weekday(day)), \(day.day) de \(months[day.month - 1])"
    }

    /// "30 de dez."
    public static func short(_ day: LocalDay) -> String { "\(day.day) de \(shortMonth(day))" }

    /// "30 de dez. de 2026"
    public static func shortWithYear(_ day: LocalDay) -> String { "\(short(day)) de \(day.year)" }

    /// "Hoje", "Ontem" ou "seg., 28 de dez."
    public static func relative(_ day: LocalDay, today: LocalDay) -> String {
        switch day.days(until: today) {
        case 0: "Hoje"
        case 1: "Ontem"
        default: "\(shortWeekday(day)), \(day.year == today.year ? short(day) : shortWithYear(day))"
        }
    }

    /// Período de um ponto do gráfico: um dia, uma semana ou um mês.
    public static func range(_ range: DayRange) -> String {
        let (first, last) = (range.first, range.last)
        if first == last { return "\(shortWeekday(first)), \(short(first))" }
        if first.day == 1, last.adding(days: 1).day == 1, first.month == last.month {
            return "\(months[first.month - 1]) de \(first.year)"
        }
        return first.month == last.month
            ? "\(first.day) a \(short(last))" : "\(short(first)) a \(short(last))"
    }

    /// Minutos do dia em relógio de 24 horas. Aceita valores negativos: −48 → "23:12".
    public static func clock(_ minute: Int) -> String {
        let wrapped = (minute % 1_440 + 1_440) % 1_440
        let (hours, minutes) = (wrapped / 60, wrapped % 60)
        return "\(hours < 10 ? "0" : "")\(hours):\(minutes < 10 ? "0" : "")\(minutes)"
    }

    public static func clock(_ date: Date, in timeZone: TimeZone) -> String {
        clock(minuteOfDay(date, in: timeZone))
    }

    /// Há quanto tempo algo aconteceu: "agora", "há 12 min", "há 3 h", "ontem, 22:10", "28 de dez.".
    public static func elapsed(since date: Date, now: Date, in timeZone: TimeZone) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return "agora" }
        if minutes < 60 { return "há \(minutes) min" }
        let day = LocalDay(date, in: timeZone)
        switch day.days(until: LocalDay(now, in: timeZone)) {
        case ...0: return "há \(minutes / 60) h"
        case 1: return "ontem, \(clock(date, in: timeZone))"
        default: return short(day)
        }
    }

    static func minuteOfDay(_ date: Date, in timeZone: TimeZone) -> Int {
        let local = Int(date.timeIntervalSince1970.rounded(.down)) + timeZone.secondsFromGMT(for: date)
        return (local % 86_400 + 86_400) % 86_400 / 60
    }

    /// Saudação pelo horário: madrugada conta como noite.
    public static func greeting(at date: Date, in timeZone: TimeZone) -> String {
        switch minuteOfDay(date, in: timeZone) / 60 {
        case 5..<12: "Bom dia"
        case 12..<18: "Boa tarde"
        default: "Boa noite"
        }
    }
}

public enum DistanceUnit: String, CaseIterable, Codable, Sendable, Identifiable {
    case kilometers, miles

    public var id: String { rawValue }
    public var title: String { self == .kilometers ? "Quilômetros" : "Milhas" }
    public var symbol: String { self == .kilometers ? "km" : "mi" }

    public func value(fromMeters meters: Double) -> Double {
        meters / (self == .kilometers ? 1_000 : 1_609.344)
    }
}

/// Números no formato brasileiro.
public enum NumberText {
    /// `4.86` → "4,9".
    public static func decimal(_ value: Double, digits: Int = 1) -> String {
        let scale = pow(10, Double(digits))
        let scaled = Int((abs(value) * scale).rounded())
        let sign = value < 0 && scaled > 0 ? "−" : ""
        let divisor = Int(scale)
        let whole = grouped(scaled / divisor)
        guard digits > 0 else { return sign + whole }
        let fraction = String(scaled % divisor)
        return sign + whole + "," + String(repeating: "0", count: digits - fraction.count) + fraction
    }

    /// `12345` → "12.345".
    public static func grouped(_ value: Int) -> String {
        var digits = String(value.magnitude)
        var groups: [String] = []
        while digits.count > 3 {
            groups.insert(String(digits.suffix(3)), at: 0)
            digits.removeLast(3)
        }
        groups.insert(digits, at: 0)
        return (value < 0 ? "−" : "") + groups.joined(separator: ".")
    }

    /// Curto, para eixos: "0", "500", "2,5 mil", "15 mil".
    public static func compact(_ value: Double) -> String {
        guard abs(value) >= 1_000 else { return grouped(Int(value.rounded())) }
        let thousands = decimal(value / 1_000)
        return (thousands.hasSuffix(",0") ? String(thousands.dropLast(2)) : thousands) + " mil"
    }

    /// Diferença sempre com sinal: "+4", "−12", "0".
    public static func signed(_ value: Int) -> String {
        value > 0 ? "+\(grouped(value))" : grouped(value)
    }

    public static func distance(_ meters: Double, unit: DistanceUnit) -> String {
        decimal(unit.value(fromMeters: meters), digits: 1)
    }
}

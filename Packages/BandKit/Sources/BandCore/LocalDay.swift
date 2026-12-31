import Foundation

/// Dia civil (ano-mês-dia), sem fuso horário.
///
/// A pulseira não conhece fusos: ela conta minutos a partir da meia-noite do relógio que
/// recebeu do telefone. Por isso o app agrupa tudo por dia civil e só converte para um
/// instante absoluto (`Date`) quando sabe em qual fuso a medição aconteceu.
public struct LocalDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Retorna `nil` para datas inexistentes (ex.: 30 de fevereiro).
    public init?(year: Int, month: Int, day: Int) {
        guard (1...9999).contains(year), (1...12).contains(month),
            day >= 1, day <= LocalDay.numberOfDays(inMonth: month, year: year)
        else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Dia civil em que o instante `date` cai, visto do fuso `timeZone`.
    public init(_ date: Date, in timeZone: TimeZone) {
        let local = Int(date.timeIntervalSince1970.rounded(.down)) + timeZone.secondsFromGMT(for: date)
        self.init(daysSinceEpoch: local.flooredDivision(by: 86_400))
    }

    /// Minuto do relógio de parede, de 0 a 1439. No dia de uma mudança de horário, difere do tempo que
    /// passou desde a meia-noite.
    public static func minuteOfDay(_ date: Date, in timeZone: TimeZone) -> Int {
        let local = Int(date.timeIntervalSince1970.rounded(.down)) + timeZone.secondsFromGMT(for: date)
        return local.flooredRemainder(dividingBy: 86_400) / 60
    }

    /// Chave inteira `AAAAMMDD`, usada como índice no banco local.
    public init?(key: Int) {
        self.init(year: key / 10_000, month: (key / 100) % 100, day: key % 100)
    }

    /// Interpreta `AAAA-MM-DD`.
    public init?(isoString: String) {
        let parts = isoString.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2])
        else { return nil }
        self.init(year: y, month: m, day: d)
    }

    /// Número de dias desde 1970-01-01 (calendário gregoriano proléptico).
    public init(daysSinceEpoch: Int) {
        // Algoritmo "civil from days", de domínio público (Howard Hinnant).
        let z = daysSinceEpoch + 719_468
        let era = z.flooredDivision(by: 146_097)
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1_460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let m = mp < 10 ? mp + 3 : mp - 9
        self.year = yoe + era * 400 + (m <= 2 ? 1 : 0)
        self.month = m
        self.day = doy - (153 * mp + 2) / 5 + 1
    }

    public var daysSinceEpoch: Int {
        let y = month <= 2 ? year - 1 : year
        let era = y.flooredDivision(by: 400)
        let yoe = y - era * 400
        let doy = (153 * (month > 2 ? month - 3 : month + 9) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    public var key: Int { year * 10_000 + month * 100 + day }

    public var isoString: String {
        func pad(_ value: Int, _ width: Int) -> String {
            let text = String(value)
            return String(repeating: "0", count: max(0, width - text.count)) + text
        }
        return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))"
    }

    public var description: String { isoString }

    /// 0 = segunda-feira … 6 = domingo.
    public var weekdayIndex: Int { (daysSinceEpoch + 3).flooredRemainder(dividingBy: 7) }

    public func adding(days: Int) -> LocalDay {
        LocalDay(daysSinceEpoch: daysSinceEpoch + days)
    }

    /// Quantos dias separam `self` de `other` (positivo quando `other` é posterior).
    public func days(until other: LocalDay) -> Int {
        other.daysSinceEpoch - daysSinceEpoch
    }

    /// Instante absoluto correspondente a "`minutes` minutos depois da meia-noite", no relógio
    /// de parede do fuso indicado. Aceita valores negativos (dia anterior) e acima de 1440.
    ///
    /// Horário de verão: em um horário que não existe (relógio adiantado) o resultado é deslocado
    /// para frente; em um horário que ocorre duas vezes, vale a primeira ocorrência.
    public func date(minutesFromMidnight minutes: Int, in timeZone: TimeZone) -> Date {
        let naive = TimeInterval(daysSinceEpoch) * 86_400 + TimeInterval(minutes) * 60
        let offsetBefore = timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: naive - 86_400))
        let offsetAfter = timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: naive + 86_400))
        for offset in [offsetBefore, offsetAfter] {
            let candidate = Date(timeIntervalSince1970: naive - TimeInterval(offset))
            if timeZone.secondsFromGMT(for: candidate) == offset { return candidate }
        }
        return Date(timeIntervalSince1970: naive - TimeInterval(offsetBefore))
    }

    public func start(in timeZone: TimeZone) -> Date {
        date(minutesFromMidnight: 0, in: timeZone)
    }

    /// Intervalo absoluto [meia-noite, meia-noite seguinte). Pode ter 23 ou 25 horas.
    public func interval(in timeZone: TimeZone) -> DateInterval {
        DateInterval(start: start(in: timeZone), end: adding(days: 1).start(in: timeZone))
    }

    public static func < (lhs: LocalDay, rhs: LocalDay) -> Bool { lhs.key < rhs.key }

    static func numberOfDays(inMonth month: Int, year: Int) -> Int {
        switch month {
        case 2:
            let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return isLeap ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }
}

extension LocalDay: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let value = LocalDay(isoString: text) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Data inválida: \(text)")
        }
        self = value
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(isoString)
    }
}

/// Intervalo fechado de dias civis.
public struct DayRange: Hashable, Sendable {
    public let first: LocalDay
    public let last: LocalDay

    public init(first: LocalDay, last: LocalDay) {
        self.first = min(first, last)
        self.last = max(first, last)
    }

    /// Os `count` dias que terminam em `last` (inclusive).
    public init(endingAt last: LocalDay, count: Int) {
        self.init(first: last.adding(days: -(max(1, count) - 1)), last: last)
    }

    public var count: Int { first.days(until: last) + 1 }

    public var days: [LocalDay] { (0..<count).map { first.adding(days: $0) } }

    public func contains(_ day: LocalDay) -> Bool { day >= first && day <= last }

    /// Intervalo imediatamente anterior, com a mesma duração — usado nas comparações.
    public var previous: DayRange {
        DayRange(first: first.adding(days: -count), last: first.adding(days: -1))
    }
}

extension Int {
    func flooredDivision(by divisor: Int) -> Int {
        let quotient = self / divisor
        return (self % divisor != 0 && (self < 0) != (divisor < 0)) ? quotient - 1 : quotient
    }

    func flooredRemainder(dividingBy divisor: Int) -> Int {
        self - flooredDivision(by: divisor) * divisor
    }
}

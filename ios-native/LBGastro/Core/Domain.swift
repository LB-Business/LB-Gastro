import Foundation
import CoreFoundation

typealias JSON = [String: Any]
extension Dictionary where Key == String, Value == Any {
    func string(_ key: String, _ fallback: String = "") -> String { self[key] as? String ?? fallback }
    func integer(_ key: String) -> Int64 { (self[key] as? NSNumber)?.int64Value ?? 0 }
    func number(_ key: String) -> Double? { (self[key] as? NSNumber)?.doubleValue }
    func object(_ key: String) -> JSON { self[key] as? JSON ?? [:] }
    func rows(_ key: String) -> [JSON] { self[key] as? [JSON] ?? [] }
    func flag(_ key: String) -> Bool { self[key] as? Bool == true }
    func present(_ key: String) -> Bool { self[key] != nil && !(self[key] is NSNull) }
}

enum AR {
    static let zone = TimeZone(identifier: "America/Argentina/Buenos_Aires")!
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = zone; c.firstWeekday = 2; return c
    }
    static func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "es_AR"); f.calendar = calendar
        f.timeZone = zone; f.dateFormat = pattern; return f.string(from: date)
    }
    static func parseDay(_ day: String) -> Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = calendar
        f.timeZone = zone; f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
        return f.date(from: day)
    }
    static func iso(_ str: String) -> Date? {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = f.date(from: str) { return date }
        f.formatOptions = [.withInternetDateTime]; return f.date(from: str)
    }
    static func day(_ date: Date) -> String { format(date, "yyyy-MM-dd") }
    static var today: Date { calendar.startOfDay(for: Date()) }
    static let earliest = parseDay("2000-01-01")!
    static func time(_ raw: String) -> String { iso(raw).map { format($0, "dd/MM · HH:mm") } ?? "—" }
    static func timestamp(_ ms: Double?) -> Date? { ms.map { Date(timeIntervalSince1970: $0 / 1000) } }
    static func shiftTime(_ ms: Double?, full: Bool = false) -> String {
        timestamp(ms).map { format($0, full ? "dd/MM · HH:mm" : "HH:mm") } ?? "—"
    }
    static func money(_ cents: Int64) -> String {
        let f = NumberFormatter(); f.locale = Locale(identifier: "es_AR")
        f.numberStyle = .decimal; f.groupingSeparator = "."; f.decimalSeparator = ","
        f.minimumFractionDigits = cents % 100 == 0 ? 0 : 2; f.maximumFractionDigits = 2
        return "$ " + (f.string(from: NSDecimalNumber(decimal: Decimal(cents) / 100)) ?? String(cents))
    }
    static func orderNumber(_ n: Int64) -> String { String(format: "%03lld", n) }
    static func quantity(_ n: Double) -> String {
        let f = NumberFormatter(); f.locale = Locale(identifier: "es_AR"); f.numberStyle = .decimal; f.maximumFractionDigits = 3
        return f.string(from: NSNumber(value: n)) ?? String(n)
    }
}
enum Period: String, CaseIterable, Identifiable {
    case today, week, month
    var id: String { rawValue }
    var title: String { switch self { case .today: return "Día"; case .week: return "Semana"; case .month: return "Mes" } }
    func start(_ date: Date) -> Date {
        switch self {
        case .today: return AR.calendar.startOfDay(for: date)
        case .week: return AR.calendar.dateInterval(of: .weekOfYear, for: date)!.start
        case .month: return AR.calendar.dateInterval(of: .month, for: date)!.start
        }
    }
    func move(_ date: Date, _ step: Int) -> Date {
        AR.calendar.date(byAdding: self == .month ? .month : .day, value: step * (self == .week ? 7 : 1), to: start(date))!
    }
    func end(_ date: Date) -> Date { AR.calendar.date(byAdding: .day, value: -1, to: move(date, 1))! }
    func label(_ date: Date) -> String {
        switch self {
        case .today: return AR.format(date, "EEEE d 'de' MMMM").capitalized
        case .week: return AR.format(start(date), "d MMM") + " – " + AR.format(end(date), "d MMM")
        case .month: return AR.format(date, "MMMM yyyy").capitalized
        }
    }
}

struct OrderFilters: Equatable {
    var period = "all", payment = "", status = "", number = ""
    var anchor = AR.today, from = AR.today, to = AR.today
    static let periods = [("all","Todos los pedidos"),("today","Día"),("yesterday","Ayer"),("week","Semana"),("month","Mes"),("custom","Rango de fechas")]
    var filtered: Bool { period != "all" || !payment.isEmpty || !status.isEmpty || !number.isEmpty }
    var label: String { Self.periods.first { $0.0 == period }?.1 ?? period }
    var query: [String:String] {
        var q = ["period":period]
        if ["today","week","month"].contains(period) { q["anchor"] = AR.day(anchor) }
        if period == "custom" { q["from"] = AR.day(from); q["to"] = AR.day(to) }
        if !payment.isEmpty { q["payment"] = payment }
        if !status.isEmpty { q["status"] = status }
        if !number.isEmpty { q["number"] = number }
        return q
    }
    var valid: Bool {
        (number.isEmpty || (number.count <= 12 && number.utf8.allSatisfy { (48...57).contains($0) } && (Int64(number) ?? 0) > 0)) && (period != "custom" || from <= to)
    }
}
func orderKey(_ o: JSON) -> String { o.string("deviceId") + ":" + String(describing: o["localId"] ?? "") }
func revenue(_ s: JSON) -> Int64 { s.integer("cashCents") + s.integer("cardCents") + s.integer("transferCents") }
func expected(_ s: JSON) -> Int64 { s.integer("openingCents") + s.integer("cashCents") + s.integer("cashInCents") - s.integer("cashOutCents") }
func closed(_ s: JSON) -> Bool { s.present("closedAt") && s.number("countedCents") != nil }
struct ProductUnits: Identifiable, Equatable {
    let category: String, name: String; var units: Int64
    var id: String { "\(category.utf8.count):\(category)\(name)" }
}
func summarizeProducts(_ shifts: [JSON]) -> [ProductUnits]? {
    var totals: [String:ProductUnits] = [:]
    for shift in shifts {
        guard let items = shift["products"] as? [JSON] else { return nil }
        for p in items {
            guard let name = p["name"] as? String, let category = p["category"] as? String,
                  let count = p["units"] as? NSNumber, CFGetTypeID(count) != CFBooleanGetTypeID(), count.doubleValue >= 1,
                  count.doubleValue == Double(count.int64Value) else { return nil }
            let item = ProductUnits(category: category, name: name, units: count.int64Value)
            totals[item.id, default: ProductUnits(category: category, name: name, units: 0)].units += item.units
        }
    }
    let rank = ["Panchos":0,"Bebidas":1,"Helados":2]
    return totals.values.sorted {
        let a = rank[$0.category, default: 3], b = rank[$1.category, default: 3]
        if a != b { return a < b }
        return $0.category == $1.category ? $0.name < $1.name : $0.category < $1.category
    }
}
struct ShiftGroup: Identifiable {
    let name: String, start: String, end: String, duration: Double
    var sessions: [JSON] = []
    var id: String { "\(name.utf8.count):\(name)|\(start)|\(end)|\(duration)" }
    var title: String { "\(name) · \(start)–\(end)" }
    var sales: Int64 { sessions.reduce(0) { $0 + revenue($1) } }
    func sum(_ k: String) -> Int64 { sessions.reduce(0) { $0 + $1.integer(k) } }
    var closedCount: Int { sessions.filter(closed).count }
    var shortage: Int64 { sessions.filter(closed).reduce(0) { $0 + max(0, expected($1) - $1.integer("countedCents")) } }
    var surplus: Int64 { sessions.filter(closed).reduce(0) { $0 + max(0, $1.integer("countedCents") - expected($1)) } }
}
enum DomainError: LocalizedError, Equatable {
    case invalid, truncated
    var errorDescription: String? { self == .truncated ? "Hay demasiados turnos en un día. No se mostrará un total incompleto." : "Respuesta de turnos incompleta o inválida." }
}
func groupShifts(_ shifts: [JSON]) throws -> [ShiftGroup] {
    var grouped: [String:ShiftGroup] = [:]
    for s in shifts {
        guard let a = s.number("windowStart"), let b = s.number("windowEnd"), b > a else { throw DomainError.invalid }
        let g = ShiftGroup(name: s.string("name","Turno"), start: AR.shiftTime(a), end: AR.shiftTime(b), duration: b-a)
        grouped[g.id, default:g].sessions.append(s)
    }
    return grouped.values.sorted { ($0.start,$0.name) < ($1.start,$1.name) }
}

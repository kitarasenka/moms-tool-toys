import Foundation

/// Отрезок работы: от «Старт» до «Пауза» (или до сна, блокировки, бездействия).
struct Session: Codable, Identifiable, Hashable {
    var id = UUID()
    var start: Date
    var end: Date

    var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

/// Отрезки по календарным дням: отрезок через полночь делится между днями.
enum Days {
    /// Части отрезка [start, end) по дням: (начало дня, секунды).
    static func split(_ start: Date, _ end: Date, calendar: Calendar = .current) -> [(day: Date, seconds: TimeInterval)] {
        guard end > start else { return [] }
        var out: [(Date, TimeInterval)] = []
        var cur = start
        while cur < end {
            let day = calendar.startOfDay(for: cur)
            let next = calendar.date(byAdding: .day, value: 1, to: day) ?? end
            let stop = min(next, end)
            out.append((day, stop.timeIntervalSince(cur)))
            cur = stop
        }
        return out
    }

    /// Сумма по дням (ключ — начало дня).
    static func totals(_ intervals: [(Date, Date)], calendar: Calendar = .current) -> [Date: TimeInterval] {
        var out: [Date: TimeInterval] = [:]
        for (a, b) in intervals {
            for part in split(a, b, calendar: calendar) { out[part.day, default: 0] += part.seconds }
        }
        return out
    }

    /// Сколько из [start, end) приходится на день `day`.
    static func overlap(_ start: Date, _ end: Date, day: Date, calendar: Calendar = .current) -> TimeInterval {
        let d0 = calendar.startOfDay(for: day)
        guard let d1 = calendar.date(byAdding: .day, value: 1, to: d0) else { return 0 }
        return max(0, min(end, d1).timeIntervalSince(max(start, d0)))
    }

    /// Последние `count` дней по порядку, заканчивая днём `today`.
    static func last(_ count: Int, until today: Date, calendar: Calendar = .current) -> [Date] {
        let d = calendar.startOfDay(for: today)
        return (0..<max(count, 0)).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: d) }
    }
}

/// Форматы времени.
enum Clock {
    /// «5:07:03» или «5:07» (часы не ограничены 24).
    static func hms(_ t: TimeInterval, seconds: Bool) -> String {
        let s = max(0, Int(t))
        return seconds ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                       : String(format: "%d:%02d", s / 3600, s / 60 % 60)
    }

    /// «5 ч 12 мин» — словами на языке приложения.
    static func duration(_ t: TimeInterval, locale: Locale = L10n.locale) -> String {
        let f = DateComponentsFormatter()
        var cal = Calendar.current
        cal.locale = locale
        f.calendar = cal
        f.unitsStyle = .abbreviated
        let whole = Int(max(0, t)) / 60
        f.allowedUnits = whole >= 60 ? (whole % 60 == 0 ? [.hour] : [.hour, .minute]) : [.minute]
        f.zeroFormattingBehavior = .dropLeading
        return f.string(from: (max(0, t) / 60).rounded(.down) * 60) ?? hms(t, seconds: false)
    }

    /// Цель дня из настроек: 8 → «8 ч», 7,5 → «7 ч 30 мин».
    static func goal(_ hours: Double) -> String { duration(hours * 3600) }
}

/// Файл записей: ~/Library/Application Support/TimeMom/sessions.json.
/// `open` — идущий отрезок; его `lastSeen` обновляется раз в полминуты, чтобы после сбоя или выключения
/// питания засчитать время до последней отметки, а не до следующего запуска.
struct StoreData: Codable, Equatable {
    struct Open: Codable, Equatable {
        var start: Date
        var lastSeen: Date
    }

    var version = 1
    var sessions: [Session] = []
    var open: Open?
}

final class Store {
    /// nil — только в памяти (демо и самопроверка без файла).
    let url: URL?

    init(url: URL?) { self.url = url }

    static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("TimeMom/sessions.json")
    }

    func load() -> StoreData {
        guard let url, let data = try? Data(contentsOf: url) else { return StoreData() }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let d = try? dec.decode(StoreData.self, from: data) { return d }
        // Испорченный файл не затираем молча — откладываем копию рядом.
        try? FileManager.default.copyItem(at: url, to: url.deletingPathExtension().appendingPathExtension("broken-\(Int(Date().timeIntervalSince1970)).json"))
        return StoreData()
    }

    @discardableResult
    func save(_ d: StoreData) -> Bool {
        guard let url else { return true }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try enc.encode(d).write(to: url, options: .atomic)
            return true
        } catch {
            NSLog("TimeMom: failed to save sessions: \(error)")
            return false
        }
    }

    /// Закрыть отрезок, оставшийся с прошлого запуска (сбой, выключение питания), по последней отметке.
    static func recover(_ d: inout StoreData) {
        guard let o = d.open else { return }
        if o.lastSeen.timeIntervalSince(o.start) >= 1 { d.sessions.append(Session(start: o.start, end: o.lastSeen)) }
        d.open = nil
    }
}

/// CSV для «Экспорт…»: один отрезок — одна строка.
enum CSV {
    static func make(_ sessions: [Session], calendar: Calendar = .current) -> String {
        let day = DateFormatter()
        day.calendar = calendar
        day.timeZone = calendar.timeZone
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"
        let time = DateFormatter()
        time.calendar = calendar
        time.timeZone = calendar.timeZone
        time.locale = Locale(identifier: "en_US_POSIX")
        time.dateFormat = "yyyy-MM-dd HH:mm:ss"
        var lines = ["date,start,end,minutes"]
        for s in sessions.sorted(by: { $0.start < $1.start }) {
            lines.append("\(day.string(from: s.start)),\(time.string(from: s.start)),\(time.string(from: s.end)),\(String(format: "%.1f", s.duration / 60))")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

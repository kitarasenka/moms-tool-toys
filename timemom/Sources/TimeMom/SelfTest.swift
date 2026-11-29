import Foundation

/// `swift run TimeMom --selftest` — без окна; файл записей только во временной папке, сон Mac не трогается.
enum SelfTest {
    private static var failures = 0

    private static func check(_ ok: Bool, _ what: String, line: Int = #line) {
        if ok { print("  ✓ \(what)") } else { failures += 1; print("  ✗ \(what) (строка \(line))") }
    }

    static func run() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Moscow")!
        func date(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
            cal.date(from: DateComponents(year: 2026, month: 3, day: d, hour: h, minute: m))!
        }

        print("Цвета")
        let p = Palette.standard
        check(p.rgb(0) == p.stops[0], "0 % — бордовый")
        check(p.rgb(1) == p.stops[4], "100 % — тёмно-зелёный")
        check(p.rgb(1.01) == p.over, "сверх цели — фиолетовый")
        check(p.rgb(-1) == p.stops[0], "меньше нуля — как 0 %")
        check(p.rgb(0.5) == p.stops[2], "50 % — оранжевый (средняя точка)")
        let mid = p.rgb(0.125)
        check(abs(mid.r - (p.stops[0].r + p.stops[1].r) / 2) < 1e-9, "между точками — плавно")
        let back = RGB(RGB(0.2, 0.4, 0.6).color)
        check(abs(back.r - 0.2) < 0.01 && abs(back.b - 0.6) < 0.01, "цвет переживает Color → RGB")

        print("Дни")
        let parts = Days.split(date(10, 22), date(11, 2, 30), calendar: cal)
        check(parts.count == 2 && parts[0].seconds == 2 * 3600 && parts[1].seconds == 2.5 * 3600, "отрезок через полночь делится")
        check(parts.first?.day == cal.startOfDay(for: date(10, 12)), "часть дня — от начала дня")
        let totals = Days.totals([(date(10, 9), date(10, 13)), (date(10, 14), date(10, 18, 30)), (date(10, 23), date(11, 1))], calendar: cal)
        check(totals[cal.startOfDay(for: date(10, 1))] == 9.5 * 3600, "сумма за день — 9,5 ч")
        check(totals[cal.startOfDay(for: date(11, 1))] == 3600, "хвост в следующем дне — 1 ч")
        check(Days.overlap(date(10, 23), date(11, 1), day: date(11, 12), calendar: cal) == 3600, "пересечение с днём")
        let last = Days.last(7, until: date(11, 15), calendar: cal)
        check(last.count == 7 && last.last == cal.startOfDay(for: date(11, 0)) && last.first == cal.startOfDay(for: date(5, 0)), "последние 7 дней")
        check(Days.split(date(10, 9), date(10, 9), calendar: cal).isEmpty, "пустой отрезок — ничего")

        print("Время")
        check(Clock.hms(5 * 3600 + 7 * 60 + 3, seconds: true) == "5:07:03", "5:07:03")
        check(Clock.hms(26 * 3600 + 60, seconds: false) == "26:01", "часы больше суток")
        check(Clock.hms(-5, seconds: true) == "0:00:00", "отрицательное — ноль")
        check(Clock.duration(0, locale: Locale(identifier: "en_US")).contains("0"), "0 мин")
        check(Clock.duration(5 * 3600 + 12 * 60 + 59, locale: Locale(identifier: "en_US")) == "5h 12m", "5h 12m (секунды отбрасываются)")

        print("Файл записей")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("timemom-selftest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = Store(url: dir.appendingPathComponent("sessions.json"))
        check(store.load() == StoreData(), "нет файла — пусто")
        var d = StoreData(sessions: [Session(start: date(10, 9), end: date(10, 12))],
                          open: .init(start: date(10, 13), lastSeen: date(10, 15, 30)))
        check(store.save(d), "запись")
        let loaded = store.load()
        check(loaded == d, "чтение — то же самое")
        d = loaded
        Store.recover(&d)
        check(d.open == nil && d.sessions.count == 2 && d.sessions[1].end == date(10, 15, 30),
              "незакрытый отрезок после сбоя — до последней отметки")
        try? Data("{испорчено".utf8).write(to: store.url!)
        check(store.load() == StoreData(), "испорченный файл — пусто")
        let broken = (try? FileManager.default.contentsOfDirectory(atPath: dir.path))?.filter { $0.contains("broken") } ?? []
        check(broken.count == 1, "испорченный файл отложен рядом")

        print("CSV")
        let csv = CSV.make([Session(start: date(10, 9), end: date(10, 10, 30))], calendar: cal)
        check(csv == "date,start,end,minutes\n2026-03-10,2026-03-10 09:00:00,2026-03-10 10:30:00,90.0\n", "строка отрезка")

        print("Счётчик (в памяти)")
        MainActor.assumeIsolated {
            let s = AppState(demo: false, store: Store(url: nil), defaults: nil)
            s.prefs.keepAwake = .off  // настоящий запрет сна в самопроверке не ставим
            check(s.sessions.isEmpty && !s.running, "старт с пустыми записями")
            s.start()
            check(s.running, "старт")
            s.pause()
            check(!s.running && s.sessions.isEmpty, "отрезок короче секунды не записывается")
            check(s.sleepGuard.mode == .off, "запрет сна выключен")
            let now = Date()
            check(s.add(start: now.addingTimeInterval(-7200), end: now.addingTimeInterval(-3600)) == nil, "добавить вручную")
            check(s.add(start: now.addingTimeInterval(-5400), end: now.addingTimeInterval(-1800)) != nil, "пересечение не добавляется")
            check(s.add(start: now.addingTimeInterval(-60), end: now.addingTimeInterval(-120)) != nil, "конец раньше начала — нет")
            check(s.add(start: now.addingTimeInterval(3600), end: now.addingTimeInterval(7200)) != nil, "будущее — нет")
            check(s.days(3).count == 3, "три дня в истории")
            s.delete(s.sessions[0])
            check(s.sessions.isEmpty, "удаление")
        }

        print(failures == 0 ? "✓ Всё в порядке" : "✗ Ошибок: \(failures)")
        exit(failures == 0 ? 0 : 1)
    }
}

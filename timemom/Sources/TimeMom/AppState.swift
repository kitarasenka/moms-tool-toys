import AppKit
import Observation
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case today, history, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: String(localized: "Сегодня")
        case .history: String(localized: "История")
        case .settings: String(localized: "Настройки")
        }
    }

    var icon: String {
        switch self {
        case .today: "timer"
        case .history: "chart.bar.xaxis"
        case .settings: "gearshape"
        }
    }
}

/// Почему счётчик встал сам (и сам же продолжит).
enum AutoPause: Equatable {
    case lock, sleep, idle

    var title: String {
        switch self {
        case .lock: String(localized: "Пауза: экран заблокирован")
        case .sleep: String(localized: "Пауза: Mac спал")
        case .idle: String(localized: "Пауза: вас нет за Mac")
        }
    }
}

@MainActor
@Observable
final class AppState {
    let demo: Bool
    let prefs: Preferences
    var section: Page = .today
    var sessions: [Session] = []
    /// Начало идущего отрезка; nil — счётчик на паузе.
    private(set) var openStart: Date?
    private(set) var autoPaused: AutoPause?
    /// Текущее время — обновляется раз в секунду. Читать только там, где видны секунды:
    /// всё, что его читает, перерисовывается каждую секунду.
    private(set) var now = Date()
    /// То же время, но меняется раз в минуту (и при старте/паузе) — для строки меню, истории, боковой панели.
    private(set) var minute = Date()
    var saveFailed = false

    @ObservationIgnored let store: Store
    @ObservationIgnored let sleepGuard = SleepGuard()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastTick = Date()
    @ObservationIgnored private var lastCheckpoint = Date.distantPast
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    var calendar: Calendar { .current }

    /// `defaults: nil` — настройки только в памяти (демо, самопроверка).
    init(demo: Bool, store: Store? = nil, defaults: UserDefaults? = .standard) {
        self.demo = demo
        prefs = Preferences(defaults: demo ? nil : defaults)
        self.store = store ?? Store(url: demo ? nil : Store.defaultURL)
        if demo {
            sessions = DemoData.sessions(now: now, calendar: .current)
        } else {
            var d = self.store.load()
            Store.recover(&d)
            sessions = d.sessions
            saveFailed = !self.store.save(d)
        }
    }

    // MARK: - Запуск

    /// Таймер, слежение за сном и блокировкой; счётчик сам стартует, если так в настройках.
    func begin() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
        watchSystem()
        if demo { openStart = now.addingTimeInterval(-47 * 60) }
        else if prefs.startOnLaunch { start() }
    }

    /// Завершение приложения или выключение Mac: закрыть отрезок и записать.
    func finish() {
        if openStart != nil { closeSegment(at: Date()) }
        sleepGuard.release()
        persist()
    }

    // MARK: - Счётчик

    var running: Bool { openStart != nil }

    func start() {
        guard openStart == nil else { return }
        autoPaused = nil
        now = Date()
        minute = now
        lastTick = now
        openStart = now
        applySleepGuard()
        persist()
    }

    func pause() {
        autoPaused = nil
        guard openStart != nil else { return }
        closeSegment(at: Date())
        persist()
    }

    func toggle() { running ? pause() : start() }

    private func autoPause(_ why: AutoPause, at end: Date) {
        guard openStart != nil else { return }
        closeSegment(at: end)
        autoPaused = why
        persist()
    }

    private func autoResume(_ why: AutoPause) {
        guard autoPaused == why, openStart == nil else { return }
        start()
    }

    private func closeSegment(at end: Date) {
        guard let s = openStart else { return }
        openStart = nil
        now = Date()
        minute = now
        if end.timeIntervalSince(s) >= 1 { sessions.append(Session(start: s, end: end)) }
        applySleepGuard()
    }

    func applySleepGuard() {
        sleepGuard.set(running && !demo ? prefs.keepAwake : .off)
    }

    // MARK: - Подсчёт

    /// Отрезки с идущим (до `end`).
    func intervals(until end: Date) -> [(Date, Date)] {
        var out = sessions.map { ($0.start, $0.end) }
        if let s = openStart { out.append((s, max(s, end))) }
        return out
    }

    var intervals: [(Date, Date)] { intervals(until: now) }

    /// Вызывается каждую секунду (плашка, строка меню) — границы дня считаем один раз, дальше простая арифметика.
    func total(on day: Date, until end: Date) -> TimeInterval {
        let d0 = calendar.startOfDay(for: day)
        guard let d1 = calendar.date(byAdding: .day, value: 1, to: d0) else { return 0 }
        var sum: TimeInterval = 0
        for s in sessions where s.end > d0 && s.start < d1 {
            sum += min(s.end, d1).timeIntervalSince(max(s.start, d0))
        }
        if let s = openStart { sum += max(0, min(max(s, end), d1).timeIntervalSince(max(s, d0))) }
        return sum
    }

    /// Сегодня с точностью до секунды (перерисовка раз в секунду).
    var todayTotal: TimeInterval { total(on: now, until: now) }
    /// Сегодня с точностью до минуты (перерисовка раз в минуту).
    var todayMinuteTotal: TimeInterval { total(on: minute, until: minute) }
    var goal: TimeInterval { max(prefs.goalHours, 0.5) * 3600 }
    var fraction: Double { todayTotal / goal }
    var minuteFraction: Double { todayMinuteTotal / goal }
    var color: Color { prefs.palette.color(fraction) }
    var minuteColor: Color { prefs.palette.color(minuteFraction) }

    /// Отрезки, задевающие день (идущий — с концом «сейчас»), по времени.
    func sessions(on day: Date) -> [Session] {
        let d0 = calendar.startOfDay(for: day)
        let d1 = calendar.date(byAdding: .day, value: 1, to: d0) ?? d0
        return sessions.filter { $0.end > d0 && $0.start < d1 }.sorted { $0.start < $1.start }
    }

    /// Начало идущего отрезка, если он задевает этот день.
    func openStart(on day: Date) -> Date? {
        guard let s = openStart else { return nil }
        let d0 = calendar.startOfDay(for: day)
        let d1 = calendar.date(byAdding: .day, value: 1, to: d0) ?? d0
        return minute > d0 && s < d1 ? s : nil
    }

    /// Итоги последних `count` дней (включая сегодня и дни без работы).
    func days(_ count: Int) -> [(day: Date, seconds: TimeInterval)] {
        let totals = Days.totals(intervals(until: minute), calendar: calendar)
        return Days.last(count, until: minute, calendar: calendar).map { ($0, totals[$0] ?? 0) }
    }

    /// Самый ранний день с записями.
    var firstDay: Date? { sessions.map(\.start).min().map { calendar.startOfDay(for: $0) } }

    // MARK: - Правка истории

    func delete(_ s: Session) {
        sessions.removeAll { $0.id == s.id }
        persist()
    }

    /// Добавить отрезок вручную. Возвращает текст ошибки или nil.
    func add(start: Date, end: Date) -> String? {
        guard end > start else { return String(localized: "Конец должен быть позже начала.") }
        guard end.timeIntervalSince(start) <= 24 * 3600 else { return String(localized: "Не больше 24 часов за раз.") }
        guard end <= Date().addingTimeInterval(60) else { return String(localized: "Нельзя записать время из будущего.") }
        if intervals.contains(where: { $0.0 < end && start < $0.1 }) {
            return String(localized: "Пересекается с уже записанным временем.")
        }
        sessions.append(Session(start: start, end: end))
        persist()
        return nil
    }

    // MARK: - Сохранение

    func persist() {
        guard !demo else { return }
        lastCheckpoint = Date()
        let open = openStart.map { StoreData.Open(start: $0, lastSeen: Date()) }
        saveFailed = !store.save(StoreData(sessions: sessions, open: open))
    }

    // MARK: - Каждую секунду

    private func tick() {
        let t = Date()
        // Процесс стоял дольше полутора минут — Mac спал, а уведомление о сне не пришло (или пришло поздно).
        // Время сна не засчитываем: закрываем отрезок на последнем тике.
        if openStart != nil, t.timeIntervalSince(lastTick) > 90, !demo {
            closeSegment(at: lastTick)
            if prefs.resumeAfterWake { start() } else { autoPaused = .sleep; persist() }
        }
        lastTick = t
        now = t
        if Int(t.timeIntervalSince1970 / 60) != Int(minute.timeIntervalSince1970 / 60) { minute = t }

        if !demo && prefs.idlePause {
            let idle = Idle.seconds
            let limit = TimeInterval(prefs.idleMinutes * 60)
            if let s = openStart, idle >= limit {
                // Время бездействия не засчитывается: отрезок кончается на последнем действии.
                autoPause(.idle, at: max(s, t.addingTimeInterval(-idle)))
            } else if autoPaused == .idle, idle < 3 {
                autoResume(.idle)
            }
        }
        if openStart != nil, t.timeIntervalSince(lastCheckpoint) >= 30 { persist() }
    }

    // MARK: - Сон, блокировка, выключение

    private func watchSystem() {
        guard !demo else { return }
        let ws = NSWorkspace.shared.notificationCenter
        let dn = DistributedNotificationCenter.default()
        func on(_ c: NotificationCenter, _ name: Notification.Name, _ f: @escaping @MainActor (AppState) -> Void) {
            let o = c.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { f(self) } }
            }
            observers.append((c, o))
        }
        on(ws, NSWorkspace.willSleepNotification) { $0.autoPause(.sleep, at: Date()) }
        on(ws, NSWorkspace.didWakeNotification) { s in
            s.lastTick = Date()
            if s.prefs.resumeAfterWake { s.autoResume(.sleep) }
        }
        on(ws, NSWorkspace.willPowerOffNotification) { $0.finish() }
        on(dn, Notification.Name("com.apple.screenIsLocked")) { s in
            if s.prefs.pauseOnLock { s.autoPause(.lock, at: Date()) }
        }
        on(dn, Notification.Name("com.apple.screenIsUnlocked")) { s in
            if s.prefs.resumeAfterWake { s.autoResume(.lock) }
        }
    }
}

/// Выдуманные записи для `--demo` (скриншоты, лендинг): ничего не читается и не пишется.
enum DemoData {
    static func sessions(now: Date, calendar: Calendar) -> [Session] {
        var out: [Session] = []
        var rng = SystemRandomNumberGenerator()
        let today = calendar.startOfDay(for: now)
        for back in 1...75 {
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { continue }
            let weekend = calendar.isDateInWeekend(day)
            if weekend && Int.random(in: 0..<4, using: &rng) > 0 { continue }
            var t = day.addingTimeInterval(TimeInterval(Int.random(in: 8 * 60...10 * 60, using: &rng) * 60))
            let target = weekend ? Double.random(in: 1...3, using: &rng) : Double.random(in: 4.5...10, using: &rng)
            var left = target * 3600
            while left > 600 {
                let len = min(left, Double.random(in: 40...150, using: &rng) * 60)
                out.append(Session(start: t, end: t.addingTimeInterval(len)))
                left -= len
                t = t.addingTimeInterval(len + Double.random(in: 10...60, using: &rng) * 60)
            }
        }
        // Сегодня: утро уже записано, сейчас идёт отрезок (его ставит `begin()`).
        let morning = today.addingTimeInterval(9 * 3600 + 5 * 60)
        if morning.addingTimeInterval(3600 * 2.2) < now.addingTimeInterval(-50 * 60) {
            out.append(Session(start: morning, end: morning.addingTimeInterval(3600 * 2.2)))
            out.append(Session(start: morning.addingTimeInterval(3600 * 2.6), end: morning.addingTimeInterval(3600 * 4.4)))
        }
        return out.filter { $0.end < now.addingTimeInterval(-48 * 60) }
    }
}

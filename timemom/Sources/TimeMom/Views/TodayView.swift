import SwiftUI

struct TodayView: View {
    @Environment(AppState.self) private var state
    @State private var adding = false

    var body: some View {
        let p = state.prefs
        // Всё, кроме больших цифр, — с точностью до минуты: экран не перестраивается каждую секунду.
        let total = state.todayMinuteTotal
        let f = state.minuteFraction
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center, spacing: 18) {
                            VStack(alignment: .leading, spacing: 4) {
                                LiveClock()
                                Text("из \(Clock.goal(p.goalHours)) · \(f.formatted(.percent.precision(.fractionLength(0))))")
                                    .font(.title3).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Button { state.toggle() } label: {
                                Label(state.running ? String(localized: "Пауза") : String(localized: "Старт"),
                                      systemImage: state.running ? "pause.fill" : "play.fill")
                                    .font(.title3.weight(.semibold))
                                    .frame(minWidth: 120)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(state.running ? .gray : state.minuteColor)
                            .controlSize(.large)
                            .keyboardShortcut(.space, modifiers: [])
                        }
                        ProgressBar(fraction: f, palette: p.palette, height: 16)
                        ScaleBar(fraction: f, palette: p.palette, goalHours: p.goalHours)
                        HStack(spacing: 6) {
                            Circle().fill(state.running ? Color.green : .secondary).frame(width: 8, height: 8)
                            Text(statusText).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }

                HStack(spacing: 12) {
                    stat(f > 1 ? String(localized: "Сверх цели") : String(localized: "До цели"),
                         Clock.duration(abs(state.goal - total)),
                         f > 1 ? "flame" : "flag.checkered", f > 1 ? p.palette.over.color : .secondary)
                    stat(String(localized: "Начало дня"),
                         firstStart.map { $0.formatted(date: .omitted, time: .shortened) } ?? "—",
                         "sunrise", .secondary)
                    stat(String(localized: "Сон Mac"), sleepText, sleepIcon, sleepMode != .off ? .green : .secondary)
                }

                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Отрезки за сегодня").font(.headline)
                            Spacer()
                            Button("Добавить вручную…") { adding = true }.controlSize(.small)
                        }
                        SessionList(day: state.minute)
                    }
                }
            }
            .padding(20)
        }
        .sheet(isPresented: $adding) { AddSessionSheet(day: state.minute) }
    }

    private var firstStart: Date? {
        let d = state.minute
        return ([state.openStart(on: d)].compactMap { $0 } + state.sessions(on: d).map(\.start)).min()
            .map { max($0, state.calendar.startOfDay(for: d)) }
    }

    private var statusText: String {
        if let a = state.autoPaused { return a.title }
        return state.running ? String(localized: "Идёт счёт. Пробел — пауза.") : String(localized: "На паузе. Пробел — продолжить.")
    }

    private var sleepText: String {
        switch sleepMode {
        case .display: String(localized: "Экран не гаснет")
        case .system: String(localized: "Mac не уснёт")
        case .off: state.prefs.keepAwake == .off ? String(localized: "Не мешаем") : String(localized: "Как обычно")
        }
    }

    /// В демо запрет сна не ставится — показываем, что было бы.
    private var sleepMode: KeepAwake {
        state.demo ? (state.running ? state.prefs.keepAwake : .off) : state.sleepGuard.mode
    }

    private var sleepIcon: String {
        switch sleepMode {
        case .display: "sun.max"
        case .system: "cup.and.saucer"
        case .off: "moon.zzz"
        }
    }

    private func stat(_ title: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Label(title, systemImage: icon).font(.caption).foregroundStyle(color)
                Text(value).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }
}

/// Большие цифры с секундами — единственное, что в окне обновляется каждую секунду.
private struct LiveClock: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Text(verbatim: Clock.hms(state.todayTotal, seconds: true))
            .font(.system(size: 54, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(state.color)
    }
}

/// Отрезки одного дня: время, длительность, удалить.
struct SessionList: View {
    @Environment(AppState.self) private var state
    let day: Date
    @State private var toDelete: Session?

    var body: some View {
        let items = state.sessions(on: day)
        let open = state.openStart(on: day)
        VStack(spacing: 0) {
            if items.isEmpty && open == nil {
                Text("Пока ничего не записано.").foregroundStyle(.secondary).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(items) { s in
                row(s.start, s.end, running: false, session: s)
                Divider()
            }
            if let o = open { row(o, state.minute, running: true, session: nil) }
        }
        .confirmationDialog("Удалить отрезок?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            presenting: toDelete) { s in
            Button("Удалить \(Clock.duration(s.duration))", role: .destructive) { state.delete(s) }
        } message: { _ in
            Text("Это время пропадёт из истории.")
        }
    }

    private func row(_ a: Date, _ b: Date, running: Bool, session: Session?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: running ? "record.circle" : "clock")
                .foregroundStyle(running ? Color.green : .secondary)
            Text(verbatim: "\(timeText(a)) – \(running ? String(localized: "сейчас") : timeText(b))")
                .monospacedDigit()
            Spacer()
            Text(verbatim: Clock.duration(Days.overlap(a, b, day: day, calendar: state.calendar)))
                .monospacedDigit().foregroundStyle(.secondary)
            if let s = session {
                Button { toDelete = s } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
                    .help(String(localized: "Удалить отрезок"))
            } else {
                Image(systemName: "trash").hidden()
            }
        }
        .padding(.vertical, 6)
    }

    /// Время; если отрезок начался или кончился в другой день — с датой.
    private func timeText(_ d: Date) -> String {
        state.calendar.isDate(d, inSameDayAs: day)
            ? d.formatted(date: .omitted, time: .shortened)
            : d.formatted(.dateTime.day().month(.abbreviated).hour().minute())
    }
}

/// «Добавить вручную»: забыли включить счётчик — допишите отрезок.
struct AddSessionSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var start: Date
    @State private var end: Date
    @State private var error: String?

    init(day: Date) {
        let cal = Calendar.current
        let now = Date()
        let isToday = cal.isDate(day, inSameDayAs: now)
        let e = isToday ? now : cal.date(bySettingHour: 18, minute: 0, second: 0, of: day) ?? day
        _end = State(initialValue: e)
        _start = State(initialValue: e.addingTimeInterval(-3600))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Добавить отрезок").font(.title2.weight(.semibold))
            Text("Забыли включить счётчик? Укажите, когда работали, — время добавится в историю.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Form {
                DatePicker("Начало", selection: $start, in: ...Date())
                DatePicker("Конец", selection: $end, in: ...Date())
                LabeledContent("Длительность", value: end > start ? Clock.duration(end.timeIntervalSince(start)) : "—")
            }
            .formStyle(.grouped)
            if let error { Text(error).foregroundStyle(.red).font(.callout) }
            HStack {
                Spacer()
                Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Добавить") {
                    error = state.add(start: start, end: end)
                    if error == nil { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}

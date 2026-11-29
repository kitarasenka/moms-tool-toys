import AppKit
import Charts
import SwiftUI
import UniformTypeIdentifiers

struct HistoryView: View {
    @Environment(AppState.self) private var state
    @State private var range = 30
    @State private var selected: Date?
    @State private var adding: Date?

    var body: some View {
        let p = state.prefs
        let days = state.days(range)
        let worked = days.filter { $0.seconds >= 60 }
        let sum = days.reduce(0) { $0 + $1.seconds }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Picker("Период", selection: $range) {
                        Text("7 дней").tag(7)
                        Text("30 дней").tag(30)
                        Text("90 дней").tag(90)
                        Text("Год").tag(365)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 360)
                    Spacer()
                    Button("Экспорт CSV…") { export() }
                }

                HStack(spacing: 12) {
                    stat(String(localized: "Всего"), Clock.duration(sum))
                    stat(String(localized: "В среднем за рабочий день"), worked.isEmpty ? "—" : Clock.duration(sum / Double(worked.count)))
                    stat(String(localized: "Цель выполнена"), "\(worked.filter { $0.seconds >= state.goal }.count) / \(worked.count)")
                    stat(String(localized: "С переработкой"), "\(worked.filter { $0.seconds > state.goal + 59 }.count)")
                }

                Card {
                    Chart {
                        ForEach(days, id: \.day) { d in
                            BarMark(x: .value("День", d.day, unit: .day), y: .value("Часы", d.seconds / 3600))
                                .foregroundStyle(p.palette.color(d.seconds / state.goal))
                                .cornerRadius(range <= 30 ? 3 : 1)
                                .opacity(selected == nil || state.calendar.isDate(d.day, inSameDayAs: selected!) ? 1 : 0.45)
                        }
                        RuleMark(y: .value("Цель", p.goalHours))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(.secondary)
                            .annotation(position: .top, alignment: .leading) {
                                Text("цель \(Clock.goal(p.goalHours))").font(.caption2).foregroundStyle(.secondary)
                            }
                    }
                    .chartXSelection(value: $selected)
                    .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let h = v.as(Double.self) { Text(verbatim: ScaleBar.hours(h)) } } } }
                    .chartYAxisLabel(String(localized: "часы"))
                    .frame(height: 220)
                }

                Card {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("По дням").font(.headline).padding(.bottom, 6)
                        let list = days.reversed().filter { $0.seconds > 0 || state.calendar.isDateInToday($0.day) }
                        if list.isEmpty {
                            Text("За этот период ничего не записано.").foregroundStyle(.secondary).padding(.vertical, 6)
                        }
                        ForEach(list, id: \.day) { d in
                            DayRow(day: d.day, seconds: d.seconds, expanded: binding(d.day), add: { adding = d.day })
                            Divider()
                        }
                    }
                }
            }
            .padding(20)
        }
        .sheet(item: Binding(get: { adding.map(DayID.init) }, set: { adding = $0?.day })) { AddSessionSheet(day: $0.day) }
    }

    @State private var expanded: Set<Date> = []

    private func binding(_ day: Date) -> Binding<Bool> {
        Binding(get: { expanded.contains(day) || selected.map { state.calendar.isDate($0, inSameDayAs: day) } == true },
                set: { on in
                    if on { expanded.insert(day) } else { expanded.remove(day); if let s = selected, state.calendar.isDate(s, inSameDayAs: day) { selected = nil } }
                })
    }

    private func stat(_ title: String, _ value: String) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                Text(verbatim: value).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "TimeMom.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var all = state.sessions
        if let s = state.openStart(on: state.now) { all.append(Session(start: s, end: state.now)) }
        try? CSV.make(all, calendar: state.calendar).write(to: url, atomically: true, encoding: .utf8)
    }
}

private struct DayID: Identifiable {
    let day: Date
    var id: Date { day }
}

/// Строка дня: дата, полоска, итог; раскрывается в список отрезков.
struct DayRow: View {
    @Environment(AppState.self) private var state
    let day: Date
    let seconds: TimeInterval
    @Binding var expanded: Bool
    let add: () -> Void

    var body: some View {
        let p = state.prefs
        let f = seconds / state.goal
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() } } label: {
                HStack(spacing: 12) {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .foregroundStyle(.secondary).frame(width: 10)
                    Text(dayTitle).frame(width: 150, alignment: .leading).lineLimit(1)
                    ProgressBar(fraction: f, palette: p.palette, height: 8)
                    Text(verbatim: Clock.duration(seconds)).monospacedDigit()
                        .frame(width: 92, alignment: .trailing)
                        .foregroundStyle(f > 1 ? p.palette.over.color : .primary)
                }
                .contentShape(Rectangle())
                .padding(.vertical, 7)
            }
            .buttonStyle(.plain)
            if expanded {
                VStack(alignment: .leading, spacing: 4) {
                    SessionList(day: day)
                    Button("Добавить отрезок в этот день…", action: add).controlSize(.small).padding(.bottom, 6)
                }
                .padding(.leading, 22)
            }
        }
    }

    private var dayTitle: String {
        let cal = state.calendar
        if cal.isDateInToday(day) { return String(localized: "Сегодня") }
        if cal.isDateInYesterday(day) { return String(localized: "Вчера") }
        return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(L10n.locale))
    }
}

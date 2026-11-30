import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var state = state
        let sel = Binding<Page?>(get: { state.section }, set: { if let v = $0 { state.section = v } })

        NavigationSplitView {
            List(selection: sel) {
                ForEach(Page.allCases) { s in
                    Label(s.title, systemImage: s.icon).tag(s)
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
            .safeAreaInset(edge: .bottom) { StatusCard().padding(10) }
        } detail: {
            Group {
                switch state.section {
                case .today: TodayView()
                case .history: HistoryView()
                case .settings: SettingsView()
                }
            }
            .fillAvailable()
            .navigationTitle(state.section.title)
        }
        .onAppear {
            let open = openWindow
            AppDelegate.openMain = { open(id: "main") }
        }
    }
}

/// Внизу боковой панели: сегодняшнее время и полоска.
struct StatusCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let p = state.prefs
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: state.running ? "timer" : "pause.circle")
                    .font(.system(size: 20)).foregroundStyle(state.running ? state.minuteColor : .secondary)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: Clock.hms(state.todayMinuteTotal, seconds: false))
                        .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                    Text("из \(Clock.goal(p.goalHours))").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button { state.toggle() } label: { Image(systemName: state.running ? "pause.fill" : "play.fill") }
                    .buttonStyle(.borderless)
                    .help(state.running ? String(localized: "Пауза") : String(localized: "Продолжить"))
            }
            ProgressBar(fraction: state.minuteFraction, palette: p.palette, height: 6)
            if state.demo {
                Label("Демо: выдуманные данные", systemImage: "theatermasks").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(.background.secondary.opacity(0.7), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

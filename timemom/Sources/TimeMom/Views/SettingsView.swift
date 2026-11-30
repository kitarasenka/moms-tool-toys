import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var state
    @State private var loginOn = LoginItem.enabled
    @State private var loginMessage: String?

    var body: some View {
        @Bindable var p = state.prefs
        Form {
            Section("Рабочий день") {
                LabeledContent("Цель на день") {
                    HStack {
                        Text(verbatim: Clock.goal(p.goalHours)).monospacedDigit().frame(minWidth: 80, alignment: .trailing)
                        Stepper("", value: $p.goalHours, in: 0.5...16, step: 0.25).labelsHidden()
                    }
                }
                HStack(spacing: 6) {
                    ForEach([4.0, 6, 7, 8, 9, 10], id: \.self) { h in
                        Button(Clock.goal(h)) { p.goalHours = h }
                            .buttonStyle(.bordered).controlSize(.small)
                            .tint(p.goalHours == h ? Brand.blue : nil)
                    }
                }
                Text("Полоска заполняется к этой цели: чем ближе, тем «зеленее». Всё, что сверх неё за сутки, — цвет переработки.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Цвета полоски") {
                ProgressPreview(palette: p.palette, goalHours: p.goalHours)
                ForEach(0..<p.palette.stops.count, id: \.self) { i in
                    ColorPicker(Palette.stopTitles[i], selection: Binding(
                        get: { p.palette.stops[i].color },
                        set: { p.palette.stops[i] = RGB($0) }), supportsOpacity: false)
                }
                ColorPicker("Сверх цели", selection: Binding(
                    get: { p.palette.over.color }, set: { p.palette.over = RGB($0) }), supportsOpacity: false)
                HStack {
                    Spacer()
                    Button("Вернуть стандартные") { p.palette = .standard }
                        .disabled(p.palette == .standard)
                }
            }

            Section("Сон Mac") {
                Picker("Пока идёт счётчик", selection: Binding(get: { p.keepAwake }, set: {
                    p.keepAwake = $0
                    state.applySleepGuard()
                })) {
                    ForEach(KeepAwake.allCases) { Text($0.title).tag($0) }
                }
                Text(p.keepAwake.note).font(.caption).foregroundStyle(.secondary)
                Text("На паузе TimeMom ничего не держит — Mac засыпает как обычно.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Пауза сама") {
                Toggle("Пауза, когда экран заблокирован", isOn: $p.pauseOnLock)
                Toggle("Продолжать после сна и разблокировки", isOn: $p.resumeAfterWake)
                Toggle("Пауза, если вас нет за Mac", isOn: $p.idlePause)
                if p.idlePause {
                    Stepper(value: $p.idleMinutes, in: 1...120, step: p.idleMinutes < 10 ? 1 : 5) {
                        Text("Без мыши и клавиатуры \(p.idleMinutes) мин")
                    }
                    Text("Время бездействия не засчитывается. Тронете мышь или клавиатуру — счётчик продолжит сам.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section("Плашка поверх окон") {
                Toggle("Показывать плашку", isOn: $p.showOverlay)
                Toggle("Показывать и на паузе", isOn: $p.overlayWhenPaused).disabled(!p.showOverlay)
                Picker("Вид", selection: $p.overlayStyle) {
                    ForEach(OverlayStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if p.overlayStyle == .ring {
                    Text("Маленькое кольцо заполняется к цели. Наведите курсор — развернётся в плашку, уберёте — снова кольцо.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Picker("Размер", selection: $p.overlaySize) {
                    ForEach(OverlaySize.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Секунды", isOn: $p.overlaySeconds)
                LabeledContent("Прозрачность") {
                    Slider(value: $p.overlayOpacity, in: 0.3...1).frame(maxWidth: 220)
                }
                HStack {
                    Text("Перетаскивайте плашку мышью; двойной щелчок открывает окно, правый — меню.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Вернуть в угол") { AppDelegate.overlay?.resetPosition() }
                }
            }

            Section("Запуск") {
                Toggle("Запускать при входе в систему", isOn: Binding(get: { loginOn }, set: { on in
                    loginMessage = LoginItem.set(on)
                    loginOn = LoginItem.enabled
                }))
                .disabled(state.demo)
                LabeledContent("Автозапуск", value: LoginItem.statusText)
                if let m = loginMessage { Text(m).font(.caption).foregroundStyle(.orange) }
                Toggle("Сразу включать счётчик при запуске", isOn: $p.startOnLaunch)
                Toggle("Время в строке меню", isOn: $p.menuBarTime)
                Toggle("Показывать значок в Dock", isOn: Binding(get: { p.showInDock }, set: { state.setShowInDock($0) }))
                if !p.showInDock {
                    Text("TimeMom живёт в строке меню и на плашке — окно открывается оттуда или повторным запуском.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            if !state.demo {
                Section("Данные") {
                    LabeledContent("Записи хранятся") {
                        HStack {
                            Text(verbatim: "~/Library/Application Support/TimeMom").foregroundStyle(.secondary).textSelection(.enabled)
                            Button("Показать") { NSWorkspace.shared.activateFileViewerSelecting([state.store.url ?? Store.defaultURL]) }
                        }
                    }
                    if state.saveFailed {
                        Text("Не получилось сохранить записи — проверьте место на диске.").font(.caption).foregroundStyle(.red)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginOn = LoginItem.enabled
        }
    }
}

/// Предпросмотр: полоска при 0, 25, 50, 75, 100 % цели и сверх неё.
struct ProgressPreview: View {
    let palette: Palette
    let goalHours: Double

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            ForEach([0.06, 0.25, 0.5, 0.75, 1.0, 1.2], id: \.self) { f in
                VStack(spacing: 4) {
                    ProgressBar(fraction: f, palette: palette, height: 8)
                    Text(verbatim: Clock.hms(f * goalHours * 3600, seconds: false))
                        .font(.caption2.monospacedDigit()).foregroundStyle(f > 1 ? palette.over.color : .secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

extension AppState {
    func setShowInDock(_ on: Bool) {
        prefs.showInDock = on
        AppDelegate.applyDockPolicy(on)
        DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
    }
}

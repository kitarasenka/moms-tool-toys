import AppKit
import SwiftUI

@main
enum Main {
    static func main() {
        // `TimeMom --selftest` — цвета, деление по дням, файл записей во временной папке.
        if CommandLine.arguments.contains("--selftest") { SelfTest.run(); return }
        TimeMomApp.main()
    }
}

struct TimeMomApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var state: AppState

    init() {
        // `--demo` — выдуманные записи, ничего не читается и не пишется, сон Mac не трогается.
        let s = AppState(demo: CommandLine.arguments.contains("--demo"))
        _state = State(initialValue: s)
        AppDelegate.state = s
    }

    var body: some Scene {
        Window("TimeMom", id: "main") {
            ContentView()
                .environment(state)
                .environment(\.locale, L10n.locale)
                .environment(\.layoutDirection, L10n.layoutDirection)
                .frame(minWidth: 820, minHeight: 560)
                .task { LaunchOptions.apply(to: state) }
        }
        .defaultSize(width: 980, height: 720)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Настройки…") { state.section = .settings }.keyboardShortcut(",")
            }
            CommandGroup(after: .sidebar) {
                ForEach(Array(Page.allCases.enumerated()), id: \.element) { i, s in
                    Button(s.title) { state.section = s }
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                }
                Divider()
            }
            CommandMenu("Счётчик") {
                Button(state.running ? String(localized: "Пауза") : String(localized: "Старт")) { state.toggle() }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                Toggle("Плашка поверх окон", isOn: Binding(get: { state.prefs.showOverlay }, set: { state.prefs.showOverlay = $0 }))
            }
        }

        // Строка меню: время за сегодня. Окно можно закрыть — TimeMom продолжит считать.
        MenuBarExtra {
            MenuBarContent(state: state)
                .environment(\.locale, L10n.locale)
                .environment(\.layoutDirection, L10n.layoutDirection)
        } label: {
            MenuBarLabel(state: state)
        }
    }
}

struct MenuBarLabel: View {
    let state: AppState

    var body: some View {
        // Метка строки меню — картинка и текст; цвет SwiftUI здесь не красит, поэтому состояние — значком.
        HStack(spacing: 3) {
            Image(systemName: state.running ? (state.minuteFraction > 1 ? "flame" : "timer") : "pause.circle")
            if state.prefs.menuBarTime {
                Text(verbatim: Clock.hms(state.todayMinuteTotal, seconds: false)).monospacedDigit()
            }
        }
    }
}

struct MenuBarContent: View {
    let state: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let p = state.prefs
        Text("Сегодня \(Clock.hms(state.todayMinuteTotal, seconds: false)) из \(Clock.goal(p.goalHours))")
        if let a = state.autoPaused { Text(a.title) }
        Divider()
        Button(state.running ? String(localized: "Пауза") : String(localized: "Старт")) { state.toggle() }
        Toggle("Плашка поверх окон", isOn: Binding(get: { p.showOverlay }, set: { p.showOverlay = $0 }))
        Divider()
        Button("Открыть TimeMom") { open(.today) }
        Button("История…") { open(.history) }
        Button("Настройки…") { open(.settings) }
        Divider()
        Button("Завершить TimeMom") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// Без значка в Dock окно открывается только отсюда — поэтому сразу активируем TimeMom.
    private func open(_ s: Page) {
        state.section = s
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static var state: AppState?
    static var overlay: OverlayController?
    /// Действие SwiftUI `openWindow(id: "main")`, запомненное окном при первом показе.
    static var openMain: (() -> Void)?
    /// Запуск при входе в систему: окно не показываем — только плашка и строка меню.
    private var quiet = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        quiet = LoginItem.launchedAtLogin() || CommandLine.arguments.contains("--background")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let state = Self.state else { return }
        Self.applyDockPolicy(state.prefs.showInDock)
        // Автозапуск — главное в TimeMom, поэтому включаем его сами при первом запуске (выключается в настройках).
        // Только для установленной копии: сборка из build/ не должна попасть в объекты входа вместо неё.
        if !state.demo && !state.prefs.loginItemOffered && Self.installed {
            state.prefs.loginItemOffered = true
            if LoginItem.status == .notRegistered { LoginItem.set(true) }
        }
        let overlay = OverlayController(state: state)
        overlay.openMain = { Self.showMain() }
        Self.overlay = overlay
        state.begin()
        if quiet {
            DispatchQueue.main.async { Self.mainWindow?.close() }
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { Self.state?.finish() }
    }

    /// Окно закрыто — TimeMom остаётся в строке меню и продолжает считать.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Щелчок по значку в Dock или повторный запуск из лаунчера при закрытом окне — показать окно.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { Self.showMain() }
        return true
    }

    /// Приложение лежит в /Applications или ~/Applications.
    static var installed: Bool {
        let path = Bundle.main.bundleURL.deletingLastPathComponent().path
        return path == "/Applications" || path == NSHomeDirectory() + "/Applications"
    }

    static func showMain() {
        if let w = mainWindow { w.makeKeyAndOrderFront(nil) } else { openMain?() }
        NSApp.activate(ignoringOtherApps: true)
    }

    static var mainWindow: NSWindow? {
        NSApp.windows.first { !($0 is NSPanel) && $0.styleMask.contains(.titled) && $0.identifier?.rawValue == "main" }
            ?? NSApp.windows.first { !($0 is NSPanel) && $0.styleMask.contains(.titled) && $0.isVisible }
    }

    static func applyDockPolicy(_ showInDock: Bool) {
        NSApp.setActivationPolicy(showInDock ? .regular : .accessory)
    }
}

/// `open TimeMom.app --args --demo --section history` (today|history|settings); `--background` — без окна;
/// `--close-window` — закрыть окно; `--snapshot <файл.png>` — нарисовать окно в PNG и выйти.
enum LaunchOptions {
    @MainActor static func apply(to state: AppState) {
        let args = CommandLine.arguments
        func value(_ flag: String) -> String? {
            guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        if let s = value("--section").flatMap(Page.init(rawValue:)) { state.section = s }
        if args.contains("--close-window") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { AppDelegate.mainWindow?.close() }
        }
        if let path = value("--snapshot") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if let w = AppDelegate.mainWindow, let v = w.contentView?.superview ?? w.contentView,
                   let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                }
                exit(0)
            }
        }
    }
}

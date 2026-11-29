import AppKit
import CoreGraphics
import IOKit.pwr_mgt
import ServiceManagement

/// Не даёт Mac уснуть, пока идёт счётчик, — тем же способом, что и видеоплеер («картинка в картинке»):
/// утверждение IOPM. Снимается при паузе, сне, блокировке и завершении (macOS снимает его и сама, если процесс умер).
/// Посмотреть: `pmset -g assertions` → TimeMom.
final class SleepGuard {
    private var assertion: IOPMAssertionID = 0
    private(set) var mode: KeepAwake = .off

    var active: Bool { mode != .off }

    func set(_ want: KeepAwake) {
        guard want != mode else { return }
        release()
        guard want != .off else { return }
        // Константы kIOPMAssertionTypePrevent… — макросы CFSTR, в Swift их нет; значения те же.
        let type = want == .display ? "PreventUserIdleDisplaySleep" : "PreventUserIdleSystemSleep"
        var id: IOPMAssertionID = 0
        let r = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                            "TimeMom: work timer is running" as CFString, &id)
        if r == kIOReturnSuccess { assertion = id; mode = want }
    }

    func release() {
        if mode != .off { IOPMAssertionRelease(assertion) }
        assertion = 0
        mode = .off
    }
}

enum Idle {
    /// Секунд с последнего движения мыши, нажатия клавиши или касания трекпада. Разрешений не требует.
    static var seconds: TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
}

/// Автозапуск через `SMAppService.mainApp`.
enum LoginItem {
    static var status: SMAppService.Status { SMAppService.mainApp.status }
    static var enabled: Bool { status == .enabled }

    static var statusText: String {
        switch status {
        case .enabled: String(localized: "Включён")
        case .requiresApproval: String(localized: "Ждёт разрешения в «Объектах входа»")
        case .notFound: String(localized: "Недоступен (запустите TimeMom из .app)")
        case .notRegistered: String(localized: "Выключен")
        @unknown default: String(localized: "Неизвестно")
        }
    }

    /// Возвращает текст ошибки или nil.
    @discardableResult
    static func set(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if on && status == .requiresApproval {
                return String(localized: "Разрешите TimeMom в «Системные настройки → Основные → Объекты входа».")
            }
            return nil
        } catch {
            return String(localized: "Не получилось: \(error.localizedDescription)")
        }
    }

    /// Запущены ли мы как объект входа (тогда окно не открываем — только плашка и строка меню).
    /// Вызывать из `applicationWillFinishLaunching`, пока событие запуска ещё текущее.
    static func launchedAtLogin() -> Bool {
        guard let e = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return e.eventID == kAEOpenApplication
            && e.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}

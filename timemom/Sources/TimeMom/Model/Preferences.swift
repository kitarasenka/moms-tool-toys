import AppKit
import Observation
import SwiftUI

/// Цвет в sRGB — чтобы хранить в настройках и плавно смешивать.
struct RGB: Codable, Hashable {
    var r: Double, g: Double, b: Double

    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    init(_ color: Color) {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .gray
        self.init(Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }

    func mix(_ o: RGB, _ t: Double) -> RGB { RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t) }
}

/// Цвета полоски: от бордового (0 %) через красный, оранжевый и жёлтый к тёмно-зелёному (100 % цели),
/// дальше — «переработка» (фиолетовый). Точки делят путь до цели поровну: 0, 25, 50, 75, 100 %.
struct Palette: Codable, Equatable {
    var stops: [RGB]
    var over: RGB

    static let standard = Palette(stops: [
        RGB(0.48, 0.06, 0.15),  // бордовый
        RGB(0.88, 0.17, 0.13),  // красный
        RGB(0.97, 0.50, 0.12),  // оранжевый
        RGB(0.96, 0.78, 0.18),  // жёлтый
        RGB(0.10, 0.50, 0.24),  // тёмно-зелёный
    ], over: RGB(0.56, 0.27, 0.86)) // фиолетовый

    static var stopTitles: [String] {
        [String(localized: "Начало дня"), "25 %", "50 %", "75 %", String(localized: "Цель")]
    }

    /// Цвет для доли цели: 0…1 — по точкам, больше 1 — цвет переработки.
    func rgb(_ fraction: Double) -> RGB {
        guard fraction <= 1 else { return over }
        guard stops.count > 1 else { return stops.first ?? over }
        if fraction >= 1 { return stops[stops.count - 1] }
        let x = max(0, fraction) * Double(stops.count - 1)
        let i = min(Int(x), stops.count - 2)
        return stops[i].mix(stops[i + 1], x - Double(i))
    }

    func color(_ fraction: Double) -> Color { rgb(fraction).color }

    /// Градиент всей шкалы до цели (для полоски-шкалы и предпросмотра).
    var gradient: Gradient { Gradient(colors: stops.map(\.color)) }
}

/// Как не давать Mac уснуть, пока идёт счётчик.
enum KeepAwake: String, CaseIterable, Identifiable {
    case display  // экран не гаснет — как при просмотре видео
    case system   // экран может погаснуть, но Mac не уснёт
    case off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .display: String(localized: "Экран не гаснет")
        case .system: String(localized: "Экран гаснет, Mac не спит")
        case .off: String(localized: "Не мешать сну")
        }
    }

    var note: String {
        switch self {
        case .display: String(localized: "Как при просмотре видео «картинка в картинке»: пока идёт счётчик, экран не гаснет и Mac не засыпает.")
        case .system: String(localized: "Экран гаснет по расписанию, но Mac не засыпает: музыка, загрузки и звонки не прерываются.")
        case .off: String(localized: "TimeMom только считает время — Mac засыпает как обычно.")
        }
    }
}

/// Вид плашки: полная или минимальное кольцо, которое разворачивается в плашку под курсором.
enum OverlayStyle: String, CaseIterable, Identifiable {
    case plaque, ring

    var id: String { rawValue }

    var title: String {
        switch self {
        case .plaque: String(localized: "Плашка")
        case .ring: String(localized: "Кольцо")
        }
    }
}

enum OverlaySize: String, CaseIterable, Identifiable {
    case small, medium, large

    var id: String { rawValue }
    var scale: CGFloat { switch self { case .small: 0.85; case .medium: 1; case .large: 1.3 } }

    var title: String {
        switch self {
        case .small: String(localized: "Маленькая")
        case .medium: String(localized: "Средняя")
        case .large: String(localized: "Большая")
        }
    }
}

/// Настройки в UserDefaults. В демо-режиме (`defaults == nil`) ничего не сохраняется.
@Observable
final class Preferences {
    @ObservationIgnored private let defaults: UserDefaults?

    /// Рабочий день, часов.
    var goalHours: Double { didSet { defaults?.set(goalHours, forKey: "goalHours") } }
    var palette: Palette { didSet { defaults?.set(try? JSONEncoder().encode(palette), forKey: "palette") } }
    var keepAwake: KeepAwake { didSet { defaults?.set(keepAwake.rawValue, forKey: "keepAwake") } }
    /// Экран заблокирован — пауза, разблокирован — продолжить.
    var pauseOnLock: Bool { didSet { defaults?.set(pauseOnLock, forKey: "pauseOnLock") } }
    /// Mac проснулся — продолжить, если перед сном счётчик шёл.
    var resumeAfterWake: Bool { didSet { defaults?.set(resumeAfterWake, forKey: "resumeAfterWake") } }
    /// Никто не трогал мышь и клавиатуру `idleMinutes` минут — пауза (это время не засчитывается).
    var idlePause: Bool { didSet { defaults?.set(idlePause, forKey: "idlePause") } }
    var idleMinutes: Int { didSet { defaults?.set(idleMinutes, forKey: "idleMinutes") } }
    var showOverlay: Bool { didSet { defaults?.set(showOverlay, forKey: "showOverlay") } }
    var overlayWhenPaused: Bool { didSet { defaults?.set(overlayWhenPaused, forKey: "overlayWhenPaused") } }
    var overlayStyle: OverlayStyle { didSet { defaults?.set(overlayStyle.rawValue, forKey: "overlayStyle") } }
    var overlaySize: OverlaySize { didSet { defaults?.set(overlaySize.rawValue, forKey: "overlaySize") } }
    var overlaySeconds: Bool { didSet { defaults?.set(overlaySeconds, forKey: "overlaySeconds") } }
    var overlayOpacity: Double { didSet { defaults?.set(overlayOpacity, forKey: "overlayOpacity") } }
    /// Левый верхний угол плашки на экране; nil — в правом верхнем углу главного экрана.
    var overlayTopLeft: CGPoint? {
        didSet {
            if let p = overlayTopLeft { defaults?.set([p.x, p.y], forKey: "overlayTopLeft") }
            else { defaults?.removeObject(forKey: "overlayTopLeft") }
        }
    }
    /// При запуске TimeMom (в том числе при входе в систему) сразу пустить счётчик.
    var startOnLaunch: Bool { didSet { defaults?.set(startOnLaunch, forKey: "startOnLaunch") } }
    var showInDock: Bool { didSet { defaults?.set(showInDock, forKey: "showInDock") } }
    /// Время рядом со значком в строке меню.
    var menuBarTime: Bool { didSet { defaults?.set(menuBarTime, forKey: "menuBarTime") } }
    /// Автозапуск включается сам при первом запуске — один раз, дальше решает человек.
    var loginItemOffered: Bool { didSet { defaults?.set(loginItemOffered, forKey: "loginItemOffered") } }

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        let d = defaults
        func bool(_ k: String, _ def: Bool) -> Bool { (d?.object(forKey: k) as? Bool) ?? def }
        goalHours = (d?.object(forKey: "goalHours") as? Double).map { min(max($0, 0.5), 16) } ?? 8
        palette = d?.data(forKey: "palette").flatMap { try? JSONDecoder().decode(Palette.self, from: $0) }
            .flatMap { $0.stops.count == 5 ? $0 : nil } ?? .standard
        keepAwake = d?.string(forKey: "keepAwake").flatMap(KeepAwake.init(rawValue:)) ?? .display
        pauseOnLock = bool("pauseOnLock", true)
        resumeAfterWake = bool("resumeAfterWake", true)
        idlePause = bool("idlePause", false)
        idleMinutes = (d?.object(forKey: "idleMinutes") as? Int).map { min(max($0, 1), 120) } ?? 15
        showOverlay = bool("showOverlay", true)
        overlayWhenPaused = bool("overlayWhenPaused", true)
        overlayStyle = d?.string(forKey: "overlayStyle").flatMap(OverlayStyle.init(rawValue:)) ?? .plaque
        overlaySize = d?.string(forKey: "overlaySize").flatMap(OverlaySize.init(rawValue:)) ?? .medium
        overlaySeconds = bool("overlaySeconds", true)
        overlayOpacity = (d?.object(forKey: "overlayOpacity") as? Double).map { min(max($0, 0.3), 1) } ?? 0.92
        overlayTopLeft = (d?.array(forKey: "overlayTopLeft") as? [Double]).flatMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        startOnLaunch = bool("startOnLaunch", true)
        showInDock = bool("showInDock", false)
        menuBarTime = bool("menuBarTime", true)
        loginItemOffered = bool("loginItemOffered", false)
    }
}

import AppKit
import SwiftUI

/// Плашка-счётчик поверх всех окон, на всех рабочих столах и поверх полноэкранных приложений —
/// как окно «картинка в картинке». Фокус не забирает; перетаскивается мышью, двойной щелчок открывает окно.
@MainActor
final class OverlayController {
    private let state: AppState
    private let panel: NSPanel
    private let host: FirstClickHostingView<AnyView>
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    var openMain: () -> Void = {}

    init(state: AppState) {
        self.state = state
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 60),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        host = FirstClickHostingView(rootView: AnyView(EmptyView()))
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = host
        host.rootView = AnyView(OverlayView(state: state, drag: { [weak self] in self?.drag($0) },
                                            open: { [weak self] in self?.openMain() }))
        observe()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
    }

    /// Показать/спрятать и подогнать размер — при каждом изменении нужных настроек.
    /// В отслеживании только чтение настроек: размер плашки считается снаружи, иначе каждая секунда
    /// счётчика (он тоже читается при отрисовке) перезапускала бы подгонку.
    private func observe() {
        let visible = withObservationTracking {
            let p = state.prefs
            _ = (p.overlaySize, p.overlaySeconds, p.overlayOpacity)
            return p.showOverlay && (state.running || p.overlayWhenPaused)
        } onChange: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.observe() } }
        }
        update(visible: visible)
    }

    private func update(visible: Bool) {
        panel.alphaValue = state.prefs.overlayOpacity
        guard visible else { panel.orderOut(nil); return }
        let size = host.fittingSize
        if panel.frame.size != size || !panel.isVisible {
            panel.setContentSize(size)
            place()
        }
        panel.orderFrontRegardless()
    }

    /// Поставить по сохранённому левому верхнему углу; нет его или он за краем экранов — в правый верхний угол.
    func place() {
        let size = panel.frame.size
        if let tl = state.prefs.overlayTopLeft {
            let r = NSRect(x: tl.x, y: tl.y - size.height, width: size.width, height: size.height)
            if let s = NSScreen.screens.first(where: { $0.visibleFrame.intersects(r.insetBy(dx: 20, dy: 10)) }) {
                panel.setFrameOrigin(clamp(r.origin, size: size, in: s.visibleFrame))
                return
            }
        }
        let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        panel.setFrameOrigin(NSPoint(x: vf.maxX - size.width - 16, y: vf.maxY - size.height - 16))
    }

    func resetPosition() {
        state.prefs.overlayTopLeft = nil
        place()
    }

    private func clamp(_ o: NSPoint, size: NSSize, in vf: NSRect) -> NSPoint {
        NSPoint(x: min(max(o.x, vf.minX), vf.maxX - size.width), y: min(max(o.y, vf.minY), vf.maxY - size.height))
    }

    /// Перетаскивание: true — тянут, false — отпустили (тогда запоминаем место).
    private func drag(_ moving: Bool) {
        let mouse = NSEvent.mouseLocation
        if moving {
            if dragStart == nil { dragStart = (mouse, panel.frame.origin) }
            guard let d = dragStart else { return }
            panel.setFrameOrigin(NSPoint(x: d.origin.x + mouse.x - d.mouse.x, y: d.origin.y + mouse.y - d.mouse.y))
        } else {
            dragStart = nil
            let f = panel.frame
            if let s = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: f.midX, y: f.midY)) }) ?? NSScreen.main {
                panel.setFrameOrigin(clamp(f.origin, size: f.size, in: s.visibleFrame))
            }
            state.prefs.overlayTopLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
        }
    }
}

/// Кнопки на плашке срабатывают с первого щелчка, даже если TimeMom не активно.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct OverlayView: View {
    let state: AppState
    let drag: (Bool) -> Void
    let open: () -> Void
    @State private var hover = false

    var body: some View {
        let p = state.prefs
        let k = p.overlaySize.scale
        let f = state.fraction
        HStack(spacing: 9 * k) {
            Button { state.toggle() } label: {
                Image(systemName: state.running ? "pause.fill" : "play.fill")
                    .font(.system(size: 11 * k, weight: .bold))
                    .frame(width: 24 * k, height: 24 * k)
                    .background(Circle().fill(.white.opacity(hover ? 0.28 : 0.16)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(state.running ? String(localized: "Пауза") : String(localized: "Продолжить"))

            VStack(alignment: .leading, spacing: 5 * k) {
                HStack(alignment: .firstTextBaseline, spacing: 6 * k) {
                    // Ширина по самому длинному значению — плашка не прыгает, когда меняются цифры.
                    ZStack(alignment: .leading) {
                        Text(verbatim: p.overlaySeconds ? "00:00:00" : "00:00").hidden()
                        Text(Clock.hms(state.todayTotal, seconds: p.overlaySeconds))
                    }
                    .font(.system(size: 18 * k, weight: .semibold, design: .rounded).monospacedDigit())
                    Spacer(minLength: 0)
                    Text(f.formatted(.percent.precision(.fractionLength(0)).locale(L10n.locale)))
                        .font(.system(size: 10 * k, weight: .semibold).monospacedDigit())
                        .foregroundStyle(f > 1 ? p.palette.over.color.mix(.white) : .white.opacity(0.7))
                }
                ProgressBar(fraction: f, palette: p.palette, height: 5 * k, track: .white.opacity(0.16))
            }
            .frame(width: (p.overlaySeconds ? 118 : 96) * k)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10 * k)
        .padding(.vertical, 8 * k)
        .background(RoundedRectangle(cornerRadius: 13 * k, style: .continuous).fill(Color(white: 0.09).opacity(0.86)))
        .overlay(RoundedRectangle(cornerRadius: 13 * k, style: .continuous)
            .strokeBorder(state.running ? state.color.opacity(0.75) : .white.opacity(0.18), lineWidth: 1.2))
        .saturation(state.running ? 1 : 0.35)
        .contentShape(RoundedRectangle(cornerRadius: 13 * k, style: .continuous))
        .onHover { hover = $0 }
        .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { _ in drag(true) }
            .onEnded { _ in drag(false) })
        .onTapGesture(count: 2) { open() }
        .contextMenu {
            Button(state.running ? String(localized: "Пауза") : String(localized: "Продолжить")) { state.toggle() }
            Button("Открыть TimeMom") { open() }
            Divider()
            Button("Спрятать плашку") { state.prefs.showOverlay = false }
        }
        .help(helpText)
        .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        .padding(8)  // место для тени
        .fixedSize()
        .environment(\.locale, L10n.locale)
        .environment(\.layoutDirection, L10n.layoutDirection)
    }

    private var helpText: String {
        let goal = Clock.goal(state.prefs.goalHours)
        if let a = state.autoPaused { return a.title }
        return state.running
            ? String(localized: "Сегодня \(Clock.duration(state.todayTotal)) из \(goal). Двойной щелчок — открыть TimeMom.")
            : String(localized: "На паузе. Сегодня \(Clock.duration(state.todayTotal)) из \(goal).")
    }
}

extension Color {
    func mix(_ other: Color, _ t: Double = 0.45) -> Color { RGB(self).mix(RGB(other), t).color }
}

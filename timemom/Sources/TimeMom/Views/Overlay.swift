import AppKit
import Observation
import SwiftUI

/// Курсор над плашкой: тогда она непрозрачная, а «кольцо» разворачивается в полную плашку.
@Observable @MainActor
final class OverlayUI {
    var hovering = false
}

/// Плашка-счётчик поверх всех окон, на всех рабочих столах и поверх полноэкранных приложений —
/// как окно «картинка в картинке». Фокус не забирает; перетаскивается мышью, двойной щелчок открывает окно.
@MainActor
final class OverlayController {
    private let state: AppState
    private let panel: NSPanel
    private let host: FirstClickHostingView<AnyView>
    private let ui = OverlayUI()
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    /// Где плашка стояла после нашей последней подгонки. NSHostingView сам подгоняет окно под содержимое
    /// (от левого нижнего угла), поэтому угол для разворота «кольца» берём отсюда, а не из текущего кадра.
    private var shown: NSRect?
    /// Номер последнего «курсор ушёл» — уход проверяем с задержкой, а новый заход её отменяет.
    private var exitTicket = 0
    var openMain: () -> Void = {}

    init(state: AppState) {
        self.state = state
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 60),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        host = FirstClickHostingView(rootView: AnyView(EmptyView()))
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // Тень рисует WindowServer по форме плашки — дешевле, чем размытие SwiftUI при каждой перерисовке.
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = host
        host.rootView = AnyView(OverlayView(state: state, ui: ui, drag: { [weak self] in self?.drag($0) },
                                            open: { [weak self] in self?.openMain() }))
        host.onHover = { [weak self] in self?.hover($0) }
        observe()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
    }

    /// Показать/спрятать и подогнать размер — при каждом изменении нужных настроек и наведении курсора.
    /// В отслеживании только чтение настроек: размер плашки считается снаружи, иначе каждая секунда
    /// счётчика (он тоже читается при отрисовке) перезапускала бы подгонку.
    private func observe() {
        let visible = withObservationTracking {
            let p = state.prefs
            _ = (p.overlaySize, p.overlaySeconds, p.overlayOpacity, p.overlayStyle, ui.hovering)
            return p.showOverlay && (state.running || p.overlayWhenPaused)
        } onChange: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.observe() } }
        }
        update(visible: visible)
    }

    private func update(visible: Bool) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = ui.hovering ? 0.15 : 0.3
            panel.animator().alphaValue = alpha
        }
        guard visible else { panel.orderOut(nil); shown = nil; return }
        let size = host.fittingSize
        if !panel.isVisible || shown == nil {
            panel.setContentSize(size)
            place()
        } else if let r = shown, r.size != size {
            resize(from: r, to: size)
        }
        panel.orderFrontRegardless()
    }

    /// Прозрачность из настроек; под курсором плашка непрозрачная — чтобы её было хорошо видно.
    private var alpha: Double { ui.hovering ? 1 : state.prefs.overlayOpacity }

    /// Вошёл — сразу. Ушёл — через мгновение и только если курсор правда снаружи: при развороте кольца
    /// окно меняет размер, и AppKit может прислать ложный «ушёл».
    private func hover(_ inside: Bool) {
        exitTicket += 1
        if inside {
            if !ui.hovering { ui.hovering = true }
            return
        }
        let ticket = exitTicket
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, ticket == self.exitTicket, self.dragStart == nil,
                      !self.panel.frame.contains(NSEvent.mouseLocation) else { return }
                self.ui.hovering = false
            }
        }
    }

    /// Новый размер, не сдвигая угол, ближайший к краю экрана: кольцо в правом верхнем углу разворачивается
    /// влево и вниз, в левом нижнем — вправо и вверх. Так кольцо остаётся под курсором.
    private func resize(from r: NSRect, to size: NSSize) {
        let vf = (NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: r.midX, y: r.midY)) }) ?? NSScreen.main)?
            .overlayArea ?? r
        let x = r.midX > vf.midX ? r.maxX - size.width : r.minX
        let y = r.midY > vf.midY ? r.maxY - size.height : r.minY
        setFrame(NSRect(origin: clamp(NSPoint(x: x, y: y), size: size, in: vf), size: size))
        state.prefs.overlayTopLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
    }

    private func setFrame(_ r: NSRect) {
        panel.setFrame(r, display: true)
        shown = panel.frame
    }

    /// Поставить по сохранённому левому верхнему углу; нет его или он за краем экранов — в правый верхний угол.
    func place() {
        let size = panel.frame.size
        if let tl = state.prefs.overlayTopLeft {
            let r = NSRect(x: tl.x, y: tl.y - size.height, width: size.width, height: size.height)
            if let s = NSScreen.screens.first(where: { $0.overlayArea.intersects(r.insetBy(dx: 20, dy: 10)) }) {
                setFrame(NSRect(origin: clamp(r.origin, size: size, in: s.overlayArea), size: size))
                return
            }
        }
        let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        setFrame(NSRect(origin: NSPoint(x: vf.maxX - size.width - 16, y: vf.maxY - size.height - 16), size: size))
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
            shown = panel.frame
        } else {
            dragStart = nil
            let f = panel.frame
            if let s = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: f.midX, y: f.midY)) }) ?? NSScreen.main {
                setFrame(NSRect(origin: clamp(f.origin, size: f.size, in: s.overlayArea), size: f.size))
            }
            state.prefs.overlayTopLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
            if !panel.frame.contains(mouse) { hover(false) }
        }
    }
}

/// Кнопки на плашке срабатывают с первого щелчка, даже если TimeMom не активно.
/// Своя зона слежения за курсором — переживает смену размера окна (кольцо ↔ плашка), в отличие от `.onHover`.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    var onHover: (Bool) -> Void = { _ in }
    private var area: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if area == nil {
            let a = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                   owner: self, userInfo: nil)
            addTrackingArea(a)
            area = a
        }
    }

    override func mouseEntered(with event: NSEvent) {
        if let a = area, event.trackingArea === a { onHover(true) } else { super.mouseEntered(with: event) }
    }

    override func mouseExited(with event: NSEvent) {
        if let a = area, event.trackingArea === a { onHover(false) } else { super.mouseExited(with: event) }
    }
}

struct OverlayView: View {
    let state: AppState
    let ui: OverlayUI
    let drag: (Bool) -> Void
    let open: () -> Void

    var body: some View {
        let p = state.prefs
        let k = p.overlaySize.scale
        Group {
            if p.overlayStyle == .ring && !ui.hovering {
                // Кольцу секунды не нужны — читаем «минутное» время, перерисовка раз в минуту.
                OverlayRing(fraction: state.todayMinuteTotal / state.goal, palette: p.palette, running: state.running, k: k)
            } else {
                plaque(p, k)
            }
        }
        .saturation(state.running ? 1 : 0.35)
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
        .fixedSize()
        .environment(\.locale, L10n.locale)
        .environment(\.layoutDirection, L10n.layoutDirection)
    }

    private func plaque(_ p: Preferences, _ k: CGFloat) -> some View {
        // Без секунд читаем «минутные» значения — тогда плашка перерисовывается раз в минуту, а не раз в секунду.
        let total = p.overlaySeconds ? state.todayTotal : state.todayMinuteTotal
        let f = total / state.goal
        let color = p.palette.color(f)
        let shape = RoundedRectangle(cornerRadius: 13 * k, style: .continuous)
        return HStack(spacing: 9 * k) {
            Button { state.toggle() } label: {
                Image(systemName: state.running ? "pause.fill" : "play.fill")
                    .font(.system(size: 11 * k, weight: .bold))
                    .frame(width: 24 * k, height: 24 * k)
                    .background(Circle().fill(.white.opacity(ui.hovering ? 0.28 : 0.16)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(state.running ? String(localized: "Пауза") : String(localized: "Продолжить"))

            VStack(alignment: .leading, spacing: 5 * k) {
                HStack(alignment: .firstTextBaseline, spacing: 6 * k) {
                    // Ширина по самому длинному значению — плашка не прыгает, когда меняются цифры.
                    ZStack(alignment: .leading) {
                        Text(verbatim: p.overlaySeconds ? "00:00:00" : "00:00").hidden()
                        Text(Clock.hms(total, seconds: p.overlaySeconds))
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
        .background(shape.fill(Color(white: 0.09).opacity(0.86)))
        .overlay(shape.strokeBorder(state.running ? color.opacity(0.75) : .white.opacity(0.18), lineWidth: 1.2))
        .contentShape(shape)
    }

    private var helpText: String {
        let goal = Clock.goal(state.prefs.goalHours)
        if let a = state.autoPaused { return a.title }
        return state.running
            ? String(localized: "Сегодня \(Clock.duration(state.todayMinuteTotal)) из \(goal). Двойной щелчок — открыть TimeMom.")
            : String(localized: "На паузе. Сегодня \(Clock.duration(state.todayMinuteTotal)) из \(goal).")
    }
}

/// Минимальный вид: кольцо заполняется к цели цветом полоски; сверх цели — целиком цветом переработки.
/// На паузе в середине значок паузы.
struct OverlayRing: View {
    let fraction: Double
    let palette: Palette
    let running: Bool
    let k: CGFloat

    var body: some View {
        let w = 4.5 * k
        ZStack {
            Circle().fill(Color(white: 0.09).opacity(0.86))
            Circle().inset(by: w / 2 + 3 * k).stroke(.white.opacity(0.16), lineWidth: w)
            Circle().inset(by: w / 2 + 3 * k)
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(palette.color(fraction), style: StrokeStyle(lineWidth: w, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if !running {
                Image(systemName: "pause.fill").font(.system(size: 9 * k, weight: .bold)).foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(width: 34 * k, height: 34 * k)
        .contentShape(Circle())
    }
}

extension NSScreen {
    /// Куда можно поставить плашку: весь экран, кроме строки меню. `visibleFrame` не годится — он вырезает
    /// полосу Dock во всю ширину экрана, и плашку нельзя было поставить в нижний угол рядом с Dock.
    var overlayArea: NSRect {
        NSRect(x: frame.minX, y: frame.minY, width: frame.width, height: visibleFrame.maxY - frame.minY)
    }
}

extension Color {
    func mix(_ other: Color, _ t: Double = 0.45) -> Color { RGB(self).mix(RGB(other), t).color }
}

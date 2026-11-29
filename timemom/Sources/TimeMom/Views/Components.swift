import SwiftUI

// MARK: - Фирменные цвета (как у иконок Mom's Tool Toys: синий с бирюзовым свечением)

enum Brand {
    static let blue = Color(red: 0.07, green: 0.42, blue: 0.93)
    static let cyan = Color(red: 0.20, green: 0.78, blue: 1.00)
    static let gradient = LinearGradient(colors: [cyan, blue], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator.opacity(0.6)))
    }
}

/// Полоска заполнения: цвет — по доле цели (бордовый → … → тёмно-зелёный), сверх цели — цвет переработки.
struct ProgressBar: View {
    var fraction: Double
    var palette: Palette
    var height: CGFloat
    var track: Color = Color.secondary.opacity(0.18)

    var body: some View {
        GeometryReader { g in
            let f = min(max(fraction, 0), 1)
            let c = palette.color(fraction)
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                if f > 0 {
                    Capsule()
                        .fill(LinearGradient(colors: [c.mix(.white, 0.18), c], startPoint: .top, endPoint: .bottom))
                        .frame(width: max(height, g.size.width * f))
                }
            }
        }
        .frame(height: height)
        .animation(.easeInOut(duration: 0.4), value: palette.rgb(fraction))
    }
}

/// Шкала всего дня: градиент до цели, за ней — полоса переработки; треугольник — где вы сейчас.
struct ScaleBar: View {
    var fraction: Double
    var palette: Palette
    var goalHours: Double
    /// Какая часть ширины отдана переработке.
    private let overShare = 0.16

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { g in
                let w = g.size.width
                let goalW = w * (1 - overShare)
                let x = fraction <= 1 ? goalW * max(fraction, 0)
                                      : goalW + (w - goalW) * min((fraction - 1) / 0.5, 1)
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(LinearGradient(gradient: palette.gradient, startPoint: .leading, endPoint: .trailing))
                            .frame(width: goalW - 3)
                        RoundedRectangle(cornerRadius: 5).fill(palette.over.color)
                    }
                    .frame(height: 14)
                    .offset(y: 10)
                    Image(systemName: "arrowtriangle.down.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.primary)
                        .offset(x: min(max(x - 5.5, 0), w - 11), y: -3)
                        .animation(.easeInOut(duration: 0.4), value: x)
                }
            }
            .frame(height: 26)
            GeometryReader { g in
                let goalW = g.size.width * (1 - overShare)
                ForEach(marks, id: \.self) { h in
                    Text(verbatim: Self.hours(h))
                        .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        .fixedSize()
                        .position(x: goalW * h / goalHours, y: 6)
                }
                Text("сверх цели").font(.caption2).foregroundStyle(palette.over.color)
                    .fixedSize()
                    .position(x: goalW + (g.size.width - goalW) / 2, y: 6)
            }
            .frame(height: 12)
        }
    }

    /// Отметки шкалы: 0, 2, 4… ч (шаг под длину дня).
    private var marks: [Double] {
        let step: Double = goalHours <= 4 ? 1 : goalHours <= 10 ? 2 : 4
        var out = Array(stride(from: 0, to: goalHours - step * 0.35, by: step))
        out.append(goalHours)
        return out
    }

    static func hours(_ h: Double) -> String {
        h == h.rounded() ? String(format: "%.0f", h) : Clock.hms(h * 3600, seconds: false)
    }
}

extension View {
    /// Жёстко вписывает экран в доступное место. Без этого стопка со списками внутри колонки
    /// NavigationSplitView получает неограниченную высоту, и окно «разъезжается» (содержимое уходит за края).
    func fillAvailable() -> some View {
        GeometryReader { geo in self.frame(width: geo.size.width, height: geo.size.height) }
    }
}

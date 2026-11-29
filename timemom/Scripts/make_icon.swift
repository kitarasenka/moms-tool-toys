// Рисует Resources/AppIcon.png (1024×1024) в стиле остальных иконок Mom's Tool Toys:
// синий скруглённый квадрат с бирюзовым свечением, секундомер с цветной дугой (бордовый → зелёный) и искорки.
//   swift Scripts/make_icon.swift Resources/AppIcon.png
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/AppIcon.png"
let S: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let cg = NSGraphicsContext.current!.cgContext
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: space, components: [r, g, b, a])! }

// Плитка: свечение, рамка, градиент.
let tile = CGRect(x: 92, y: 92, width: 840, height: 840)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 190, cornerHeight: 190, transform: nil)
cg.saveGState()
cg.setShadow(offset: .zero, blur: 46, color: rgb(0.2, 0.78, 1, 0.9))
cg.addPath(tilePath); cg.setFillColor(rgb(0.2, 0.75, 1)); cg.fillPath()
cg.restoreGState()
cg.saveGState()
cg.addPath(tilePath); cg.clip()
let bg = CGGradient(colorsSpace: space, colors: [rgb(0.16, 0.62, 1), rgb(0.04, 0.30, 0.85), rgb(0.02, 0.20, 0.62)] as CFArray, locations: [0, 0.55, 1])!
cg.drawLinearGradient(bg, start: CGPoint(x: 200, y: 930), end: CGPoint(x: 820, y: 90), options: [])
// Блик сверху.
let gloss = CGGradient(colorsSpace: space, colors: [rgb(1, 1, 1, 0.28), rgb(1, 1, 1, 0)] as CFArray, locations: [0, 1])!
cg.drawRadialGradient(gloss, startCenter: CGPoint(x: 360, y: 900), startRadius: 0, endCenter: CGPoint(x: 360, y: 900), endRadius: 520, options: [])
cg.restoreGState()
cg.addPath(CGPath(roundedRect: tile.insetBy(dx: 9, dy: 9), cornerWidth: 182, cornerHeight: 182, transform: nil))
cg.setStrokeColor(rgb(0.45, 0.88, 1, 0.95)); cg.setLineWidth(18); cg.strokePath()

// Секундомер.
let c = CGPoint(x: 512, y: 470)
let R: CGFloat = 268
// Кнопка сверху и ушки.
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0, 0.05, 0.25, 0.5))
cg.setFillColor(rgb(0.93, 0.95, 0.98))
cg.fill(CGRect(x: c.x - 30, y: c.y + R + 4, width: 60, height: 62))
cg.addPath(CGPath(roundedRect: CGRect(x: c.x - 74, y: c.y + R + 54, width: 148, height: 50), cornerWidth: 22, cornerHeight: 22, transform: nil))
cg.fillPath()
for sgn: CGFloat in [-1, 1] {
    cg.saveGState()
    cg.translateBy(x: c.x, y: c.y); cg.rotate(by: sgn * -0.68)
    cg.addPath(CGPath(roundedRect: CGRect(x: -26, y: R + 6, width: 52, height: 46), cornerWidth: 14, cornerHeight: 14, transform: nil))
    cg.fillPath()
    cg.restoreGState()
}
// Корпус.
cg.addEllipse(in: CGRect(x: c.x - R - 26, y: c.y - R - 26, width: 2 * (R + 26), height: 2 * (R + 26)))
cg.setFillColor(rgb(0.95, 0.96, 0.99)); cg.fillPath()
cg.restoreGState()
cg.addEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: 2 * R, height: 2 * R))
cg.setFillColor(rgb(0.10, 0.13, 0.24)); cg.fillPath()

// Цветная дуга: от бордового через красный, оранжевый, жёлтый к зелёному (как полоска в приложении).
let stops: [(CGFloat, CGFloat, CGFloat)] = [(0.55, 0.07, 0.17), (0.92, 0.2, 0.15), (0.98, 0.55, 0.12), (0.98, 0.83, 0.2), (0.16, 0.66, 0.32)]
let arcR = R - 52, total: CGFloat = 0.80, steps = 160
cg.setLineWidth(58); cg.setLineCap(.butt)
for i in 0..<steps {
    let t0 = CGFloat(i) / CGFloat(steps), t1 = CGFloat(i + 1) / CGFloat(steps)
    let x = t0 * CGFloat(stops.count - 1)
    let k = min(Int(x), stops.count - 2), f = x - CGFloat(k)
    let a = stops[k], b = stops[k + 1]
    cg.setStrokeColor(rgb(a.0 + (b.0 - a.0) * f, a.1 + (b.1 - a.1) * f, a.2 + (b.2 - a.2) * f))
    let start = CGFloat.pi / 2 - t0 * total * 2 * .pi
    let end = CGFloat.pi / 2 - (t1 * total * 2 * .pi) - 0.004
    cg.addArc(center: c, radius: arcR, startAngle: start, endAngle: end, clockwise: true)
    cg.strokePath()
}
// Скруглённые концы дуги.
for (t, col) in [(CGFloat(0), stops[0]), (total, stops[4])] {
    let ang = CGFloat.pi / 2 - t * 2 * .pi
    let p = CGPoint(x: c.x + arcR * cos(ang), y: c.y + arcR * sin(ang))
    cg.setFillColor(rgb(col.0, col.1, col.2))
    cg.addEllipse(in: CGRect(x: p.x - 29, y: p.y - 29, width: 58, height: 58)); cg.fillPath()
}
// Стрелка и центр.
let handAng = CGFloat.pi / 2 - total * 2 * .pi
cg.setStrokeColor(rgb(1, 1, 1)); cg.setLineWidth(30); cg.setLineCap(.round)
cg.move(to: c); cg.addLine(to: CGPoint(x: c.x + (arcR - 66) * cos(handAng), y: c.y + (arcR - 66) * sin(handAng))); cg.strokePath()
cg.setFillColor(rgb(1, 1, 1))
cg.addEllipse(in: CGRect(x: c.x - 36, y: c.y - 36, width: 72, height: 72)); cg.fillPath()
cg.setFillColor(rgb(0.16, 0.66, 0.32))
cg.addEllipse(in: CGRect(x: c.x - 15, y: c.y - 15, width: 30, height: 30)); cg.fillPath()

// Искорки справа сверху (как у остальных иконок).
cg.setStrokeColor(rgb(1, 0.86, 0.25)); cg.setLineWidth(26); cg.setLineCap(.round)
for (a, r0, r1) in [(CGFloat(1.08), CGFloat(335), CGFloat(395)), (0.74, 345, 410), (0.42, 335, 392)] as [(CGFloat, CGFloat, CGFloat)] {
    let o = CGPoint(x: c.x + 40, y: c.y + 60)
    cg.move(to: CGPoint(x: o.x + r0 * cos(a), y: o.y + r0 * sin(a)))
    cg.addLine(to: CGPoint(x: o.x + r1 * cos(a), y: o.y + r1 * sin(a)))
    cg.strokePath()
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("✓ \(out)")

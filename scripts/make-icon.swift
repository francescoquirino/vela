// Draws Vela's icon (1024×1024) with CoreGraphics.
// Usage: swift scripts/make-icon.swift build/icon-1024.png
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let S = CGFloat(size)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { fatalError("context") }

// Top-left origin coordinates.
ctx.translateBy(x: 0, y: S)
ctx.scaleBy(x: 1, y: -1)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: a
    )
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 })!
}

/// Superellipse: the "squircle" shape of macOS icons.
func squircle(_ r: CGRect, n: CGFloat = 5.0) -> CGPath {
    let p = CGMutablePath()
    let steps = 1440
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = r.midX + r.width / 2 * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
        let y = r.midY + r.height / 2 * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
        if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
    }
    p.closeSubpath()
    return p
}

func fill(_ path: CGPath, _ g: CGGradient, from a: CGPoint, to b: CGPoint) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = squircle(body)

// 1. Drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0x000000, 0.32))
ctx.addPath(shape)
ctx.setFillColor(rgb(0x10263D))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(shape)
ctx.clip()

// 2. Ink-blue evening sky
ctx.drawLinearGradient(
    gradient([(0, rgb(0x234D78)), (0.5, rgb(0x153456)), (1, rgb(0x0A1A2C))]),
    start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: []
)

// 3. Warm sun
let sun = CGPoint(x: 736, y: 300)
ctx.drawRadialGradient(
    gradient([(0, rgb(0xFFC978, 0.55)), (0.4, rgb(0xFF9A5C, 0.16)), (1, rgb(0xFF9A5C, 0))]),
    startCenter: sun, startRadius: 0, endCenter: sun, endRadius: 380, options: []
)
ctx.setFillColor(rgb(0xFFD596))
ctx.fillEllipse(in: CGRect(x: sun.x - 50, y: sun.y - 50, width: 100, height: 100))

// 4. Sea
let seaTop: CGFloat = 744
let sea = CGPath(rect: CGRect(x: 100, y: seaTop, width: 824, height: 924 - seaTop), transform: nil)
fill(sea, gradient([(0, rgb(0x163C61)), (1, rgb(0x08182A))]), from: CGPoint(x: 512, y: seaTop), to: CGPoint(x: 512, y: 924))
ctx.setStrokeColor(rgb(0xFFFFFF, 0.10))
ctx.setLineWidth(2)
ctx.move(to: CGPoint(x: 100, y: seaTop))
ctx.addLine(to: CGPoint(x: 924, y: seaTop))
ctx.strokePath()

// Sun reflections on the water
ctx.setLineCap(.round)
ctx.setStrokeColor(rgb(0xFFC978, 0.42))
for (y, half) in [(812.0, 46.0), (842.0, 30.0), (868.0, 16.0)] as [(CGFloat, CGFloat)] {
    ctx.setLineWidth(7)
    ctx.move(to: CGPoint(x: sun.x - half, y: y))
    ctx.addLine(to: CGPoint(x: sun.x + half, y: y))
    ctx.strokePath()
}
ctx.setStrokeColor(rgb(0xFFFFFF, 0.13))
for (x0, x1, y) in [(230.0, 330.0, 820.0), (372.0, 520.0, 852.0), (250.0, 300.0, 878.0)] as [(CGFloat, CGFloat, CGFloat)] {
    ctx.setLineWidth(6)
    ctx.move(to: CGPoint(x: x0, y: y))
    ctx.addLine(to: CGPoint(x: x1, y: y))
    ctx.strokePath()
}

// 5. Mainsail: its leading edge is a rising chart
let mastX: CGFloat = 560
let boomY: CGFloat = 686
let mainSail = CGMutablePath()
mainSail.move(to: CGPoint(x: mastX - 8, y: 188))
mainSail.addLine(to: CGPoint(x: mastX - 8, y: boomY))
mainSail.addLine(to: CGPoint(x: 270, y: boomY))
mainSail.addLine(to: CGPoint(x: 336, y: 588))
mainSail.addLine(to: CGPoint(x: 380, y: 618))
mainSail.addLine(to: CGPoint(x: 446, y: 470))
mainSail.addLine(to: CGPoint(x: 488, y: 506))
mainSail.closeSubpath()
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: rgb(0x000000, 0.25))
ctx.addPath(mainSail)
ctx.setFillColor(rgb(0xF4F8FC))
ctx.fillPath()
ctx.restoreGState()
fill(mainSail, gradient([(0, rgb(0xFFFFFF)), (1, rgb(0xD3DFEC))]), from: CGPoint(x: 400, y: 188), to: CGPoint(x: 400, y: boomY))

// 6. Warm jib
let jib = CGMutablePath()
jib.move(to: CGPoint(x: mastX + 14, y: 246))
jib.addLine(to: CGPoint(x: mastX + 14, y: boomY))
jib.addLine(to: CGPoint(x: 770, y: boomY))
jib.addQuadCurve(to: CGPoint(x: mastX + 14, y: 246), control: CGPoint(x: 744, y: 450))
jib.closeSubpath()
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: rgb(0x000000, 0.25))
ctx.addPath(jib)
ctx.setFillColor(rgb(0xFF8A57))
ctx.fillPath()
ctx.restoreGState()
fill(jib, gradient([(0, rgb(0xFFC15A)), (1, rgb(0xFF6A4D))]), from: CGPoint(x: 660, y: 246), to: CGPoint(x: 660, y: boomY))

// 7. Mast
let mast = CGPath(roundedRect: CGRect(x: mastX - 3, y: 172, width: 12, height: 540), cornerWidth: 6, cornerHeight: 6, transform: nil)
ctx.addPath(mast)
ctx.setFillColor(rgb(0xE9F0F7))
ctx.fillPath()

// 8. Hull
let hull = CGMutablePath()
hull.move(to: CGPoint(x: 236, y: 712))
hull.addLine(to: CGPoint(x: 812, y: 712))
hull.addCurve(to: CGPoint(x: 704, y: 790), control1: CGPoint(x: 792, y: 752), control2: CGPoint(x: 752, y: 786))
hull.addLine(to: CGPoint(x: 336, y: 790))
hull.addCurve(to: CGPoint(x: 236, y: 712), control1: CGPoint(x: 290, y: 786), control2: CGPoint(x: 256, y: 752))
hull.closeSubpath()
fill(hull, gradient([(0, rgb(0xFFFFFF)), (1, rgb(0xC3D2E2))]), from: CGPoint(x: 512, y: 712), to: CGPoint(x: 512, y: 790))
ctx.setStrokeColor(rgb(0x0A1A2C, 0.18))
ctx.setLineWidth(3)
ctx.move(to: CGPoint(x: 262, y: 736))
ctx.addLine(to: CGPoint(x: 786, y: 736))
ctx.strokePath()

// 9. Top light and a thin inner border
ctx.drawLinearGradient(
    gradient([(0, rgb(0xFFFFFF, 0.10)), (0.45, rgb(0xFFFFFF, 0))]),
    start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: []
)
ctx.addPath(shape)
ctx.setStrokeColor(rgb(0xFFFFFF, 0.12))
ctx.setLineWidth(3)
ctx.strokePath()
ctx.restoreGState()

let image = ctx.makeImage()!
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
print("icon: \(url.path)")

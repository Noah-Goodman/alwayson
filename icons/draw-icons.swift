// Draws the AlwaysOn app icon concepts as 1024x1024 full-bleed PNGs, plus a preview sheet
// showing each one inside the macOS icon shape.
//
//   swift icons/draw-icons.swift icons AlwaysOnApp/Assets.xcassets/AppIcon.appiconset
//
// The artwork is drawn by hand rather than with SF Symbols: Apple's SF Symbols license
// doesn't allow them in app icons.

import AppKit

let size: CGFloat = 1024
let outputDirectory = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

func verticalGradient(_ ctx: CGContext, top: UInt32, bottom: UInt32, in rect: CGRect) {
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [color(bottom), color(top)] as CFArray,
                              locations: [0, 1])!
    ctx.saveGState()
    ctx.clip(to: rect)
    ctx.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY),
                           end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
    ctx.restoreGState()
}

func background(_ ctx: CGContext, top: UInt32, bottom: UInt32) {
    verticalGradient(ctx, top: top, bottom: bottom, in: CGRect(x: 0, y: 0, width: size, height: size))
}

func roundedRect(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func withShadow(_ ctx: CGContext, blur: CGFloat, offset: CGSize = CGSize(width: 0, height: -14),
                color shadowColor: CGColor = color(0x000000, 0.28), _ draw: () -> Void) {
    ctx.saveGState()
    ctx.setShadow(offset: offset, blur: blur, color: shadowColor)
    draw()
    ctx.restoreGState()
}

// 1. Steaming coffee cup, matching the menu bar icon.
func drawCoffee(_ ctx: CGContext) {
    background(ctx, top: 0xF7A44F, bottom: 0xC4512A)
    let white = color(0xFFF8F0)

    withShadow(ctx, blur: 40) {
        // Saucer
        ctx.setFillColor(white)
        ctx.addPath(roundedRect(CGRect(x: 196, y: 226, width: 600, height: 56), 28))
        ctx.fillPath()

        // Cup body: square top, rounded bottom.
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 280, y: 610))
        body.addLine(to: CGPoint(x: 660, y: 610))
        body.addLine(to: CGPoint(x: 660, y: 420))
        body.addArc(tangent1End: CGPoint(x: 660, y: 290), tangent2End: CGPoint(x: 530, y: 290), radius: 130)
        body.addLine(to: CGPoint(x: 410, y: 290))
        body.addArc(tangent1End: CGPoint(x: 280, y: 290), tangent2End: CGPoint(x: 280, y: 420), radius: 130)
        body.closeSubpath()
        ctx.addPath(body)
        ctx.fillPath()

        // Handle
        ctx.setStrokeColor(white)
        ctx.setLineWidth(46)
        ctx.addArc(center: CGPoint(x: 668, y: 470), radius: 78, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
        ctx.strokePath()
    }

    // Coffee surface
    ctx.setFillColor(color(0x7A3A17))
    ctx.fillEllipse(in: CGRect(x: 300, y: 576, width: 340, height: 34))

    // Steam
    ctx.setStrokeColor(color(0xFFF8F0, 0.9))
    ctx.setLineWidth(36)
    ctx.setLineCap(.round)
    for x in [380.0, 470.0, 560.0] {
        let steam = CGMutablePath()
        steam.move(to: CGPoint(x: x, y: 660))
        steam.addCurve(to: CGPoint(x: x, y: 760), control1: CGPoint(x: x - 45, y: 695), control2: CGPoint(x: x + 45, y: 725))
        steam.addCurve(to: CGPoint(x: x, y: 850), control1: CGPoint(x: x - 45, y: 795), control2: CGPoint(x: x + 45, y: 815))
        ctx.addPath(steam)
    }
    ctx.strokePath()
}

// 2. Closed laptop lid with a glowing green status light.
func drawLaptop(_ ctx: CGContext) {
    background(ctx, top: 0x2D4FA8, bottom: 0x0B1330)
    let lid = CGRect(x: 232, y: 300, width: 560, height: 400)

    withShadow(ctx, blur: 60, offset: CGSize(width: 0, height: -24), color: color(0x000000, 0.45)) {
        ctx.addPath(roundedRect(lid, 46))
        ctx.setFillColor(color(0xC9CED6))
        ctx.fillPath()
    }
    ctx.saveGState()
    ctx.addPath(roundedRect(lid, 46))
    ctx.clip()
    verticalGradient(ctx, top: 0xF1F3F6, bottom: 0xAEB5C0, in: lid)
    // Hinge
    ctx.setFillColor(color(0x8A929E))
    ctx.fill(CGRect(x: lid.minX, y: lid.minY, width: lid.width, height: 34))
    ctx.restoreGState()

    // Glowing light
    let center = CGPoint(x: lid.midX, y: lid.midY + 20)
    withShadow(ctx, blur: 90, offset: .zero, color: color(0x34F5A0, 1)) {
        ctx.setFillColor(color(0x34E89A))
        ctx.fillEllipse(in: CGRect(x: center.x - 70, y: center.y - 70, width: 140, height: 140))
    }
    ctx.setFillColor(color(0xD9FFEE))
    ctx.fillEllipse(in: CGRect(x: center.x - 30, y: center.y - 30, width: 60, height: 60))
}

// 3. Glowing power symbol.
func drawPower(_ ctx: CGContext) {
    background(ctx, top: 0x343A44, bottom: 0x0F1114)
    let center = CGPoint(x: 512, y: 480)

    ctx.setLineCap(.round)
    ctx.setLineWidth(86)
    withShadow(ctx, blur: 80, offset: .zero, color: color(0x4ADE80, 0.9)) {
        ctx.setStrokeColor(color(0x5BEA8E))
        ctx.addArc(center: center, radius: 240, startAngle: .pi / 2 - 0.62, endAngle: .pi / 2 + 0.62, clockwise: true)
        ctx.strokePath()
        ctx.move(to: CGPoint(x: 512, y: 560))
        ctx.addLine(to: CGPoint(x: 512, y: 800))
        ctx.strokePath()
    }
}

// 4. An open eye in the night sky: never sleeps.
func drawEye(_ ctx: CGContext) {
    background(ctx, top: 0x4F46E5, bottom: 0x1A1745)

    // Stars
    ctx.setFillColor(color(0xFFFFFF, 0.85))
    for (x, y, r) in [(170.0, 830.0, 10.0), (300, 900, 7), (820, 860, 12), (880, 700, 7),
                      (150, 620, 6), (720, 930, 6), (110, 260, 8), (900, 300, 9), (780, 160, 6)] {
        ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    let eye = CGMutablePath()
    eye.move(to: CGPoint(x: 190, y: 512))
    eye.addQuadCurve(to: CGPoint(x: 834, y: 512), control: CGPoint(x: 512, y: 860))
    eye.addQuadCurve(to: CGPoint(x: 190, y: 512), control: CGPoint(x: 512, y: 164))
    eye.closeSubpath()
    withShadow(ctx, blur: 50) {
        ctx.addPath(eye)
        ctx.setFillColor(color(0xFFFFFF))
        ctx.fillPath()
    }

    ctx.saveGState()
    ctx.addPath(eye)
    ctx.clip()
    ctx.setFillColor(color(0xF59E0B))
    ctx.fillEllipse(in: CGRect(x: 512 - 150, y: 512 - 150, width: 300, height: 300))
    ctx.setFillColor(color(0xD97706))
    ctx.setLineWidth(18)
    ctx.setStrokeColor(color(0xB45309))
    ctx.strokeEllipse(in: CGRect(x: 512 - 141, y: 512 - 141, width: 282, height: 282))
    ctx.setFillColor(color(0x1A1745))
    ctx.fillEllipse(in: CGRect(x: 512 - 66, y: 512 - 66, width: 132, height: 132))
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillEllipse(in: CGRect(x: 548, y: 548, width: 46, height: 46))
    ctx.restoreGState()
}

// 5. The sun up behind a closed laptop: awake with the lid shut.
func drawSunrise(_ ctx: CGContext) {
    background(ctx, top: 0x38BDF8, bottom: 0x0369A1)
    let sun = CGPoint(x: 512, y: 470)

    // Rays
    ctx.saveGState()
    ctx.translateBy(x: sun.x, y: sun.y)
    ctx.setFillColor(color(0xFDE68A))
    for i in 0..<12 {
        ctx.saveGState()
        ctx.rotate(by: CGFloat(i) * .pi / 6)
        ctx.addPath(roundedRect(CGRect(x: -22, y: 225, width: 44, height: 110), 22))
        ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.restoreGState()

    withShadow(ctx, blur: 70, offset: .zero, color: color(0xFDE047, 0.8)) {
        ctx.setFillColor(color(0xFCD34D))
        ctx.fillEllipse(in: CGRect(x: sun.x - 180, y: sun.y - 180, width: 360, height: 360))
    }

    // Lower half of the sun is hidden behind the ground.
    verticalGradient(ctx, top: 0x0B4F7A, bottom: 0x083A5C, in: CGRect(x: 0, y: 0, width: size, height: 420))

    // Closed laptop seen from the side.
    withShadow(ctx, blur: 40, offset: CGSize(width: 0, height: -12), color: color(0x000000, 0.4)) {
        ctx.addPath(roundedRect(CGRect(x: 190, y: 380, width: 644, height: 70), 26))
        ctx.setFillColor(color(0x1F2937))
        ctx.fillPath()
    }
    ctx.addPath(roundedRect(CGRect(x: 190, y: 418, width: 644, height: 32), 16))
    ctx.setFillColor(color(0xD1D5DB))
    ctx.fillPath()
    ctx.setFillColor(color(0x34E89A))
    ctx.fillEllipse(in: CGRect(x: 760, y: 392, width: 20, height: 20))
}

// 6. The app icon: closed laptop lid with a glowing power symbol on it.
struct LaptopPalette {
    var edge: UInt32, lidTop: UInt32, lidBottom: UInt32, hinge: UInt32
    var symbol: UInt32, glow: UInt32, glowAlpha: CGFloat
}

let silverLid = LaptopPalette(edge: 0xC9CED6, lidTop: 0xF1F3F6, lidBottom: 0xAEB5C0, hinge: 0x8A929E,
                              symbol: 0x2FD47A, glow: 0x22C55E, glowAlpha: 0.95)
let spaceGrayLid = LaptopPalette(edge: 0x3A404A, lidTop: 0x6B7380, lidBottom: 0x404754, hinge: 0x2A2F37,
                                 symbol: 0x3CEB8A, glow: 0x22C55E, glowAlpha: 1)
let darkGreenSymbol = LaptopPalette(edge: 0xC9CED6, lidTop: 0xF1F3F6, lidBottom: 0xAEB5C0, hinge: 0x8A929E,
                                    symbol: 0x15803D, glow: 0x166534, glowAlpha: 0.6)

func drawLaptopPower(_ ctx: CGContext) {
    drawLaptopPower(ctx, spaceGrayLid)
}

func drawLaptopPower(_ ctx: CGContext, _ palette: LaptopPalette) {
    background(ctx, top: 0x2D4FA8, bottom: 0x0B1330)
    let lid = CGRect(x: 197, y: 262, width: 630, height: 480)

    withShadow(ctx, blur: 60, offset: CGSize(width: 0, height: -24), color: color(0x000000, 0.45)) {
        ctx.addPath(roundedRect(lid, 52))
        ctx.setFillColor(color(palette.edge))
        ctx.fillPath()
    }
    ctx.saveGState()
    ctx.addPath(roundedRect(lid, 52))
    ctx.clip()
    verticalGradient(ctx, top: palette.lidTop, bottom: palette.lidBottom, in: lid)
    // Hinge
    ctx.setFillColor(color(palette.hinge))
    ctx.fill(CGRect(x: lid.minX, y: lid.minY, width: lid.width, height: 38))
    ctx.restoreGState()

    // Power symbol, centred on the lid above the hinge.
    let center = CGPoint(x: lid.midX, y: lid.minY + 38 + (lid.height - 38) / 2 - 12)
    let radius: CGFloat = 128
    ctx.setLineCap(.round)
    ctx.setLineWidth(48)
    withShadow(ctx, blur: 60, offset: .zero, color: color(palette.glow, palette.glowAlpha)) {
        ctx.setStrokeColor(color(palette.symbol))
        ctx.addArc(center: center, radius: radius, startAngle: .pi / 2 - 0.62, endAngle: .pi / 2 + 0.62, clockwise: true)
        ctx.strokePath()
        ctx.move(to: CGPoint(x: center.x, y: center.y + 30))
        ctx.addLine(to: CGPoint(x: center.x, y: center.y + radius + 22))
        ctx.strokePath()
    }
}

let concepts: [(file: String, label: String, draw: (CGContext) -> Void)] = [
    ("6a-dark-lid", "6a · Darker lid", { drawLaptopPower($0, spaceGrayLid) }),
    ("6b-dark-green", "6b · Darker green", { drawLaptopPower($0, darkGreenSymbol) }),
    ("6-laptop-power", "6 · Laptop + power", { drawLaptopPower($0, silverLid) }),
    ("1-coffee", "1 · Coffee cup", drawCoffee),
    ("2-laptop", "2 · Closed laptop", drawLaptop),
    ("3-power", "3 · Power", drawPower),
    ("4-eye", "4 · Never sleeps", drawEye),
    ("5-sunrise", "5 · Sun behind lid", drawSunrise),
]

func render(_ pixels: Int, _ draw: (CGContext) -> Void) -> CGImage {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(pixels) / size, y: CGFloat(pixels) / size)
    draw(ctx)
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

for concept in concepts {
    writePNG(render(1024, concept.draw), to: outputDirectory.appendingPathComponent("\(concept.file).png"))
}

// Preview sheet: each icon masked to the macOS squircle, as the Dock and Finder show it.
let tile: CGFloat = 300
let gap: CGFloat = 40
let labelHeight: CGFloat = 70
let sheetWidth = CGFloat(concepts.count) * tile + CGFloat(concepts.count + 1) * gap
let sheetHeight = tile + labelHeight + gap * 2
let scale: CGFloat = 2
let sheet = CGContext(data: nil, width: Int(sheetWidth * scale), height: Int(sheetHeight * scale),
                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
sheet.scaleBy(x: scale, y: scale)
sheet.setFillColor(color(0xECECEE))
sheet.fill(CGRect(x: 0, y: 0, width: sheetWidth, height: sheetHeight))

NSGraphicsContext.current = NSGraphicsContext(cgContext: sheet, flipped: false)
for (index, concept) in concepts.enumerated() {
    let x = gap + CGFloat(index) * (tile + gap)
    let frame = CGRect(x: x, y: gap + labelHeight, width: tile, height: tile)
    let mask = NSBezierPath(roundedRect: frame, xRadius: tile * 0.225, yRadius: tile * 0.225).cgPath
    withShadow(sheet, blur: 18, offset: CGSize(width: 0, height: -6), color: color(0x000000, 0.25)) {
        sheet.addPath(mask)
        sheet.setFillColor(color(0xFFFFFF))
        sheet.fillPath()
    }
    sheet.saveGState()
    sheet.addPath(mask)
    sheet.clip()
    sheet.draw(render(Int(tile * scale), concept.draw), in: frame)
    sheet.restoreGState()

    let style = NSMutableParagraphStyle()
    style.alignment = .center
    let text = NSAttributedString(string: concept.label, attributes: [
        .font: NSFont.systemFont(ofSize: 26, weight: .semibold),
        .foregroundColor: NSColor(white: 0.15, alpha: 1),
        .paragraphStyle: style,
    ])
    text.draw(in: CGRect(x: x - gap / 2, y: gap, width: tile + gap, height: 40))
}
writePNG(sheet.makeImage()!, to: outputDirectory.appendingPathComponent("preview.png"))

// With a second argument, also write the app icon set (the laptop + power design, darker lid) there.
if CommandLine.arguments.count > 2 {
    let iconSet = URL(fileURLWithPath: CommandLine.arguments[2])
    try! FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
    var images: [String] = []
    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
            writePNG(render(points * scale, drawLaptopPower), to: iconSet.appendingPathComponent(name))
            images.append("""
                    { "filename" : "\(name)", "idiom" : "mac", "scale" : "\(scale)x", "size" : "\(points)x\(points)" }
                """)
        }
    }
    let contents = "{\n  \"images\" : [\n" + images.joined(separator: ",\n") +
        "\n  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
    try! contents.write(to: iconSet.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
}

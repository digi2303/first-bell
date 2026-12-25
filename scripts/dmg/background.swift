import AppKit

let size = NSSize(width: 640, height: 540)
let indigo = NSColor(srgbRed: 0.16, green: 0.16, blue: 0.61, alpha: 1)
let soft = NSColor(srgbRed: 0.33, green: 0.32, blue: 0.49, alpha: 1)

func draw(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat) {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style]
    (text as NSString).draw(in: NSRect(x: 24, y: y, width: 592, height: size * 1.5), withAttributes: attributes)
}

for scale in [1, 2] {
    let image = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    image.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
    NSColor(srgbRed: 0.95, green: 0.95, blue: 1, alpha: 1).setFill()
    NSRect(origin: .zero, size: size).fill()
    draw("Drag First Bell to Applications", size: 19, weight: .semibold, color: indigo, y: 486)
    draw("First Bell\u{2019}i Uygulamalar\u{2019}a s\u{00FC}r\u{00FC}kle", size: 14, weight: .regular, color: soft, y: 464)
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 272, y: 342))
    arrow.line(to: NSPoint(x: 364, y: 342))
    arrow.move(to: NSPoint(x: 346, y: 360))
    arrow.line(to: NSPoint(x: 366, y: 342))
    arrow.line(to: NSPoint(x: 346, y: 324))
    arrow.lineWidth = 6
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor(srgbRed: 1, green: 0.70, blue: 0.22, alpha: 1).setStroke()
    arrow.stroke()
    NSColor.white.setFill()
    NSBezierPath(roundedRect: NSRect(x: 32, y: 104, width: 576, height: 116), xRadius: 14, yRadius: 14).fill()
    draw("The first time, your Mac says it cannot check the app. Close the warning, then open", size: 12.5, weight: .regular, color: soft, y: 186)
    draw("System Settings, Privacy & Security, and click Open Anyway.", size: 12.5, weight: .semibold, color: indigo, y: 168)
    draw("Mac\u{2019}in ilk seferde uygulamay\u{0131} denetleyemedi\u{011F}ini s\u{00F6}yler. Uyar\u{0131}y\u{0131} kapat, sonra", size: 12.5, weight: .regular, color: soft, y: 136)
    draw("Sistem Ayarlar\u{0131}, Gizlilik ve G\u{00FC}venlik b\u{00F6}l\u{00FC}m\u{00FC}nde Yine de A\u{00E7}\u{2019}a t\u{0131}kla.", size: 12.5, weight: .semibold, color: indigo, y: 118)
    let name = scale == 1 ? "background.png" : "background@2x.png"
    try image.representation(using: .png, properties: [:])!.write(to: URL(filePath: CommandLine.arguments[1]).appending(path: name))
}

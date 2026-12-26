import AppKit

enum MenuBarIcon {
    @MainActor static let plain = draw(hasBadge: false)
    @MainActor static let badged = draw(hasBadge: true)
    @MainActor static let plainSwing = swing.map { draw(hasBadge: false, pose: $0) }
    @MainActor static let badgedSwing = swing.map { draw(hasBadge: true, pose: $0) }

    static let frameTime = Duration.milliseconds(33)

    private struct Pose {
        var bell = 0.0
        var clapper = 0.0
    }

    private static let swing: [Pose] = (0..<44).map { frame in
        let time = Double(frame) * 0.033
        let strength = 14 * exp(-2.6 * time)
        let phase = 2 * Double.pi * 2.6 * time
        return Pose(bell: strength * sin(phase), clapper: 1.3 * strength * sin(phase - 0.9) * min(time / 0.15, 1))
    }

    private static let size = NSSize(width: 19, height: 19)

    private static func draw(hasBadge: Bool, pose: Pose = Pose()) -> NSImage {
        let image = NSImage(size: size, flipped: true) { _ in
            NSColor.black.setFill()
            turned(bell, by: pose.bell).fill()
            turned(clapper, by: pose.clapper).fill()
            if hasBadge {
                NSGraphicsContext.current?.compositingOperation = .clear
                dot(radius: 4.2).fill()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
                dot(radius: 2.8).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func turned(_ path: NSBezierPath, by degrees: Double) -> NSBezierPath {
        var turn = AffineTransform(translationByX: 9.5, byY: 5)
        turn.rotate(byDegrees: degrees)
        turn.translate(x: -9.5, y: -5)
        path.transform(using: turn)
        return path
    }

    private static func dot(radius: CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn: NSRect(x: 15.2 - radius, y: 3.8 - radius, width: radius * 2, height: radius * 2))
    }

    private static var bell: NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 9.5, y: 1))
        path.curve(to: NSPoint(x: 11.1, y: 2.9), controlPoint1: NSPoint(x: 10.5, y: 1), controlPoint2: NSPoint(x: 11.3, y: 1.9))
        path.curve(to: NSPoint(x: 14.9, y: 8.3), controlPoint1: NSPoint(x: 13.4, y: 3.6), controlPoint2: NSPoint(x: 14.8, y: 5.6))
        path.curve(to: NSPoint(x: 16.7, y: 12.6), controlPoint1: NSPoint(x: 15, y: 10.6), controlPoint2: NSPoint(x: 15.6, y: 11.4))
        path.curve(to: NSPoint(x: 15.9, y: 14.5), controlPoint1: NSPoint(x: 17.4, y: 13.4), controlPoint2: NSPoint(x: 17, y: 14.5))
        path.line(to: NSPoint(x: 3.1, y: 14.5))
        path.curve(to: NSPoint(x: 2.3, y: 12.6), controlPoint1: NSPoint(x: 2, y: 14.5), controlPoint2: NSPoint(x: 1.6, y: 13.4))
        path.curve(to: NSPoint(x: 4.1, y: 8.3), controlPoint1: NSPoint(x: 3.4, y: 11.4), controlPoint2: NSPoint(x: 4, y: 10.6))
        path.curve(to: NSPoint(x: 7.9, y: 2.9), controlPoint1: NSPoint(x: 4.2, y: 5.6), controlPoint2: NSPoint(x: 5.6, y: 3.6))
        path.curve(to: NSPoint(x: 9.5, y: 1), controlPoint1: NSPoint(x: 7.7, y: 1.9), controlPoint2: NSPoint(x: 8.5, y: 1))
        path.close()
        return path
    }

    private static var clapper: NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 6.7, y: 15.5))
        path.line(to: NSPoint(x: 12.3, y: 15.5))
        path.appendArc(withCenter: NSPoint(x: 9.5, y: 15.5), radius: 2.8, startAngle: 0, endAngle: 180)
        path.close()
        return path
    }
}

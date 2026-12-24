//
//  PreviewWallpaper.swift
//  Clipboard
//
//  Created by crown on 2026/12/24
//

import AppKit

/// 设置预览共用的抽象壁纸，按 80×50 设计后缩放到目标区域
enum PreviewWallpaper {
    static func draw(in rect: NSRect, dark: Bool = false) {
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: rect.minX, yBy: rect.minY)
        transform.scaleX(by: rect.width / 80, yBy: rect.height / 50)
        transform.concat()

        // 深色沿用浅色的同一组色相，只压低亮度，保证深浅两版是同一张图
        func tone(_ color: NSColor) -> NSColor {
            dark ? color.blended(withFraction: 0.62, of: .black) ?? color : color
        }
        let ink = tone(NSColor(srgbRed: 0.06, green: 0.18, blue: 0.43, alpha: 1))
        let blue = tone(NSColor(srgbRed: 0.15, green: 0.45, blue: 0.86, alpha: 1))
        let mist = tone(NSColor(srgbRed: 0.77, green: 0.92, blue: 1, alpha: 1))
        let sky = tone(.white)
        NSGradient(colors: [blue, mist, sky])?.draw(in: NSRect(x: 0, y: 0, width: 80, height: 50), angle: 60)

        let ridge = NSBezierPath()
        ridge.move(to: .zero)
        ridge.line(to: NSPoint(x: 0, y: 31))
        ridge.curve(to: NSPoint(x: 80, y: 45),
                    controlPoint1: NSPoint(x: 31, y: 7),
                    controlPoint2: NSPoint(x: 48, y: 51))
        ridge.line(to: NSPoint(x: 80, y: 0))
        ridge.close()
        NSGradient(colors: [ink, blue, mist])?.draw(in: ridge, angle: 35)

        let wave = NSBezierPath()
        wave.move(to: .zero)
        wave.curve(to: NSPoint(x: 80, y: 26),
                   controlPoint1: NSPoint(x: 36, y: 1),
                   controlPoint2: NSPoint(x: 48, y: 38))
        wave.line(to: NSPoint(x: 80, y: 0))
        wave.close()
        NSGradient(colors: [mist, blue, ink])?.draw(in: wave, angle: -30)

        NSGraphicsContext.restoreGraphicsState()
    }
}

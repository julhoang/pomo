import SwiftUI

struct PomoPalette {
    let dark: Bool

    private func rgb(_ hex: Int) -> Color {
        Color(.sRGB, red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255)
    }

    var ink: Color { rgb(dark ? 0xF2F2F4 : 0x1A1A1A) }
    var onInk: Color { rgb(dark ? 0x15171C : 0xF4F2EE) }
    var muted: Color { rgb(dark ? 0xA9ADB6 : 0x4A4740) }
    var field: Color { .white.opacity(dark ? 0.08 : 0.6) }
    var selected: Color { .white.opacity(dark ? 0.18 : 1) }
    var line: Color { dark ? .white.opacity(0.14) : ink.opacity(0.1) }
    var tint: Color { dark ? .white.opacity(0.1) : ink.opacity(0.06) }
    var invalid: Color { dark ? .white.opacity(0.14) : rgb(0xD8D4CB) }
    var danger: Color { rgb(dark ? 0xFF8A80 : 0xB3261E) }
    var accent: Color { rgb(dark ? 0xFF7A59 : 0xD9482B) }
    var glowOpacity: Double { dark ? 0.35 : 0.28 }
    var highlight: Color { .white.opacity(dark ? 0.14 : 0.7) }

    var glass: some View {
        GeometryReader { proxy in
            // Project the corners onto the prototype's 160-degree gradient axis.
            let angle = CGFloat.pi / 9
            let w = max(1, proxy.size.width), h = max(1, proxy.size.height)
            let length = w * sin(angle) + h * cos(angle)
            let dx = length * sin(angle) / (2 * w), dy = length * cos(angle) / (2 * h)
            LinearGradient(colors: dark
                ? [rgb(0x2E313A).opacity(0.8), rgb(0x1E2129).opacity(0.72)]
                : [.white.opacity(0.8), .white.opacity(0.68)],
                startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy),
                endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
        }
    }
}

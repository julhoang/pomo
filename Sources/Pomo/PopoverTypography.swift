import AppKit
import CoreText
import SwiftUI

/// The reference's bundled Inter font, registered only for this process.
@MainActor
enum PopoverTypography {
    private static let registered: Void = {
        let url = Bundle.main.url(forResource: "Inter", withExtension: "woff2", subdirectory: "Fonts")
            ?? Bundle.module.url(forResource: "Inter", withExtension: "woff2", subdirectory: "Fonts")
        if let url { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
    }()

    // Tabular countdowns of the same length have identical digit and colon counts.
    private static var lastMeasurement: (size: CGFloat, length: Int, width: CGFloat)?

    static func countdownWidth(_ text: String, fontSize: CGFloat) -> CGFloat {
        let length = text.utf8.count
        if let cached = lastMeasurement, cached.size == fontSize, cached.length == length {
            return cached.width
        }
        _ = registered
        let font = NSFont(name: "Inter-Regular_Light", size: fontSize) ?? .systemFont(ofSize: fontSize, weight: .light)
        let descriptor = font.fontDescriptor.addingAttributes([.featureSettings: [
            [NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType,
             NSFontDescriptor.FeatureKey.selectorIdentifier: kMonospacedNumbersSelector]
        ]])
        let tabular = NSFont(descriptor: descriptor, size: fontSize) ?? font
        let width = ceil((text as NSString).size(withAttributes: [.font: tabular]).width)
        lastMeasurement = (fontSize, length, width)
        return width
    }

    static func font(_ size: CGFloat, weight: Font.Weight) -> Font {
        _ = registered
        let name: String
        switch weight {
        case .light: name = "Inter-Regular_Light"
        case .medium: name = "Inter-Regular_Medium"
        case .semibold: name = "Inter-Regular_SemiBold"
        default: name = "Inter-Regular"
        }
        return .custom(name, fixedSize: size)
    }
}

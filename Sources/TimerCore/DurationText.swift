import Foundation

public enum DurationText {
    public static func expanded(_ seconds: Double) -> String {
        let value = Int(ceil(seconds)), h = value / 3600, m = value / 60 % 60, s = value % 60
        var parts: [String] = []
        if h > 0 { parts.append("\(h) hr") }
        if m > 0 { parts.append("\(m) min") }
        if s > 0 || value == 0 { parts.append("\(s) sec") }
        return parts.joined(separator: " ")
    }
    public static func compact(_ seconds: Double) -> String {
        let value = Int(seconds.rounded())
        let hours = value / 3600, minutes = value / 60 % 60, seconds = value % 60
        return (hours > 0 ? "\(hours)h" : "") + (minutes > 0 ? "\(minutes)m" : "")
            + (seconds > 0 || value == 0 ? "\(seconds)s" : "")
    }
}

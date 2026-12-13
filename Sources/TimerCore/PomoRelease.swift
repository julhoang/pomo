import Foundation

public struct PomoRelease: Codable {
    private struct Asset: Codable { let name: String }
    private let tag_name: String
    private let draft: Bool
    private let prerelease: Bool
    private let assets: [Asset]

    public var version: String {
        tag_name.hasPrefix("v") ? String(tag_name.dropFirst()) : tag_name
    }

    public func download(after installed: String) throws -> URL? {
        guard !draft, !prerelease else { return nil }
        func components(_ string: String) throws -> [Int] {
            let parts = string.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count == 3 else { throw URLError(.cannotParseResponse) }
            return try parts.map { part in
                guard part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(part)
                else { throw URLError(.cannotParseResponse) }
                return number
            }
        }
        guard try components(installed).lexicographicallyPrecedes(components(version)) else { return nil }
        guard assets.contains(where: { $0.name == "Pomo.dmg" }) else { throw URLError(.resourceUnavailable) }
        return URL(string: "https://github.com/julhoang/pomo/releases/download/\(tag_name)/Pomo.dmg")
    }
}

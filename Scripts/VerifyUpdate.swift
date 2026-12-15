import Foundation

@main
struct VerifyUpdate {
    static func main() throws {
        let data = FileHandle.standardInput.readDataToEndOfFile()
        let release = try JSONDecoder().decode(PomoRelease.self, from: data)
        guard CommandLine.arguments.count == 2,
              let url = try release.download(after: CommandLine.arguments[1]),
              try release.download(after: release.version) == nil else {
            throw URLError(.badServerResponse)
        }
        print(url.absoluteString)
    }
}

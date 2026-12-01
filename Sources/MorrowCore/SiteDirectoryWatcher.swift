import Foundation

extension SiteManager {
    public func watchDirectories() throws {
        while try scanDirectoriesIfEnabled() {
            Thread.sleep(forTimeInterval: 3)
        }
    }

    /// The CLI has no AppKit run loop to drain Foundation's autoreleased
    /// directory, JSON, and command objects. Release them after every scan.
    func scanDirectoriesIfEnabled() throws -> Bool {
        try autoreleasepool {
            guard try store.load().web.enabled else { return false }
            do {
                try refreshProjects()
            } catch {
                FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            }
            return true
        }
    }
}

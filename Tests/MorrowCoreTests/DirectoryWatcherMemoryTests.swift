import Darwin
import Foundation
import XCTest
@testable import MorrowCore

final class DirectoryWatcherMemoryTests: XCTestCase {
    func testRepeatedScansReleaseTemporaryAllocationsAndDetectNewFolders() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Morrow memory \(UUID())")
        let projects = root.appendingPathComponent("projects")
        try FileManager.default.createDirectory(at: projects, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for index in 0..<28 {
            try FileManager.default.createDirectory(at: projects.appendingPathComponent("project-\(index)"), withIntermediateDirectories: true)
        }
        let store = StateStore(root: root.appendingPathComponent("state"))
        let manager = SiteManager(store: store, runner: MemoryWatcherRunner())
        try manager.park(projects.path)
        try store.update {
            $0.web.enabled = true
            $0.web.caddyPath = "/fixture/caddy"
            $0.web.dnsmasqPath = "/fixture/dnsmasq"
        }
        let web = try store.load().web
        try FileManager.default.createDirectory(at: manager.base, withIntermediateDirectories: true)
        try manager.caddyConfiguration(web).write(to: manager.configurationURL, atomically: true, encoding: .utf8)
        try manager.dnsConfiguration(web).write(to: manager.dnsConfigurationURL, atomically: true, encoding: .utf8)
        for _ in 0..<20 { XCTAssertTrue(try manager.scanDirectoriesIfEnabled()) }
        let before = allocatedBytes()
        for _ in 0..<1_000 { XCTAssertTrue(try manager.scanDirectoriesIfEnabled()) }
        let after = allocatedBytes()
        let growth = after > before ? after - before : 0
        print("Directory watcher heap growth over 1000 scans: \(growth) bytes")
        XCTAssertLessThan(growth, 8 * 1_024 * 1_024)

        try FileManager.default.createDirectory(at: projects.appendingPathComponent("new-project"), withIntermediateDirectories: true)
        XCTAssertTrue(try manager.scanDirectoriesIfEnabled())
        XCTAssertTrue(try store.load().web.sites.contains { $0.domain == "new-project.test" })
        try store.update { $0.web.enabled = false }
        XCTAssertFalse(try manager.scanDirectoriesIfEnabled())
    }

    private func allocatedBytes() -> Int {
        var statistics = malloc_statistics_t()
        malloc_zone_statistics(nil, &statistics)
        return statistics.size_in_use
    }
}

private struct MemoryWatcherRunner: CommandRunning {
    func run(_ executable: String, _ arguments: [String], environment: [String: String]) throws -> CommandResult {
        // No commands or server jobs are executed by this regression fixture.
        CommandResult(status: 0, output: "state = running\npid = \(getpid())")
    }
}

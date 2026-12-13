import Foundation
import NonSleepCore
import Testing

@testable import NonSleepSystem

@Suite(.serialized)
struct PowerAssertionControllerTests {
    private static let expectedTypes: [KeepAwakeTarget: String] = [
        .display: "PreventUserIdleDisplaySleep",
        .system: "PreventUserIdleSystemSleep",
        .disk: "PreventDiskIdle",
    ]

    private static func makeController() -> (PowerAssertionController, String) {
        let name = "NonSleep-test-\(UUID().uuidString)"
        return (PowerAssertionController(namePrefix: name), name)
    }

    private static func pmsetAssertions() throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g", "assertions"]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    private static func isListed(_ output: String, type: String, name: String) -> Bool {
        let pid = ProcessInfo.processInfo.processIdentifier
        return output.split(separator: "\n").contains {
            $0.contains("pid \(pid)(") && $0.contains(type) && $0.contains(name)
        }
    }

    @Test func applyShowsEachAssertionInPmsetAndReleaseAllRemovesThem() throws {
        let (controller, name) = Self.makeController()
        defer { controller.releaseAll() }

        try controller.apply([.display, .system, .disk])
        let held = try Self.pmsetAssertions()
        for (target, type) in Self.expectedTypes {
            #expect(Self.isListed(held, type: type, name: "\(name) \(target.rawValue)"))
        }

        controller.releaseAll()
        let released = try Self.pmsetAssertions()
        #expect(!released.contains(name))
        #expect(controller.heldTargets.isEmpty)
    }

    @Test func applyReleasesAndCreatesOnlyTheDifference() throws {
        let (controller, _) = Self.makeController()
        defer { controller.releaseAll() }

        try controller.apply([.display, .system])
        let displayID = try #require(controller.assertionID(for: .display))
        let systemID = try #require(controller.assertionID(for: .system))

        try controller.apply([.system, .disk])
        #expect(controller.heldTargets == [.system, .disk])
        #expect(controller.assertionID(for: .display) == nil)
        #expect(controller.assertionID(for: .system) == systemID)
        let diskID = try #require(controller.assertionID(for: .disk))
        #expect(diskID != displayID)
    }

    @Test func reapplyingTheSameSetKeepsTheSameAssertions() throws {
        let (controller, _) = Self.makeController()
        defer { controller.releaseAll() }

        try controller.apply([.display, .disk])
        let before = [controller.assertionID(for: .display), controller.assertionID(for: .disk)]
        try controller.apply([.display, .disk])
        #expect([controller.assertionID(for: .display), controller.assertionID(for: .disk)] == before)
    }

    @Test func lidClosedIsIgnored() throws {
        let (controller, _) = Self.makeController()
        defer { controller.releaseAll() }

        try controller.apply([.lidClosed])
        #expect(controller.heldTargets.isEmpty)
        try controller.apply([.lidClosed, .system])
        #expect(controller.heldTargets == [.system])
    }

    @Test func deinitReleasesAssertions() throws {
        let name: String
        do {
            let (controller, controllerName) = Self.makeController()
            name = controllerName
            try withExtendedLifetime(controller) {
                try controller.apply([.display, .system, .disk])
                #expect(try Self.pmsetAssertions().contains(name))
            }
        }
        #expect(!(try Self.pmsetAssertions().contains(name)))
    }
}

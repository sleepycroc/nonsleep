import Foundation
import IOKit.pwr_mgt
import NonSleepCore

public enum PowerAssertionError: Error, Equatable, Sendable {
    case creationFailed(target: KeepAwakeTarget, status: Int32)
}

/// Holds IOKit power assertions for the display, system, and disk targets.
/// `lidClosed` is not an assertion-based target and is ignored here.
public final class PowerAssertionController: @unchecked Sendable {
    private let namePrefix: String
    private let lock = NSLock()
    private var assertions: [KeepAwakeTarget: IOPMAssertionID] = [:]

    public init(namePrefix: String = "NonSleep") {
        self.namePrefix = namePrefix
    }

    deinit {
        releaseAll()
    }

    /// Targets whose assertion is currently held.
    public var heldTargets: Set<KeepAwakeTarget> {
        lock.withLock { Set(assertions.keys) }
    }

    /// The IOKit assertion id held for `target`, if any.
    public func assertionID(for target: KeepAwakeTarget) -> UInt32? {
        lock.withLock { assertions[target] }
    }

    /// Creates and releases only the difference between the held and requested targets.
    public func apply(_ targets: Set<KeepAwakeTarget>) throws {
        try lock.withLock {
            let desired = targets.filter { Self.assertionType(for: $0) != nil }
            for target in assertions.keys where !desired.contains(target) {
                if let id = assertions.removeValue(forKey: target) {
                    IOPMAssertionRelease(id)
                }
            }
            for target in desired.sorted(by: { $0.rawValue < $1.rawValue }) where assertions[target] == nil {
                guard let type = Self.assertionType(for: target) else { continue }
                var id = IOPMAssertionID(0)
                let status = IOPMAssertionCreateWithName(
                    type as CFString,
                    IOPMAssertionLevel(kIOPMAssertionLevelOn),
                    "\(namePrefix) \(target.rawValue)" as CFString,
                    &id
                )
                guard status == kIOReturnSuccess else {
                    throw PowerAssertionError.creationFailed(target: target, status: status)
                }
                assertions[target] = id
            }
        }
    }

    public func releaseAll() {
        lock.withLock {
            for id in assertions.values {
                IOPMAssertionRelease(id)
            }
            assertions.removeAll()
        }
    }

    /// The `kIOPMAssertionType*` macros are not importable, so the string values are spelled out.
    private static func assertionType(for target: KeepAwakeTarget) -> String? {
        switch target {
        case .display: "PreventUserIdleDisplaySleep"
        case .system: "PreventUserIdleSystemSleep"
        case .disk: "PreventDiskIdle"
        case .lidClosed: nil
        }
    }
}

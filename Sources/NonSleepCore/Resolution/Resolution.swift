import Foundation

public enum TargetSource: Hashable, Sendable {
    case manual
    case rule(UUID)
}

public struct Resolution: Hashable, Sendable {
    public var sources: [KeepAwakeTarget: Set<TargetSource>]

    public init(sources: [KeepAwakeTarget: Set<TargetSource>] = [:]) {
        self.sources = sources
    }

    public var targets: Set<KeepAwakeTarget> { Set(sources.keys) }
}

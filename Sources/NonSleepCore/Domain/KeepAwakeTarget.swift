public enum KeepAwakeTarget: String, Codable, CaseIterable, Hashable, Sendable {
    case display
    case system
    case lidClosed
    case disk
}

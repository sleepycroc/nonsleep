public struct NonSleepConfig: Codable, Hashable, Sendable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int
    public var rules: [Rule]
    public var manual: ManualSession?
    public var autoPause: AutoPause?
    public var manualDefaultTargets: Set<KeepAwakeTarget>
    public var batteryFloorPercent: Int

    public init(
        rules: [Rule] = [],
        manual: ManualSession? = nil,
        autoPause: AutoPause? = nil,
        manualDefaultTargets: Set<KeepAwakeTarget> = [.display, .system],
        batteryFloorPercent: Int = 20
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.rules = rules
        self.manual = manual
        self.autoPause = autoPause
        self.manualDefaultTargets = manualDefaultTargets
        self.batteryFloorPercent = batteryFloorPercent
    }
}

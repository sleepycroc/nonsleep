import Testing

@testable import NonSleepCore

struct SafetyPolicyTests {
    private let floor = 20
    private let lid: Set<KeepAwakeTarget> = [.lidClosed, .display, .system]

    private func evaluate(
        _ targets: Set<KeepAwakeTarget>? = nil,
        onBattery: Bool = true,
        percent: Int? = 80,
        thermal: ThermalLevel = .nominal
    ) -> SafetyVerdict {
        SafetyPolicy.evaluate(
            targets: targets ?? lid,
            power: PowerSnapshot(isOnBattery: onBattery, batteryPercent: percent, thermal: thermal),
            batteryFloorPercent: floor
        )
    }

    @Test func blocksLidAtExactFloor() {
        let verdict = evaluate(percent: floor)
        #expect(verdict.blockedReason == .lowBattery(percent: floor))
        #expect(verdict.allowed == [.display, .system])
    }

    @Test func allowsLidOneAboveFloor() {
        let verdict = evaluate(percent: floor + 1)
        #expect(verdict.blockedReason == nil)
        #expect(verdict.allowed == lid)
    }

    @Test func blocksLidBelowFloor() {
        #expect(evaluate(percent: 5).blockedReason == .lowBattery(percent: 5))
    }

    @Test func chargingNeverBlocksForBattery() {
        let verdict = evaluate(onBattery: false, percent: 1)
        #expect(verdict.blockedReason == nil)
        #expect(verdict.allowed == lid)
    }

    @Test func unknownPercentNeverBlocks() {
        let verdict = evaluate(percent: nil)
        #expect(verdict.blockedReason == nil)
        #expect(verdict.allowed == lid)
    }

    @Test(arguments: ThermalLevel.allCases)
    func thermalBlocksFromSeriousUp(level: ThermalLevel) {
        let verdict = evaluate(onBattery: false, percent: 100, thermal: level)
        if level >= .serious {
            #expect(verdict.blockedReason == .thermal(level))
            #expect(verdict.allowed == [.display, .system])
        } else {
            #expect(verdict.blockedReason == nil)
            #expect(verdict.allowed == lid)
        }
    }

    @Test func thermalReasonWinsOverLowBattery() {
        let verdict = evaluate(percent: 5, thermal: .critical)
        #expect(verdict.blockedReason == .thermal(.critical))
    }

    @Test func lidNotRequestedIsNeverBlocked() {
        let targets: Set<KeepAwakeTarget> = [.display, .disk]
        let verdict = evaluate(targets, percent: 1, thermal: .critical)
        #expect(verdict.blockedReason == nil)
        #expect(verdict.allowed == targets)
    }

    @Test func blockingLeavesOtherTargetsUntouched() {
        let verdict = evaluate(Set(KeepAwakeTarget.allCases), percent: 1)
        #expect(verdict.allowed == [.display, .system, .disk])
    }
}

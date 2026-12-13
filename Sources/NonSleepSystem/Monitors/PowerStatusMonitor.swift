import Foundation
import IOKit.ps
import NonSleepCore

/// Reports power source, internal battery level, and thermal state, and calls back when any of them changes.
@MainActor
public final class PowerStatusMonitor {
    /// Called on the main actor with the new snapshot whenever it differs from the last one reported.
    public var onChange: ((PowerSnapshot) -> Void)?

    /// Retained by the IOPS run loop source context; holds the monitor weakly so a monitor that was never stopped is never dereferenced.
    private final class CallbackBox {
        weak var monitor: PowerStatusMonitor?
    }

    private var runLoopSource: CFRunLoopSource?
    private var callbackBox: Unmanaged<CallbackBox>?
    private var thermalObserver: NSObjectProtocol?
    private var lastSnapshot: PowerSnapshot?

    public init() {}

    public nonisolated static func current() -> PowerSnapshot {
        let (isOnBattery, percent) = batteryStatus()
        return PowerSnapshot(isOnBattery: isOnBattery, batteryPercent: percent, thermal: thermalLevel())
    }

    public func start() {
        guard runLoopSource == nil else { return }
        lastSnapshot = Self.current()

        let box = CallbackBox()
        box.monitor = self
        let context = Unmanaged.passRetained(box)
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue().monitor?.refresh()
            }
        }, context.toOpaque())?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = source
            callbackBox = context
        } else {
            context.release()
        }

        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    public func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        callbackBox?.release()
        callbackBox = nil
        if let observer = thermalObserver {
            NotificationCenter.default.removeObserver(observer)
            thermalObserver = nil
        }
    }

    private func refresh() {
        let snapshot = Self.current()
        guard snapshot != lastSnapshot else { return }
        lastSnapshot = snapshot
        onChange?(snapshot)
    }

    private nonisolated static func batteryStatus() -> (isOnBattery: Bool, percent: Int?) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return (false, nil) }
        let providing = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?
        let isOnBattery = providing == kIOPSBatteryPowerValue

        let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] ?? []
        for source in sources {
            guard
                let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let capacity = description[kIOPSCurrentCapacityKey] as? Int,
                let maxCapacity = description[kIOPSMaxCapacityKey] as? Int,
                maxCapacity > 0
            else { continue }
            return (isOnBattery, min(100, max(0, capacity * 100 / maxCapacity)))
        }
        return (isOnBattery, nil)
    }

    private nonisolated static func thermalLevel() -> ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        // Treat states this build does not know about as the most severe.
        @unknown default: .critical
        }
    }
}

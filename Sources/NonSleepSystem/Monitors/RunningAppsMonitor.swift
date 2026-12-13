import AppKit

/// Tracks the bundle IDs of running applications via NSWorkspace launch/terminate notifications.
@MainActor
public final class RunningAppsMonitor {
    /// Called with the full current set whenever an application launches or terminates.
    public var onChange: ((Set<String>) -> Void)?

    private var observers: [NSObjectProtocol] = []

    public init() {}

    /// Bundle IDs of the applications running right now.
    public var current: Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    public func start() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        observers = [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification]
            .map { name in
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.notifyChange() }
                }
            }
    }

    public func stop() {
        let center = NSWorkspace.shared.notificationCenter
        observers.forEach(center.removeObserver)
        observers = []
    }

    private func notifyChange() {
        onChange?(current)
    }
}

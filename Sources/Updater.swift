#if PERCH_DIRECT
import Combine
import Foundation
import Sparkle

/// The direct download uses Sparkle's daily schedule and stored preferences.
final class Updater: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = Updater()

    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
    private var sparkle: SPUUpdater { controller.updater }
    private var subscriptions = Set<AnyCancellable>()
    private var hasPerchedWindows: () -> Bool = { true }
    private var stagedInstall: (() -> Void)?
    @Published private var install = AutomaticInstall.idle

    func start(hasPerchedWindows: @escaping () -> Bool) {
        self.hasPerchedWindows = hasPerchedWindows
        sparkle.publisher(for: \.automaticallyDownloadsUpdates).sink { [weak self] _ in
            self?.objectWillChange.send()
            self?.perchesDidChange()
        }.store(in: &subscriptions)
        sparkle.publisher(for: \.canCheckForUpdates).sink { [weak self] _ in
            self?.objectWillChange.send()
        }.store(in: &subscriptions)
        controller.startUpdater()
    }

    var automaticallyInstallsUpdates: Bool {
        get { sparkle.automaticallyDownloadsUpdates }
        set {
            if newValue && !sparkle.automaticallyChecksForUpdates {
                sparkle.automaticallyChecksForUpdates = true
            }
            sparkle.automaticallyDownloadsUpdates = newValue
        }
    }

    var isWaitingForUnperch: Bool { install == .waitingForUnperch }
    var isRestartingForUpdate: Bool { install == .restarting }
    var canCheckForUpdates: Bool { isWaitingForUnperch || sparkle.canCheckForUpdates }

    static func checkForUpdates() {
        let updater = shared
        if updater.isWaitingForUnperch {
            updater.continueStagedInstall(manualCheck: true)
        } else if !updater.showUpdateIfInProgress() && updater.sparkle.canCheckForUpdates {
            updater.sparkle.checkForUpdates()
        }
    }

    /// Raise the existing alert or progress window, including the initial
    /// feed check, before Sparkle has decided whether there is an update.
    func showUpdateIfInProgress() -> Bool {
        guard sparkle.sessionInProgress, sparkle.canCheckForUpdates else { return false }
        controller.userDriver.showUpdateInFocus()
        return true
    }

    func perchesDidChange() { continueStagedInstall(manualCheck: false) }

    private func continueStagedInstall(manualCheck: Bool) {
        guard let handler = stagedInstall,
              let next = install.handoff(hasPerches: hasPerchedWindows(),
                                         enabled: automaticallyInstallsUpdates,
                                         manualCheck: manualCheck) else { return }
        stagedInstall = nil
        install = next
        handler()
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock handler: @escaping () -> Void) -> Bool {
        // Leave critical alerts to Sparkle when someone is using a perch.
        guard automaticallyInstallsUpdates,
              !(item.isCriticalUpdate && hasPerchedWindows()) else { return false }
        install = .waitingForUnperch
        stagedInstall = handler
        perchesDidChange()
        return true
    }

    func updaterShouldRelaunchApplication(_ updater: SPUUpdater) -> Bool {
        let allowed = install.allowsRelaunch(hasPerches: hasPerchedWindows(), enabled: automaticallyInstallsUpdates)
        // Sparkle can go straight from an aborted critical install to its alert
        // without a cycle-finished callback between them.
        if !allowed && isRestartingForUpdate { install = .idle }
        return allowed
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
                 error: (any Error)?) {
        let showStagedUpdate = install == .returningToSparkle(manualCheck: true)
        stagedInstall = nil
        install = .idle
        if showStagedUpdate { updater.checkForUpdates() }
    }
}
#endif

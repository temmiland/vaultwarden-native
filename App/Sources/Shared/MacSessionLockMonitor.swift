#if os(macOS)
    import AppFeature
    import AppKit

    /// Locks the vault when the Mac sleeps, its screen is locked or another user session takes over,
    /// and keeps the timeout running while no window is open. The main window cannot do the latter: it
    /// can be closed while the app stays in the menu bar.
    @MainActor
    final class MacSessionLockMonitor {
        private weak var model: VaultwardenAppModel?
        private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
        private var timer: Timer?

        init(
            model: VaultwardenAppModel,
            workspaceCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
            distributedCenter: NotificationCenter = DistributedNotificationCenter.default(),
            appCenter: NotificationCenter = .default,
            timeoutCheckInterval: TimeInterval = 30
        ) {
            self.model = model
            observe(NSWorkspace.willSleepNotification, in: workspaceCenter) { await $0.secureForScreenLock() }
            observe(NSWorkspace.sessionDidResignActiveNotification, in: workspaceCenter) { await $0.secureForScreenLock() }
            // Not a documented constant. If it ever disappears, sleep and the timeout still lock.
            observe(.init("com.apple.screenIsLocked"), in: distributedCenter) { await $0.secureForScreenLock() }
            observe(NSApplication.didResignActiveNotification, in: appCenter) {
                await $0.scenePhaseChanged(to: AppScenePhase.inactive)
            }
            observe(NSApplication.didBecomeActiveNotification, in: appCenter) {
                await $0.scenePhaseChanged(to: AppScenePhase.active)
            }
            let timer = Timer(timeInterval: timeoutCheckInterval, repeats: true) { [weak self] _ in
                Task { @MainActor in await self?.model?.applyPendingTimeoutAction() }
            }
            timer.tolerance = timeoutCheckInterval / 3
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }

        func stop() {
            for observer in observers { observer.center.removeObserver(observer.token) }
            observers = []
            timer?.invalidate()
            timer = nil
        }

        private func observe(
            _ name: Notification.Name,
            in center: NotificationCenter,
            _ action: @escaping @MainActor @Sendable (VaultwardenAppModel) async -> Void
        ) {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let model = self?.model else { return }
                    await action(model)
                }
            }
            observers.append((center, token))
        }
    }

    private extension VaultwardenAppModel {
        /// Also stops an unlock or first sign-in that has not finished yet. It would otherwise open the
        /// vault behind the lock screen. A sign-in waiting at the Touch ID question still shows as
        /// signed out or locked here, although its key and the AutoFill grant already exist.
        func secureForScreenLock() async {
            switch state {
            case .unlocked, .preparingSession, .unlocking, .signedOut, .locked: await lockNow()
            case .restoring, .securityRecovery: break
            }
        }
    }
#endif

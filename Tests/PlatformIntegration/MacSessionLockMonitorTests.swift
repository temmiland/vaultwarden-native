#if os(macOS)
    import AppFeature
    import AppKit
    import Data
    import Domain
    import XCTest

    /// Private notification centers stand in for the system ones; no test locks or sleeps the Mac.
    @MainActor
    final class MacSessionLockMonitorTests: XCTestCase {
        private let workspace = NotificationCenter()
        private let distributed = NotificationCenter()
        private let app = NotificationCenter()

        func testSleepLocksTheVault() async throws {
            try await assertLocks { workspace.post(name: NSWorkspace.willSleepNotification, object: nil) }
        }

        func testScreenLockLocksTheVault() async throws {
            try await assertLocks { distributed.post(name: .init("com.apple.screenIsLocked"), object: nil) }
        }

        func testSwitchingTheUserLocksTheVault() async throws {
            try await assertLocks {
                workspace.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
            }
        }

        func testScreenLockStopsAnUnlockThatHasNotFinished() async throws {
            let fixture = try IntegrationAssembly()
            defer { fixture.cleanUp() }
            let model = fixture.composition.makeModel()
            await model.start()
            try await fixture.beginReturningUnlock()
            let scope = try XCTUnwrap(fixture.store.loadSession()).scope
            let epoch = try fixture.store.returningUnlockEpoch(requiringScope: scope)
            await waitUntil("Unlock is in progress") {
                if case .unlocking = model.state { return true }
                return false
            }
            let monitor = makeMonitor(model)
            defer { monitor.stop() }
            distributed.post(name: .init("com.apple.screenIsLocked"), object: nil)
            await waitUntil("The unfinished unlock is locked") { model.state.lockedAccount != nil }
            let locked = await fixture.composition.authRepository.currentSnapshot()
            XCTAssertEqual(locked.state, try .locked(fixture.account))
            // The unlock service refuses to hand over a result that started under an older epoch.
            XCTAssertNotEqual(try fixture.store.returningUnlockEpoch(requiringScope: scope), epoch)
        }

        /// A sign-in waiting at the Touch ID question shows as locked, but its key already exists.
        func testScreenLockInvalidatesASignInThatStillShowsAsLocked() async throws {
            let fixture = try IntegrationAssembly()
            defer { fixture.cleanUp() }
            try fixture.saveReturningAccount()
            _ = try await fixture.composition.authCommands.restore()
            let model = fixture.composition.makeModel()
            await model.start()
            await waitUntil("The returning account is locked") { model.state.lockedAccount != nil }
            let scope = try XCTUnwrap(fixture.store.loadSession()).scope
            let epoch = try fixture.store.returningUnlockEpoch(requiringScope: scope)
            let monitor = makeMonitor(model)
            defer { monitor.stop() }
            distributed.post(name: .init("com.apple.screenIsLocked"), object: nil)
            for _ in 0 ..< 500 {
                if try fixture.store.returningUnlockEpoch(requiringScope: scope) != epoch { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertNotEqual(try fixture.store.returningUnlockEpoch(requiringScope: scope), epoch)
            await waitUntil("The account stays locked") { model.state.lockedAccount != nil }
        }

        func testScreenLockWithoutAnAccountStaysSignedOut() async throws {
            let files = IntegrationFileLifecycle(), fixture = try IntegrationAssembly(files: files)
            defer { fixture.cleanUp() }
            let model = fixture.composition.makeModel()
            await model.start()
            await waitUntil("Signed out") { model.state.isSignedOut }
            let cleanups = files.events.count
            let monitor = makeMonitor(model)
            defer { monitor.stop() }
            distributed.post(name: .init("com.apple.screenIsLocked"), object: nil)
            for _ in 0 ..< 500 where files.events.count == cleanups { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertGreaterThan(files.events.count, cleanups, "The screen lock reached the model")
            await waitUntil("Still signed out") { model.state.isSignedOut && !model.isPerformingSecurityAction }
        }

        func testLeavingTheAppStartsTheTimeoutThatTheTimerApplies() async throws {
            let fixture = try IntegrationAssembly()
            defer { fixture.cleanUp() }
            try DefaultVaultTimeoutSettingsRepository(userDefaults: fixture.defaults)
                .save(VaultTimeoutPreference(duration: .immediately))
            try await fixture.beginReturningUnlock()
            let session = try fixture.session()
            let model = fixture.composition.makeModel()
            await model.start()
            await fixture.composition.accept(session, into: model)
            XCTAssertEqual(model.session?.id, session.id)
            let monitor = makeMonitor(model, timeoutCheckInterval: 0.05)
            defer { monitor.stop() }
            app.post(name: NSApplication.didResignActiveNotification, object: nil)
            await waitUntil("The vault is locked") { model.state.lockedAccount == session.account }
        }

        private func assertLocks(_ post: () -> Void) async throws {
            let fixture = try IntegrationAssembly()
            defer { fixture.cleanUp() }
            try await fixture.beginReturningUnlock()
            let session = try fixture.session()
            let model = fixture.composition.makeModel()
            await model.start()
            await fixture.composition.accept(session, into: model)
            XCTAssertEqual(model.session?.id, session.id)
            let monitor = makeMonitor(model)
            defer { monitor.stop() }
            post()
            await waitUntil("The vault is locked") { model.state.lockedAccount == session.account }
            XCTAssertNil(model.session)
            XCTAssertThrowsError(try session.checkAccess())
        }

        private func makeMonitor(
            _ model: VaultwardenAppModel, timeoutCheckInterval: TimeInterval = 30
        ) -> MacSessionLockMonitor {
            MacSessionLockMonitor(
                model: model, workspaceCenter: workspace, distributedCenter: distributed, appCenter: app,
                timeoutCheckInterval: timeoutCheckInterval
            )
        }
    }
#endif

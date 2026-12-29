import SwiftUI
import UIKit

@main
@MainActor
struct VaultwardenIOSApp: App {
    @State private var startup = AppStartup.load()
    private let privacyShield = PrivacyShield()

    var body: some Scene {
        WindowGroup {
            AppStartupRootView(startup: startup)
        }
    }
}

/// Covers every scene whenever it isn't frontmost.
///
/// iOS snapshots the scene for the app switcher at exactly that moment, and the snapshot is
/// written to disk. Without this, the user's vault list - names, usernames, and whatever detail
/// screen was open - ends up in a cached image outside the app's control.
///
/// A separate window, because a cover inside the SwiftUI view tree stays below presented sheets,
/// dialogs and alerts. It never becomes the key window, so text fields keep their focus.
@MainActor
private final class PrivacyShield: NSObject {
    private var windows: [String: UIWindow] = [:]

    override init() {
        super.init()
        let center = NotificationCenter.default
        // A scene can connect without becoming active, for example when launched in the background.
        for name in [UIScene.willConnectNotification, UIScene.willDeactivateNotification] {
            center.addObserver(self, selector: #selector(cover), name: name, object: nil)
        }
        for name in [UIScene.didActivateNotification, UIScene.didDisconnectNotification] {
            center.addObserver(self, selector: #selector(uncover), name: name, object: nil)
        }
    }

    @objc private func cover(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene else { return }
        let id = scene.session.persistentIdentifier
        guard windows[id] == nil else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: PrivacyShieldView())
        window.isHidden = false
        windows[id] = window
    }

    @objc private func uncover(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene else { return }
        windows.removeValue(forKey: scene.session.persistentIdentifier)?.isHidden = true
    }
}

/// Opaque on purpose: a blur material still lets the colors and shapes underneath show through.
private struct PrivacyShieldView: View {
    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)
            VStack(spacing: 20) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 96, height: 96)
                    .background(.tint.opacity(0.15), in: Circle())
                Text(verbatim: "Vaultwarden")
                    .font(.title2.weight(.semibold))
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

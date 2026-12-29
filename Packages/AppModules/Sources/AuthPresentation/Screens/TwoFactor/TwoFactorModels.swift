import Foundation

struct TwoFactorState {
    let availableProviders: [Int]
    var code: String = ""
    var isLoading: Bool = false
    var errorMessage: String?

    /// The 2FA providers the server offered, in the same order it returned them.
    var providers: [TwoFactorProviderType] {
        availableProviders.compactMap(TwoFactorProviderType.init(rawValue:))
    }

    /// False when the account only has two-step methods this app cannot complete.
    var acceptsAuthenticatorCode: Bool { providers.contains { $0.isSupported } }
}

enum TwoFactorAction: Equatable {
    case codeChanged(String)
}

enum TwoFactorEffect: Equatable {
    case submitTapped
    case cancelTapped
}

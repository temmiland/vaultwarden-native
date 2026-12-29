#if os(macOS)
    import Foundation
    import Security

    /// Earlier macOS builds wrote every item to the file-based login keychain. Those copies stay
    /// readable there after the switch to the data protection keychain, so they have to be deleted.
    /// They are not migrated: the user signs in again and fresh items get the intended protection.
    public struct LegacyFileKeychainCleanup: Sendable {
        /// File-based deletion may remove one match per call. The bound only prevents an endless loop.
        static let maximumItemsPerService = 64

        private let deleteNext: @Sendable (String) -> OSStatus

        public init() {
            self.init { service in
                SecItemDelete([
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: service,
                    kSecUseDataProtectionKeychain as String: false,
                ] as CFDictionary)
            }
        }

        init(deleteNext: @escaping @Sendable (String) -> OSStatus) { self.deleteNext = deleteNext }

        /// Tries every service even if one fails. Safe to repeat on each launch.
        public func removeItems(services: [String]) throws {
            var firstFailure: OSStatus?
            for service in services where !service.isEmpty {
                var status = errSecSuccess
                var remaining = Self.maximumItemsPerService
                while status == errSecSuccess, remaining > 0 {
                    status = deleteNext(service)
                    remaining -= 1
                }
                if status != errSecItemNotFound { firstFailure = firstFailure ?? status }
            }
            if let firstFailure { throw KeychainStoreError.operationFailed(status: firstFailure) }
        }
    }
#endif

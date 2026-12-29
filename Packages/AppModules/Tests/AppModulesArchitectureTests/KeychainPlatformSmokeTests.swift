import Foundation
@testable import SecurityStorage
import Testing

/// Port of the existing Core smoke: synthetic UUID key in the same test-only service, never
/// signed-in data. This checks this Mac's Keychain API, not signed App Group/device entitlements.
@Suite
struct KeychainPlatformSmokeTests {
    @Test
    func realKeychainAddUpdateReadAndDeleteRoundTrip() throws {
        // An unsigned test process has no access to the data protection keychain.
        let keychain = DefaultKeychainStore(
            service: "land.temmi.vaultwarden-macos.tests",
            systemAccess: SystemKeychainAccess(implementation: .legacyFileBased)
        )
        let key = "test-\(UUID().uuidString)"
        defer { try? keychain.remove(key) }
        #expect(throws: KeychainStoreError.notFound) { _ = try keychain.read(key) }
        try keychain.write(Data("fixture-secret".utf8), for: key)
        #expect(try keychain.read(key) == Data("fixture-secret".utf8))
        try keychain.write(Data("fixture-updated".utf8), for: key)
        #expect(try keychain.read(key) == Data("fixture-updated".utf8))
        try keychain.remove(key)
        #expect(throws: KeychainStoreError.notFound) { _ = try keychain.read(key) }
    }

    #if os(macOS)
        /// The production store must fail here. A silent fallback would put keys into the login keychain.
        @Test
        func productionStoreNeverFallsBackToTheFileBasedKeychain() throws {
            let service = "land.temmi.vaultwarden-macos.tests." + UUID().uuidString
            let production = DefaultKeychainStore(service: service)
            #expect(throws: KeychainStoreError.missingEntitlement) {
                try production.write(Data("synthetic".utf8), for: "a")
            }
            let legacy = DefaultKeychainStore(
                service: service, systemAccess: SystemKeychainAccess(implementation: .legacyFileBased)
            )
            #expect(throws: KeychainStoreError.notFound) { _ = try legacy.read("a") }
        }
    #endif
}

import Foundation
import Security
@testable import SecurityStorage
import Testing

@Suite
struct KeychainStoreTests {
    @Test
    func existingItemsAreUpdatedWithoutUsingAdd() throws {
        let access = RecordingKeychainAccess(initialValue: Data("old".utf8), updateStatus: errSecSuccess)
        let store = DefaultKeychainStore(service: "tests", systemAccess: access)

        try store.write(Data("new".utf8), for: "token")

        #expect(access.value == Data("new".utf8))
        #expect(access.updateCalls == 1)
        #expect(access.addCalls == 0)
        #expect(access.removeCalls == 0)
    }

    @Test
    func failedUpdatePreservesTheExistingValue() {
        let access = RecordingKeychainAccess(initialValue: Data("old".utf8), updateStatus: errSecAuthFailed)
        let store = DefaultKeychainStore(service: "tests", systemAccess: access)

        #expect(throws: KeychainStoreError.authenticationFailed) {
            try store.write(Data("new".utf8), for: "token")
        }
        #expect(access.value == Data("old".utf8))
        #expect(access.addCalls == 0)
        #expect(access.removeCalls == 0)
    }

    @Test
    func missingItemsAreAddedAfterTheUpdateMiss() throws {
        let access = RecordingKeychainAccess(initialValue: nil, updateStatus: errSecItemNotFound)
        let store = DefaultKeychainStore(service: "tests", systemAccess: access)

        try store.write(Data("new".utf8), for: "token", protection: .biometryGated)

        #expect(access.value == Data("new".utf8))
        #expect(access.updateCalls == 1)
        #expect(access.addCalls == 1)
        #expect(access.lastProtection == .biometryGated)
    }

    @Test(arguments: [
        (errSecItemNotFound, KeychainStoreError.notFound),
        (errSecUserCanceled, .interactionCancelled),
        (errSecAuthFailed, .authenticationFailed),
        (errSecMissingEntitlement, .missingEntitlement),
        (errSecDecode, .decodeFailed),
    ])
    func readsClassifyRecoverableSecurityErrors(status: OSStatus, expected: KeychainStoreError) {
        let access = RecordingKeychainAccess(initialValue: nil, readStatus: status)
        let store = DefaultKeychainStore(service: "tests", systemAccess: access)

        #expect(throws: expected) { _ = try store.read("token") }
    }

    @Test
    func successfulReadWithoutDataIsClassifiedAsDecodeFailure() {
        let access = RecordingKeychainAccess(initialValue: nil, readStatus: errSecSuccess)
        let store = DefaultKeychainStore(service: "tests", systemAccess: access)

        #expect(throws: KeychainStoreError.decodeFailed) { _ = try store.read("token") }
    }

    @Test
    func productionQueriesNameTheDataProtectionKeychainAndLegacyOnesNeverDo() {
        let item = KeychainItem(service: "tests", account: "token", accessGroup: "TEAM.tests")
        let key = kSecUseDataProtectionKeychain as String
        #expect(SystemKeychainAccess().query(for: item)[key] as? Bool == true)
        #expect(SystemKeychainAccess(implementation: .legacyFileBased).query(for: item)[key] as? Bool == false)
    }

    #if os(macOS)
        @Test
        func legacyCleanupDeletesAllItemsAndReportsAFailureAfterTryingEveryService() throws {
            let items = LegacyItems(["private": 3, "shared": 2])
            let cleanup = LegacyFileKeychainCleanup { items.delete($0) }
            try cleanup.removeItems(services: ["private", "shared"])
            #expect(items.counts == ["private": 0, "shared": 0])

            let failing = LegacyItems(["shared": 1], failing: "private")
            let failingCleanup = LegacyFileKeychainCleanup { failing.delete($0) }
            #expect(throws: KeychainStoreError.operationFailed(status: errSecAuthFailed)) {
                try failingCleanup.removeItems(services: ["private", "shared"])
            }
            #expect(failing.counts == ["shared": 0])
        }

        /// Uses the real login keychain with a random synthetic service only.
        @Test
        func legacyCleanupRemovesRealFileBasedItemsOfItsServiceOnly() throws {
            let service = "land.temmi.vaultwarden-macos.tests." + UUID().uuidString
            let legacy = SystemKeychainAccess(implementation: .legacyFileBased)
            let store = DefaultKeychainStore(service: service, systemAccess: legacy)
            let other = DefaultKeychainStore(service: service + ".other", systemAccess: legacy)
            defer { try? store.remove("a"); try? store.remove("b"); try? other.remove("a") }
            for target in [store, other] { try target.write(Data("synthetic".utf8), for: "a") }
            try store.write(Data("synthetic".utf8), for: "b")

            try LegacyFileKeychainCleanup().removeItems(services: [service])

            #expect(throws: KeychainStoreError.notFound) { _ = try store.read("a") }
            #expect(throws: KeychainStoreError.notFound) { _ = try store.read("b") }
            #expect(try other.read("a") == Data("synthetic".utf8))
        }
    #endif

    @Test
    func inMemoryStoreMatchesMissingAndRoundTripSemantics() throws {
        let store = InMemoryKeychainStore()
        #expect(throws: KeychainStoreError.notFound) { _ = try store.read("token") }

        try store.write(Data("secret".utf8), for: "token")
        #expect(try store.read("token") == Data("secret".utf8))

        try store.remove("token")
        #expect(throws: KeychainStoreError.notFound) { _ = try store.read("token") }
    }
}

private final class LegacyItems: @unchecked Sendable {
    private(set) var counts: [String: Int]
    private let failing: String?

    init(_ counts: [String: Int], failing: String? = nil) { self.counts = counts; self.failing = failing }

    func delete(_ service: String) -> OSStatus {
        if service == failing { return errSecAuthFailed }
        guard let count = counts[service], count > 0 else { return errSecItemNotFound }
        counts[service] = count - 1
        return errSecSuccess
    }
}

private final class RecordingKeychainAccess: KeychainSystemAccess, @unchecked Sendable {
    private let lock = NSLock()
    private let configuredUpdateStatus: OSStatus
    private let configuredReadStatus: OSStatus?
    private(set) var value: Data?
    private(set) var updateCalls = 0
    private(set) var addCalls = 0
    private(set) var removeCalls = 0
    private(set) var lastProtection: KeychainProtection?

    init(initialValue: Data?, updateStatus: OSStatus = errSecSuccess, readStatus: OSStatus? = nil) {
        value = initialValue
        configuredUpdateStatus = updateStatus
        configuredReadStatus = readStatus
    }

    func update(_: KeychainItem, value: Data, protection: KeychainProtection) -> OSStatus {
        lock.lock()
        defer { lock.unlock() }
        updateCalls += 1
        lastProtection = protection
        guard configuredUpdateStatus == errSecSuccess else { return configuredUpdateStatus }
        self.value = value
        return errSecSuccess
    }

    func add(_: KeychainItem, value: Data, protection: KeychainProtection) -> OSStatus {
        lock.lock()
        defer { lock.unlock() }
        addCalls += 1
        lastProtection = protection
        self.value = value
        return errSecSuccess
    }

    func read(_: KeychainItem, authenticationContext _: KeychainAuthenticationContext?) -> KeychainReadResponse {
        lock.lock()
        defer { lock.unlock() }
        return KeychainReadResponse(
            status: configuredReadStatus ?? (value == nil ? errSecItemNotFound : errSecSuccess),
            data: value
        )
    }

    func remove(_: KeychainItem) -> OSStatus {
        lock.lock()
        defer { lock.unlock() }
        removeCalls += 1
        value = nil
        return errSecSuccess
    }
}

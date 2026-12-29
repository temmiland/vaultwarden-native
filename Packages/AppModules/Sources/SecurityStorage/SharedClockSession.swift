import Darwin
import Foundation

public enum SharedClockSessionError: Error, Sendable, Equatable {
    case unavailable
    case invalidState
    case systemFailure(Int32)
}

/// A comparison domain for persisted monotonic deadlines. A reboot always has to rotate it.
///
/// macOS: a kernel-held shared file lock proves that at least one participating process stayed
/// alive; losing every participant rotates the identifier before old grants can be read.
/// iOS: a lock held across suspension makes the system terminate the app (0xdead10cc), so the
/// identifier is bound to the system start instead. See `BootClockSessionRegistry` for its limits.
public enum SharedClockSession {
    #if os(iOS)
        private static let registry = BootClockSessionRegistry()
    #else
        private static let registry = SharedClockSessionRegistry()
    #endif

    public static func currentID(containerURL: URL) throws -> UUID {
        try registry.currentID(containerURL: containerURL)
    }
}

/// Separate instances model independent processes in tests; descriptors are retained for the
/// instance lifetime. The live singleton retains one anchor per entitled App Group.
final class SharedClockSessionRegistry: @unchecked Sendable {
    private struct Lease {
        let id: UUID
        let descriptor: Int32
    }

    private let mutex = NSLock()
    private var leases: [String: Lease] = [:]

    deinit { for lease in leases.values { close(lease.descriptor) } }

    func currentID(containerURL: URL) throws -> UUID {
        mutex.lock()
        defer { mutex.unlock() }
        guard containerURL.isFileURL else { throw SharedClockSessionError.unavailable }
        // Lock order: token-store lock -> this registry -> clock bootstrap lock. Nothing under
        // this lock acquires a token-store lock. It deliberately does not recurse into the
        // global process mutex used by CrossProcessFileLock.
        let lockFD = try acquireBootstrapLock(in: containerURL)
        defer { close(lockFD) } // also releases the lock

        let key = containerURL.standardizedFileURL.path
        let record = containerURL.appendingPathComponent(".vaultwarden-clock-session.id")
        let previousID = try readID(record)
        if let previousID, let joined = try join(previousID, in: containerURL) {
            if let old = leases.updateValue(Lease(id: previousID, descriptor: joined), forKey: key) {
                close(old.descriptor)
            }
            return previousID
        }

        let id = UUID()
        let file = leaseURL(id, in: containerURL)
        let fd = open(file.path, O_CREAT | O_EXCL | O_RDWR | O_CLOEXEC | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw SharedClockSessionError.systemFailure(errno) }
        var retained = false
        defer {
            if !retained { close(fd); unlink(file.path) }
        }
        guard flock(fd, LOCK_SH | LOCK_NB) == 0 else { throw SharedClockSessionError.systemFailure(errno) }
        try Data(id.uuidString.utf8).write(to: record, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: record.path)
        let old = leases.updateValue(Lease(id: id, descriptor: fd), forKey: key)
        retained = true
        if let old { close(old.descriptor) }
        if let previousID { unlink(leaseURL(previousID, in: containerURL).path) }
        return id
    }

    private func join(_ id: UUID, in container: URL) throws -> Int32? {
        let fd = open(leaseURL(id, in: container).path, O_RDWR | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else {
            if errno == ENOENT { return nil }
            throw SharedClockSessionError.systemFailure(errno)
        }
        var retained = false
        defer { if !retained { close(fd) } }
        try validateClockSessionFile(fd)
        if flock(fd, LOCK_EX | LOCK_NB) == 0 {
            // No live anchor remains. NEVER turn this persisted identifier into a new anchor.
            flock(fd, LOCK_UN)
            return nil
        }
        let failure = errno
        guard failure == EWOULDBLOCK else { throw SharedClockSessionError.systemFailure(failure) }
        guard flock(fd, LOCK_SH | LOCK_NB) == 0 else { throw SharedClockSessionError.systemFailure(errno) }
        retained = true
        return fd
    }

    private func readID(_ file: URL) throws -> UUID? {
        let fd = open(file.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else {
            if errno == ENOENT { return nil }
            throw SharedClockSessionError.systemFailure(errno)
        }
        defer { close(fd) }
        try validateClockSessionFile(fd)
        var bytes = [UInt8](repeating: 0, count: 37)
        let count = read(fd, &bytes, bytes.count)
        guard count >= 0 else { throw SharedClockSessionError.systemFailure(errno) }
        guard count == 36 else { return nil }
        return UUID(uuidString: String(decoding: bytes.prefix(count), as: UTF8.self))
    }

    private func leaseURL(_ id: UUID, in container: URL) -> URL {
        container.appendingPathComponent(".vaultwarden-clock-\(id.uuidString).lease")
    }
}

/// Binds the identifier to one system start without holding any lock between calls. The kernel
/// boot time follows wall-clock corrections, so small shifts are accepted and re-anchored. A real
/// reboot moves it by at least the previous uptime plus the restart itself, far beyond the
/// tolerance. Larger clock changes rotate the identifier too, which requires another app unlock.
///
/// Known limit: whoever can unlock the device and set its clock could imitate the earlier boot
/// time after a reboot. The monotonic check still rejects that until the uptime recorded with the
/// identifier has passed again; an unlock lease additionally keeps its own monotonic deadline.
final class BootClockSessionRegistry: Sendable {
    static let toleranceMicroseconds: Int64 = 5_000_000
    static let reanchorMicroseconds: Int64 = 1_000_000

    private struct Record: Codable {
        let id: UUID
        let bootTimeMicroseconds: Int64
        let createdAtNanoseconds: UInt64
    }

    private let bootTimeMicroseconds: @Sendable () throws -> Int64
    private let nowNanoseconds: @Sendable () -> UInt64

    init(
        bootTimeMicroseconds: @escaping @Sendable () throws -> Int64 = { try BootClockSessionRegistry.kernelBootTime() },
        nowNanoseconds: @escaping @Sendable () -> UInt64 = { clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) }
    ) {
        self.bootTimeMicroseconds = bootTimeMicroseconds
        self.nowNanoseconds = nowNanoseconds
    }

    func currentID(containerURL: URL) throws -> UUID {
        guard containerURL.isFileURL else { throw SharedClockSessionError.unavailable }
        // Same lock order as above. This lock covers only the short synchronous read/write below.
        let lockFD = try acquireBootstrapLock(in: containerURL)
        defer { close(lockFD) }

        let bootTime = try bootTimeMicroseconds()
        let now = nowNanoseconds()
        let file = containerURL.appendingPathComponent(".vaultwarden-clock-boot.json")
        guard let record = try readRecord(file), record.createdAtNanoseconds <= now,
              case let (difference, overflow) = bootTime.subtractingReportingOverflow(record.bootTimeMicroseconds),
              !overflow, difference.magnitude <= UInt64(Self.toleranceMicroseconds)
        else {
            let id = UUID()
            try write(Record(id: id, bootTimeMicroseconds: bootTime, createdAtNanoseconds: now), to: file)
            return id
        }
        if difference.magnitude >= UInt64(Self.reanchorMicroseconds) {
            try write(Record(
                id: record.id, bootTimeMicroseconds: bootTime, createdAtNanoseconds: record.createdAtNanoseconds
            ), to: file)
        }
        return record.id
    }

    static func kernelBootTime() throws -> Int64 {
        var value = timeval()
        var size = MemoryLayout<timeval>.stride
        guard sysctlbyname("kern.boottime", &value, &size, nil, 0) == 0 else {
            throw SharedClockSessionError.systemFailure(errno)
        }
        guard size == MemoryLayout<timeval>.stride, value.tv_sec > 0 else { throw SharedClockSessionError.unavailable }
        return Int64(value.tv_sec) * 1_000_000 + Int64(value.tv_usec)
    }

    /// Unreadable content yields nil and thereby a new identifier; it never revives an old one.
    private func readRecord(_ file: URL) throws -> Record? {
        let fd = open(file.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else {
            if errno == ENOENT { return nil }
            throw SharedClockSessionError.systemFailure(errno)
        }
        defer { close(fd) }
        try validateClockSessionFile(fd)
        var bytes = [UInt8](repeating: 0, count: 512)
        let count = read(fd, &bytes, bytes.count)
        guard count >= 0 else { throw SharedClockSessionError.systemFailure(errno) }
        return try? JSONDecoder().decode(Record.self, from: Data(bytes.prefix(count)))
    }

    private func write(_ record: Record, to file: URL) throws {
        try JSONEncoder().encode(record).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: file.path)
    }
}

/// Returns a descriptor holding the exclusive lock; closing it releases the lock.
private func acquireBootstrapLock(in containerURL: URL) throws -> Int32 {
    let file = containerURL.appendingPathComponent(".vaultwarden-clock-session.lock")
    let fd = open(file.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, S_IRUSR | S_IWUSR)
    guard fd >= 0 else { throw SharedClockSessionError.systemFailure(errno) }
    do {
        try validateClockSessionFile(fd)
        guard flock(fd, LOCK_EX) == 0 else { throw SharedClockSessionError.systemFailure(errno) }
        return fd
    } catch {
        close(fd)
        throw error
    }
}

private func validateClockSessionFile(_ fd: Int32) throws {
    var metadata = stat()
    guard fstat(fd, &metadata) == 0 else { throw SharedClockSessionError.systemFailure(errno) }
    guard metadata.st_mode & S_IFMT == S_IFREG, metadata.st_uid == geteuid(), metadata.st_nlink == 1 else {
        throw SharedClockSessionError.invalidState
    }
}

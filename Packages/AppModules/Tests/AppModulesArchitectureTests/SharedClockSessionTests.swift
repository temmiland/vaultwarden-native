import Darwin
import Foundation
@testable import SecurityStorage
import Testing

@Suite
struct SharedClockSessionTests {
    #if os(macOS)
        @Test
        func aSeparateLiveProcessCanCarryContinuityButItsExitCannotResurrectTheLease() throws {
            let directory = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            var issuer: SharedClockSessionRegistry? = SharedClockSessionRegistry()
            let original = try #require(issuer).currentID(containerURL: directory)
            let process = Process(), input = Pipe(), output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            process.arguments = ["-c", """
            import fcntl, sys, select
            with open(sys.argv[1], 'r+b') as handle:
                try:
                    fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
                except BlockingIOError:
                    pass
                else:
                    sys.exit(2)
                fcntl.flock(handle, fcntl.LOCK_SH | fcntl.LOCK_NB)
                print('r', flush=True)
                select.select([sys.stdin], [], [], 15)
            """, directory.appendingPathComponent(".vaultwarden-clock-\(original.uuidString).lease").path]
            process.standardInput = input
            process.standardOutput = output
            try process.run()
            defer {
                if process.isRunning { process.terminate() }
                process.waitUntilExit()
            }
            #expect(try output.fileHandleForReading.read(upToCount: 1) == Data("r".utf8))
            issuer = nil
            var observer: SharedClockSessionRegistry? = SharedClockSessionRegistry()
            #expect(try #require(observer).currentID(containerURL: directory) == original)
            observer = nil
            try input.fileHandleForWriting.write(contentsOf: Data("x".utf8))
            process.waitUntilExit()
            #expect(process.terminationStatus == 0)
            #expect(try SharedClockSessionRegistry().currentID(containerURL: directory) != original)
        }
    #endif

    @Test
    func independentParticipantsJoinOneLiveClockDomainAndLastExitInvalidatesIt() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var issuer: SharedClockSessionRegistry? = SharedClockSessionRegistry()
        let first = try #require(issuer).currentID(containerURL: directory)
        var observer: SharedClockSessionRegistry? = SharedClockSessionRegistry()
        #expect(try #require(observer).currentID(containerURL: directory) == first)
        issuer = nil
        #expect(try #require(observer).currentID(containerURL: directory) == first)
        observer = nil
        let restarted = SharedClockSessionRegistry()
        #expect(try restarted.currentID(containerURL: directory) != first)
    }

    @Test
    func persistedIdentifierAndFileCannotRecreateADeadKernelAnchor() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var previous: UUID!
        do {
            let process = SharedClockSessionRegistry()
            previous = try process.currentID(containerURL: directory)
        }
        // Both files survived. Their presence alone must never authorize a persisted deadline.
        #expect(
            FileManager.default.fileExists(
                atPath: directory.appendingPathComponent(".vaultwarden-clock-session.id").path
            )
        )
        let next = SharedClockSessionRegistry()
        #expect(try next.currentID(containerURL: directory) != previous)
    }

    @Test
    func aSymlinkCannotRedirectClockSessionCoordination() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let target = directory.appendingPathComponent("unrelated")
        try Data("unchanged".utf8).write(to: target)
        try FileManager.default.createSymbolicLink(
            at: directory.appendingPathComponent(".vaultwarden-clock-session.lock"), withDestinationURL: target
        )
        #expect(throws: SharedClockSessionError.self) {
            try SharedClockSessionRegistry().currentID(containerURL: directory)
        }
        #expect(try Data(contentsOf: target) == Data("unchanged".utf8))
    }

    @Test
    func bootBoundSessionSurvivesProcessExitWithoutHoldingALock() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = try bootSession(bootTime: 1_000_000_000, now: 50).currentID(containerURL: directory)
        #expect(try bootSession(bootTime: 1_000_000_000, now: 60).currentID(containerURL: directory) == first)
        for name in try FileManager.default.contentsOfDirectory(atPath: directory.path) {
            let fd = open(directory.appendingPathComponent(name).path, O_RDWR)
            defer { close(fd) }
            #expect(flock(fd, LOCK_EX | LOCK_NB) == 0)
        }
    }

    @Test
    func rebootOrLargeClockChangeRotatesTheBootBoundSession() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let boot: Int64 = 1_000_000_000
        let first = try bootSession(bootTime: boot, now: 50).currentID(containerURL: directory)
        let later = try bootSession(bootTime: boot + 5_000_001, now: 60).currentID(containerURL: directory)
        #expect(later != first)
        let earlier = try bootSession(bootTime: boot - 5_000_000, now: 70).currentID(containerURL: directory)
        #expect(earlier != later && earlier != first)
        // An imitated boot time alone does not revive the session: the uptime restarted.
        #expect(try bootSession(bootTime: boot - 5_000_000, now: 10).currentID(containerURL: directory) != earlier)
    }

    @Test
    func gradualClockCorrectionsKeepTheBootBoundSession() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = try bootSession(bootTime: 1_000_000_000, now: 50).currentID(containerURL: directory)
        for step in 1 ... 10 {
            let session = bootSession(bootTime: 1_000_000_000 + Int64(step) * 2_000_000, now: 50 + UInt64(step))
            #expect(try session.currentID(containerURL: directory) == first)
        }
    }

    @Test
    func unreadableBootTimeOrDamagedRecordNeverReturnsTheOldSession() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = try bootSession(bootTime: 1_000_000_000, now: 50).currentID(containerURL: directory)
        let failing = BootClockSessionRegistry(
            bootTimeMicroseconds: { throw SharedClockSessionError.unavailable }, nowNanoseconds: { 60 }
        )
        #expect(throws: SharedClockSessionError.unavailable) { try failing.currentID(containerURL: directory) }
        try Data("{".utf8).write(to: directory.appendingPathComponent(".vaultwarden-clock-boot.json"))
        #expect(try bootSession(bootTime: 1_000_000_000, now: 70).currentID(containerURL: directory) != first)
    }

    @Test
    func kernelBootTimeIsReadableAndInThePast() throws {
        let bootTime = try BootClockSessionRegistry.kernelBootTime()
        #expect(bootTime > 0 && Double(bootTime) / 1_000_000 < Date().timeIntervalSince1970)
    }

    private func bootSession(bootTime: Int64, now: UInt64) -> BootClockSessionRegistry {
        BootClockSessionRegistry(bootTimeMicroseconds: { bootTime }, nowNanoseconds: { now })
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}

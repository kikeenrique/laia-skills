import Foundation
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

/// Ctrl-C while git or the re-check agent works. They have process groups of their own, so Ctrl-C doesn't reach
/// them, and they would go on after this process ended. Inside `handled`, Ctrl-C first stops them and then exits, which runs
/// `ExitCleanup.atExit`; Noora's own handler would call `exit` at once, inside the signal handler.
public final class Interruption: @unchecked Sendable {
    public static let shared = Interruption()
    /// The signals Noora handles.
    private static let signals = [SIGINT, SIGTERM, SIGQUIT, SIGHUP]

    private let lock = NSLock()
    /// What `kill` takes to reach each running child: its process group, or just the child if it shares ours.
    private var children: Set<pid_t> = []
    private var depth = 0
    /// Puts the handlers from before back.
    private var restore: () -> Void = {}
    private var exiting: pthread_t?

    private init() {
        var ends: [Int32] = [-1, -1]
        guard pipe(&ends) == 0 else { return }
        for end in ends { _ = fcntl(end, F_SETFD, FD_CLOEXEC) }
        signalPipe = ends[1]
        let input = ends[0]
        Thread { [unowned self] in exitOnSignal(from: input) }.start()
    }

    /// Runs `work` with the signals handled here. Calls may overlap, as they do in parallel tests.
    public func handled<Value>(_ work: () throws -> Value) rethrows -> Value {
        unlessExiting {
            depth += 1
            guard depth == 1, signalPipe >= 0 else { return }
            // Only a write, which is allowed in a signal handler: the thread at the other end does the work.
            let previous = Self.signals.map { signal($0) { number in
                var byte = UInt8(truncatingIfNeeded: number)
                _ = write(signalPipe, &byte, 1)
            } }
            restore = { for (number, handler) in zip(Self.signals, previous) { signal(number, handler) } }
        }
        defer {
            unlessExiting {
                depth -= 1
                if depth == 0 { restore() }
            }
        }
        return try work()
    }

    /// Starts `process`. Pass the result to `ended` once it has ended.
    func start(_ process: Process) throws -> pid_t {
        try unlessExiting {
            try process.run()
            let pid = process.processIdentifier
            let child = getpgid(pid) == pid ? -pid : pid
            children.insert(child)
            return child
        }
    }

    func ended(_ child: pid_t) {
        unlessExiting { _ = children.remove(child) }
    }

    /// Runs `body` with the lock. While another thread ends the process, stops this one for good instead, so that
    /// it can't go on from a stopped git, or change what the cleanups are undoing.
    private func unlessExiting<Value>(_ body: () throws -> Value) rethrows -> Value {
        lock.lock()
        if let exiting, pthread_equal(exiting, pthread_self()) == 0 {
            lock.unlock()
            while true { sleep(1000) }
        }
        defer { lock.unlock() }
        return try body()
    }

    private func exitOnSignal(from input: Int32) {
        var number: UInt8 = 0
        while true {
            guard read(input, &number, 1) == 1 else { continue }
            let running: Set<pid_t>? = lock.withLock {
                guard depth > 0 else { return nil }
                exiting = pthread_self()
                return children
            }
            guard let running else {
                kill(getpid(), Int32(number)) // `handled` has just ended: leave it to the handler from before.
                continue
            }
            // SIGTERM lets git delete its lock files.
            for stop in [SIGTERM, SIGKILL] {
                let left = running.filter { kill($0, stop) == 0 }
                let deadline = ContinuousClock.now + .seconds(3)
                while left.contains(where: { kill($0, 0) == 0 }), ContinuousClock.now < deadline { usleep(20_000) }
            }
            exit(128 + Int32(number))
        }
    }
}

/// The end the signal handler writes to; outside the class because a handler can't capture anything.
private nonisolated(unsafe) var signalPipe: Int32 = -1

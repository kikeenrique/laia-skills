import Foundation
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

/// Cleanups that must also run when the process ends through `exit()`, which skips every `defer`: Noora calls
/// it on Ctrl-C in a menu. A signal that kills the process still runs nothing.
public final class ExitCleanup: @unchecked Sendable {
    /// The cleanups that run when this process exits.
    public static let atExit: ExitCleanup = {
        atexit { ExitCleanup.atExit.runAll() }
        return ExitCleanup()
    }()

    /// A registered cleanup. Call `finish()` in a `defer`, for every other way out.
    public struct Token {
        fileprivate let id: Int
        fileprivate let owner: ExitCleanup

        /// Runs the cleanup, unless it ran already.
        public func finish() {
            owner.take(id)?()
        }

        /// Forgets the cleanup without running it.
        public func cancel() {
            _ = owner.take(id)
        }
    }

    private let lock = NSLock()
    private var registered: [(id: Int, cleanup: () -> Void)] = []
    private var lastID = 0

    init() {}

    public func register(_ cleanup: @escaping () -> Void) -> Token {
        lock.withLock {
            lastID += 1
            registered.append((lastID, cleanup))
            return Token(id: lastID, owner: self)
        }
    }

    /// Runs what is still registered, newest first.
    func runAll() {
        while let cleanup = take() { cleanup() }
    }

    /// Unregisters a cleanup (the newest by default) and returns it, for the caller to run without the lock.
    private func take(_ id: Int? = nil) -> (() -> Void)? {
        lock.withLock {
            guard let index = id == nil ? registered.indices.last : registered.firstIndex(where: { $0.id == id }) else { return nil }
            return registered.remove(at: index).cleanup
        }
    }
}

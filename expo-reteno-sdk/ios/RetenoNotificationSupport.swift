import Foundation

/// Runs the handler once. Safe to call from any thread; later calls are ignored.
final class OnceCompletion<Value> {
	private let lock = NSLock()
	private var handler: ((Value) -> Void)?

	init(_ handler: @escaping (Value) -> Void) {
		self.handler = handler
	}

	func call(_ value: Value) {
		lock.lock()
		let pending = handler
		handler = nil
		lock.unlock()
		pending?(value)
	}
}

/// Rejects a nested call with a key that is already being handled, which breaks delegate cycles.
/// Not thread-safe: use it from one queue (the forwarder uses the main queue).
final class ReentryGuard {
	private var keys = Set<String>()

	/// Runs `body` unless `key` is already in progress. Returns `false` when `body` was skipped.
	/// The key is released when `body` returns.
	@discardableResult
	func perform(_ key: String, _ body: () -> Void) -> Bool {
		guard !keys.contains(key) else { return false }
		keys.insert(key)
		defer { keys.remove(key) }
		body()
		return true
	}
}

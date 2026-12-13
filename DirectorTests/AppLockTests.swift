import XCTest

@testable import Director

// The lock's rules with a scripted authenticator: no LAContext, no Face ID prompt.
@MainActor
private final class FakeAuthenticator: AppLockAuthenticating {
    var method: AppLockMethod? = .faceID
    var results: [AppLockResult] = []
    private(set) var calls = 0

    func availableMethod() -> AppLockMethod? { method }
    func authenticate(reason: String) async -> AppLockResult {
        calls += 1
        return results.isEmpty ? .failed : results.removeFirst()
    }
}

@MainActor
final class AppLockTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "lock-" + UUID().uuidString
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    func testOffByDefaultAndNeverLocked() {
        let lock = AppLock(defaults: defaults(), authenticator: FakeAuthenticator())
        XCTAssertFalse(lock.isEnabled)
        XCTAssertFalse(lock.isLocked)
        lock.lock()
        XCTAssertFalse(lock.isLocked, "locking does nothing while the setting is off")
    }

    func testTurningOnNeedsOneSuccessfulCheck() async {
        let store = defaults()
        let auth = FakeAuthenticator()
        auth.results = [.failed]
        let lock = AppLock(defaults: store, authenticator: auth)
        let refused = await lock.enable()
        XCTAssertFalse(refused)
        XCTAssertFalse(lock.isEnabled)
        XCTAssertFalse(store.bool(forKey: AppLock.storageKey))
        auth.results = [.success]
        let accepted = await lock.enable()
        XCTAssertTrue(accepted)
        XCTAssertTrue(lock.isEnabled)
        XCTAssertFalse(lock.isLocked, "turning it on does not lock the open app")
        XCTAssertTrue(store.bool(forKey: AppLock.storageKey))
        XCTAssertEqual(auth.calls, 2)
    }

    func testLocksAtLaunchWhenOnAndUnlocksOnSuccess() async {
        let store = defaults()
        store.set(true, forKey: AppLock.storageKey)
        let auth = FakeAuthenticator()
        auth.results = [.failed, .success]
        let lock = AppLock(defaults: store, authenticator: auth)
        XCTAssertTrue(lock.isLocked)
        await lock.unlock()
        XCTAssertTrue(lock.isLocked, "a failed check keeps it locked")
        await lock.unlock()
        XCTAssertFalse(lock.isLocked)
    }

    func testAsksByItselfOnceAfterEachLock() async {
        let store = defaults()
        store.set(true, forKey: AppLock.storageKey)
        let auth = FakeAuthenticator()
        auth.results = [.failed]
        let lock = AppLock(defaults: store, authenticator: auth)
        await lock.unlockAutomaticallyIfNeeded()
        await lock.unlockAutomaticallyIfNeeded()
        XCTAssertEqual(auth.calls, 1, "only the first return to the screen asks by itself")
        XCTAssertTrue(lock.isLocked)
        // Going to the background and back asks again.
        lock.lock()
        auth.results = [.success]
        await lock.unlockAutomaticallyIfNeeded()
        XCTAssertEqual(auth.calls, 2)
        XCTAssertFalse(lock.isLocked)
    }

    func testInterruptedCheckAsksAgainByItself() async {
        let store = defaults()
        store.set(true, forKey: AppLock.storageKey)
        let auth = FakeAuthenticator()
        auth.results = [.interrupted, .success]
        let lock = AppLock(defaults: store, authenticator: auth)
        await lock.unlockAutomaticallyIfNeeded()
        XCTAssertTrue(lock.isLocked)
        await lock.unlockAutomaticallyIfNeeded()
        XCTAssertFalse(lock.isLocked)
        XCTAssertEqual(auth.calls, 2)
    }

    func testNoPasscodeAnyMoreOpensInsteadOfLockingOut() async {
        let store = defaults()
        store.set(true, forKey: AppLock.storageKey)
        let auth = FakeAuthenticator()
        auth.method = nil
        auth.results = [.unavailable]
        let lock = AppLock(defaults: store, authenticator: auth)
        XCTAssertNil(lock.method)
        await lock.unlock()
        XCTAssertFalse(lock.isLocked)
        XCTAssertTrue(lock.isEnabled, "the setting stays as it was")
    }

    func testDisableUnlocksAndForgets() async {
        let store = defaults()
        store.set(true, forKey: AppLock.storageKey)
        let lock = AppLock(defaults: store, authenticator: FakeAuthenticator())
        lock.disable()
        XCTAssertFalse(lock.isEnabled)
        XCTAssertFalse(lock.isLocked)
        XCTAssertFalse(store.bool(forKey: AppLock.storageKey))
    }

    func testLinksWaitWhileLockedAndOpenOnceAfterUnlock() async {
        let store = defaults()
        store.set(true, forKey: AppLock.storageKey)
        let auth = FakeAuthenticator()
        auth.results = [.success]
        let lock = AppLock(defaults: store, authenticator: auth)
        let first = DirectorDeepLink.sun.url
        let newest = DirectorDeepLink.newLocation.url
        XCTAssertNil(lock.receive(first))
        XCTAssertNil(lock.receive(newest))
        XCTAssertNil(lock.takePendingLink(), "nothing opens while locked")
        await lock.unlock()
        XCTAssertEqual(lock.takePendingLink(), newest, "only the newest link is kept")
        XCTAssertNil(lock.takePendingLink(), "a kept link opens once")
        XCTAssertEqual(lock.receive(first), first, "unlocked links open at once")
    }

    func testStandardDefaultsNeverLockInTestRuns() {
        XCTAssertTrue(AppLock.isTestRun)
        let key = AppLock.storageKey
        let previous = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.set(true, forKey: key)
        defer { UserDefaults.standard.set(previous, forKey: key) }
        let lock = AppLock(authenticator: FakeAuthenticator())
        XCTAssertFalse(lock.isEnabled)
        XCTAssertFalse(lock.isLocked)
    }
}

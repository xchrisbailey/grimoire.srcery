import Foundation

/// Backing key-value store for project and settings sync (such as `NSUbiquitousKeyValueStore`
/// or an in-memory store for tests).
@MainActor
public protocol KeyValueStore: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ data: Data?, forKey key: String)
    func removeObject(forKey key: String)
    func dictionaryRepresentation() -> [String: Any]
    @discardableResult func synchronize() -> Bool
    /// Registers a handler called with changed keys when values arrive from another device.
    /// Keep the returned token alive for as long as observation should continue.
    func observeExternalChanges(_ handler: @escaping @MainActor @Sendable ([String]) -> Void) -> AnyObject
}

/// Production `KeyValueStore` backed by `NSUbiquitousKeyValueStore`.
@MainActor
public final class UbiquitousKeyValueStore: KeyValueStore {
    private let store: NSUbiquitousKeyValueStore
    private let notificationCenter: NotificationCenter

    public init(
        store: NSUbiquitousKeyValueStore = .default,
        notificationCenter: NotificationCenter = .default
    ) {
        self.store = store
        self.notificationCenter = notificationCenter
    }

    public func data(forKey key: String) -> Data? {
        store.data(forKey: key)
    }

    public func set(_ data: Data?, forKey key: String) {
        store.set(data, forKey: key)
    }

    public func removeObject(forKey key: String) {
        store.removeObject(forKey: key)
    }

    public func dictionaryRepresentation() -> [String: Any] {
        store.dictionaryRepresentation
    }

    @discardableResult
    public func synchronize() -> Bool {
        store.synchronize()
    }

    public func observeExternalChanges(_ handler: @escaping @MainActor @Sendable ([String]) -> Void) -> AnyObject {
        notificationCenter.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store,
            queue: .main
        ) { notification in
            let keys = notification.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            MainActor.assumeIsolated {
                handler(keys)
            }
        }
    }
}

/// Simulated iCloud key-value bus connecting multiple `InMemoryKeyValueStore` instances in tests.
@MainActor
public final class InMemoryKeyValueCloud {
    private struct Peer {
        weak var store: InMemoryKeyValueStore?
    }

    private(set) var storage: [String: Data] = [:]
    private var peers: [ObjectIdentifier: Peer] = [:]
    private var pendingKeys: [ObjectIdentifier: [String]] = [:]

    public init(initialValues: [String: Data] = [:]) {
        self.storage = initialValues
    }

    func register(_ store: InMemoryKeyValueStore) {
        let id = ObjectIdentifier(store)
        peers[id] = Peer(store: store)
        pendingKeys[id] = []
    }

    func push(updates: [String: Data?], from sender: InMemoryKeyValueStore) {
        guard !updates.isEmpty else { return }
        let senderID = ObjectIdentifier(sender)
        let orderedKeys = updates.keys.sorted()
        for key in orderedKeys {
            if let value = updates[key] ?? nil {
                storage[key] = value
            } else {
                storage.removeValue(forKey: key)
            }
        }
        pruneDeadPeers()
        for (peerID, peer) in peers where peerID != senderID {
            guard let target = peer.store else { continue }
            if target.isOnline {
                target.receiveExternal(keys: orderedKeys, from: storage)
            } else {
                var queued = pendingKeys[peerID] ?? []
                for key in orderedKeys where !queued.contains(key) {
                    queued.append(key)
                }
                pendingKeys[peerID] = queued
            }
        }
    }

    func deliverPending(to store: InMemoryKeyValueStore) {
        let id = ObjectIdentifier(store)
        let keys = pendingKeys[id] ?? []
        pendingKeys[id] = []
        guard !keys.isEmpty else { return }
        store.receiveExternal(keys: keys, from: storage)
    }

    private func pruneDeadPeers() {
        for (id, peer) in peers where peer.store == nil {
            peers.removeValue(forKey: id)
            pendingKeys.removeValue(forKey: id)
        }
    }
}

private final class ObservationToken: @unchecked Sendable {
    private let onDeinit: () -> Void
    init(_ onDeinit: @escaping () -> Void) { self.onDeinit = onDeinit }
    deinit { onDeinit() }
}

/// Deterministic in-memory `KeyValueStore` for two-device sync tests.
@MainActor
public final class InMemoryKeyValueStore: KeyValueStore {
    private struct Observer {
        let id: UUID
        let handler: @MainActor @Sendable ([String]) -> Void
    }

    private var storage: [String: Data]
    private var observers: [Observer] = []
    private var dirtyKeys: Set<String> = []
    private weak var cloud: InMemoryKeyValueCloud?
    public private(set) var isOnline: Bool

    public init(initialValues: [String: Data] = [:]) {
        self.storage = initialValues
        self.isOnline = true
    }

    public init(cloud: InMemoryKeyValueCloud, isOnline: Bool = true) {
        self.cloud = cloud
        self.storage = isOnline ? cloud.storage : [:]
        self.isOnline = isOnline
        cloud.register(self)
        if !isOnline {
            // Seed nothing until coming online; mark existing cloud keys as pending if needed.
            self.storage = cloud.storage
        }
    }

    public func data(forKey key: String) -> Data? {
        storage[key]
    }

    public func set(_ data: Data?, forKey key: String) {
        if let data {
            storage[key] = data
        } else {
            storage.removeValue(forKey: key)
        }
        dirtyKeys.insert(key)
    }

    public func removeObject(forKey key: String) {
        storage.removeValue(forKey: key)
        dirtyKeys.insert(key)
    }

    public func dictionaryRepresentation() -> [String: Any] {
        storage
    }

    @discardableResult
    public func synchronize() -> Bool {
        guard isOnline, let cloud else { return isOnline }
        let keys = dirtyKeys.sorted()
        dirtyKeys.removeAll()
        var updates: [String: Data?] = [:]
        for key in keys {
            updates[key] = storage[key]
        }
        cloud.push(updates: updates, from: self)
        return true
    }

    public func observeExternalChanges(_ handler: @escaping @MainActor @Sendable ([String]) -> Void) -> AnyObject {
        let id = UUID()
        observers.append(Observer(id: id, handler: handler))
        return ObservationToken { [weak self] in
            Task { @MainActor [weak self] in
                self?.observers.removeAll { $0.id == id }
            }
        }
    }

    /// Connects or disconnects this store from its simulated cloud. Returning online delivers
    /// any changes that arrived while asleep and flushes pending local writes.
    public func setOnline(_ online: Bool) {
        guard online != isOnline else { return }
        isOnline = online
        guard online, let cloud else { return }
        cloud.deliverPending(to: self)
        synchronize()
    }

    /// Simulates external changes arriving directly on a standalone in-memory store.
    public func applyExternalChanges(_ updates: [String: Data?]) {
        guard !updates.isEmpty else { return }
        let keys = updates.keys.sorted()
        for key in keys {
            if let value = updates[key] ?? nil {
                storage[key] = value
            } else {
                storage.removeValue(forKey: key)
            }
        }
        notifyObservers(keys: keys)
    }

    fileprivate func receiveExternal(keys: [String], from cloudStorage: [String: Data]) {
        for key in keys {
            if let value = cloudStorage[key] {
                storage[key] = value
            } else {
                storage.removeValue(forKey: key)
            }
            dirtyKeys.remove(key)
        }
        notifyObservers(keys: keys)
    }

    private func notifyObservers(keys: [String]) {
        for entry in observers {
            entry.handler(keys)
        }
    }
}

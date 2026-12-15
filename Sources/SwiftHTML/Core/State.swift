import Synchronization

#if canImport(Foundation)
#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif
#endif

public struct StateSourceLocation: Sendable, Hashable {
    public let fileID: String
    public let line: UInt
    public let column: UInt

    public init(fileID: String, line: UInt, column: UInt) {
        self.fileID = fileID
        self.line = line
        self.column = column
    }

    public var rawValue: String {
        "\(fileID):\(line):\(column)"
    }
}

public struct StateSlotID: Sendable, Hashable {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public init(componentID: ComponentID, source: StateSourceLocation) {
        self.rawValue = "\(componentID.rawValue):state:\(source.rawValue)"
    }
}

public struct StateSlotRecord: Sendable, Equatable {
    public let id: StateSlotID
    public let componentID: ComponentID
    public let valueType: String
    public let source: StateSourceLocation

    public init(
        id: StateSlotID,
        componentID: ComponentID,
        valueType: String,
        source: StateSourceLocation
    ) {
        self.id = id
        self.componentID = componentID
        self.valueType = valueType
        self.source = source
    }
}

public final class StateStore: Sendable {
    private struct ValueEntry: Sendable {
        var id: StateSlotID
        var value: RuntimeValueBox
        var valueType: String
        let revision: UInt64
    }

    private struct RestoredValueEntry: Sendable {
        var id: StateSlotID
        var value: StateSnapshotValue
    }

    struct Mutation: Sendable {
        let id: StateSlotID
        let componentID: ComponentID
        let previous: RuntimeValueBox?
        let value: RuntimeValueBox
        let animation: TransactionAnimation?
    }

    struct ReadProjection: Sendable {
        let owner: StateStore
        var values: [StateSlotID: RuntimeValueBox]
        var absent: Set<StateSlotID>
    }

    struct Comparison: Sendable {
        let value: RuntimeValueBox
        let revision: Int
    }

    final class RenderWrites: Sendable {
        let owner: StateStore
        private let values = SwiftHTMLMutex<[StateSlotID: RuntimeValueBox]>([:])
        init(owner: StateStore) { self.owner = owner }
        func value(for id: StateSlotID) -> RuntimeValueBox? { values.withLock { $0[id] } }
        func record(_ value: RuntimeValueBox, for id: StateSlotID) { values.withLock { $0[id] = value } }
        func consume() -> [StateSlotID: RuntimeValueBox] {
            values.withLock { values in
                let result = values
                values.removeAll(keepingCapacity: true)
                return result
            }
        }
    }

    @TaskLocal static var readProjection: ReadProjection?
    @TaskLocal static var renderingStore: StateStore?
    @TaskLocal static var renderWrites: RenderWrites?

    private struct Storage: Sendable {
        var values: [ValueEntry] = []
        // Do not reset on restore. A comparison can outlive the old slot.
        private var nextRevision: UInt64 = 0

        mutating func write(_ value: RuntimeValueBox, type: String, for id: StateSlotID, at index: Int?) {
            nextRevision += 1
            let entry = ValueEntry(id: id, value: value, valueType: type, revision: nextRevision)
            if let index {
                values[index] = entry
            } else {
                values.append(entry)
            }
        }

        var restoredValues: [RestoredValueEntry] = []
        var dirtyComponents: [ComponentID] = []
        var invalidationHandler: (@Sendable (ComponentID) -> Void)?
        var recordsMutations = false
        var mutations: [Mutation] = []
        var comparisons: [String: Comparison] = [:]
    }

    private let storage = SwiftHTMLMutex(Storage())

    public init() {}

    /// Installs the runtime callback that schedules reconciliation after a
    /// component first becomes dirty. The handler runs after the store lock is
    /// released, so it may safely inspect the store or enqueue runtime work.
    ///
    /// A store has one reconciliation owner. Installing a new handler replaces
    /// the previous one; passing `nil` detaches the owner during shutdown.
    public func setInvalidationHandler(
        _ handler: (@Sendable (ComponentID) -> Void)?
    ) {
        storage.withLock { storage in
            storage.invalidationHandler = handler
        }
    }

    public func value<Value: Sendable>(
        for id: StateSlotID,
        default defaultValue: @autoclosure () -> Value
    ) -> Value {
        if let writes = Self.renderWrites, writes.owner === self,
           let value = writes.value(for: id)?.value(as: Value.self) { return value }
        if let projection = Self.currentReadProjection(), projection.owner === self {
            if let box = projection.values[id], let value = box.value(as: Value.self) {
                return value
            }
            if projection.absent.contains(id) { return defaultValue() }
        }
        let valueType = RuntimeTypeName.reflecting(Value.self)
        let lookup: (existing: Value?, restored: StateSnapshotValue?) = storage.withLock { storage in
            for entry in storage.values {
                if entry.id == id,
                   let existing = entry.value.value(as: Value.self) {
                    return (existing, nil)
                }
            }

            let restored = storage.restoredValues.first { entry in
                entry.id == id
            }?.value
            if let restored {
                return (nil, restored)
            }

            return (nil, nil)
        }

        if let existing = lookup.existing {
            return existing
        }

        if let restored = lookup.restored {
            if restored.valueType == valueType,
               let restoredValue = Self.decodeRestoredValue(restored, as: Value.self, slot: id) {
                return installRestored(
                    restoredValue,
                    snapshot: restored,
                    for: id,
                    valueType: valueType
                )
            }
            if restored.valueType != valueType {
                Self.reportRestoreFailure(
                    slot: id,
                    valueType: valueType,
                    error: StateRestoreFailure.valueTypeMismatch(
                        expected: valueType,
                        actual: restored.valueType
                    )
                )
            }
            discardRestored(restored, for: id)
        }

        return install(defaultValue(), for: id, valueType: valueType)
    }

    public func set<Value: Sendable>(
        _ value: Value,
        for id: StateSlotID,
        componentID: ComponentID
    ) {
        set(value, for: id, componentID: componentID, equals: nil)
    }

    public func set<Value: Sendable & Equatable>(
        _ value: Value,
        for id: StateSlotID,
        componentID: ComponentID
    ) {
        set(value, for: id, componentID: componentID, equals: { $0 == $1 })
    }

    fileprivate func set<Value: Sendable>(
        _ value: Value,
        for id: StateSlotID,
        componentID: ComponentID,
        equals: (@Sendable (Value, Value) -> Bool)?
    ) {
        let context = Self.mutationContext()
        let isRendering = context.renderingStore === self
        let comparison = isRendering ? nil : equals
        while true {
            var observed: UInt64?
            if let comparison {
                // Equality may read or write state. A no-op linearizes at the
                // captured read; a write must still match it when committing.
                let prior = storage.withLock { $0.values.first { $0.id == id } }
                if let prior, let current = prior.value.value(as: Value.self), comparison(current, value) {
                    return
                }
                observed = prior?.revision
            }
            if commit(value, for: id, componentID: componentID, isRendering: isRendering,
                      animation: context.animation, validate: comparison != nil, revision: observed) {
                return
            }
        }
    }

    private func commit<Value: Sendable>(
        _ value: Value, for id: StateSlotID, componentID: ComponentID,
        isRendering: Bool, animation: TransactionAnimation?, validate: Bool, revision: UInt64?
    ) -> Bool {
        let valueType = RuntimeTypeName.reflecting(Value.self)
        // Materialize the generic value before entering Mutex.withLock. The
        // Embedded Debug SIL verifier otherwise extends its borrow across the
        // mutex's deferred unlock path for Optional values.
        let boxedValue = RuntimeValueBox(value)
        if isRendering, let writes = Self.renderWrites, writes.owner === self {
            writes.record(boxedValue, for: id)
        }
        var committed = false
        let invalidationHandler = storage.withLock { storage -> (@Sendable (ComponentID) -> Void)? in
            let slot = storage.values.firstIndex { $0.id == id }
            if validate, slot.map({ storage.values[$0].revision }) != revision { return nil }
            committed = true
            if storage.recordsMutations && !isRendering {
                storage.mutations.append(Mutation(
                    id: id,
                    componentID: componentID,
                    previous: slot.map { storage.values[$0].value },
                    value: boxedValue,
                    animation: animation
                ))
            }
            storage.write(boxedValue, type: valueType, for: id, at: slot)
            storage.restoredValues.removeAll { $0.id == id }
            guard !storage.dirtyComponents.contains(componentID) else {
                return nil
            }
            storage.dirtyComponents.append(componentID)
            return storage.invalidationHandler
        }
        invalidationHandler?(componentID)
        return committed
    }

    public func markDirty(_ componentID: ComponentID) {
        let invalidationHandler = storage.withLock { storage -> (@Sendable (ComponentID) -> Void)? in
            guard !storage.dirtyComponents.contains(componentID) else {
                return nil
            }
            storage.dirtyComponents.append(componentID)
            return storage.invalidationHandler
        }
        invalidationHandler?(componentID)
    }

    public func contains(_ id: StateSlotID) -> Bool {
        storage.withLock { storage in
            storage.values.contains { $0.id == id }
                || storage.restoredValues.contains { $0.id == id }
        }
    }

    public func dirtyComponents() -> [ComponentID] {
        storage.withLock { storage in
            storage.dirtyComponents
        }
    }

    public func clearDirtyComponents(_ components: [ComponentID]) {
        storage.withLock { storage in
            storage.dirtyComponents.removeAll { components.contains($0) }
        }
    }

    public func snapshot(schemaHash: String) throws -> StateStoreSnapshot {
        let entries: [(id: StateSlotID, valueType: String, box: RuntimeValueBox)] = storage.withLock { storage in
            storage.values.map { entry in
                (entry.id, entry.valueType, entry.value)
            }
        }

        var values: [String: StateSnapshotValue] = [:]
        for entry in entries {
            do {
                values[entry.id.rawValue] = try entry.box.snapshotValue(valueType: entry.valueType)
            } catch {
                throw StateSnapshotError.encodingFailed(
                    slotID: entry.id,
                    valueType: entry.valueType,
                    message: RuntimeTypeName.errorDescription(error)
                )
            }
        }
        return StateStoreSnapshot(schemaHash: schemaHash, values: values)
    }

    public func restore(_ snapshot: StateStoreSnapshot) {
        storage.withLock { storage in
            storage.values.removeAll()
            storage.restoredValues = snapshot.values.map { key, value in
                RestoredValueEntry(id: StateSlotID(key), value: value)
            }
            storage.dirtyComponents.removeAll()
            storage.mutations.removeAll()
            storage.comparisons.removeAll()
        }
    }

    func recordMutations() {
        storage.withLock { $0.recordsMutations = true }
    }

    @inline(never)
    static func currentReadProjection() -> ReadProjection? { readProjection }

    @inline(never)
    private static func mutationContext() -> (renderingStore: StateStore?, animation: TransactionAnimation?) {
        (renderingStore, Transaction.current?.animation)
    }

    func pendingUpdate() -> (mutations: [Mutation], values: [StateSlotID: RuntimeValueBox]) {
        storage.withLock { storage in
            (storage.mutations, Dictionary(uniqueKeysWithValues: storage.values.map { ($0.id, $0.value) }))
        }
    }

    func consumeMutations(_ count: Int, clearing components: [ComponentID]) {
        storage.withLock { storage in
            storage.mutations.removeFirst(count)
            let pending = Set(storage.mutations.map { $0.componentID })
            storage.dirtyComponents.removeAll { components.contains($0) && !pending.contains($0) }
        }
    }

    func comparisonSnapshot() -> [String: Comparison] {
        storage.withLock { $0.comparisons }
    }

    func restoreComparisons(_ comparisons: [String: Comparison]) {
        storage.withLock { $0.comparisons = comparisons }
    }

    func valueRevision<Value: Equatable & Sendable>(_ value: Value, at path: String) -> Int {
        let previous = storage.withLock { $0.comparisons[path] }
        if let previous, let old = previous.value.value(as: Value.self), old == value {
            return previous.revision
        }
        let comparison = Comparison(value: RuntimeValueBox(value), revision: (previous?.revision ?? -1) + 1)
        storage.withLock { $0.comparisons[path] = comparison }
        return comparison.revision
    }

    func retainComparisons(at paths: Set<String>) {
        storage.withLock { storage in
            storage.comparisons = storage.comparisons.filter { paths.contains($0.key) }
        }
    }

    private static func decodeRestoredValue<Value: Sendable>(
        _ snapshot: StateSnapshotValue,
        as type: Value.Type,
        slot id: StateSlotID
    ) -> Value? {
        #if canImport(Foundation)
        guard snapshot.encoding == "json" else {
            reportRestoreFailure(
                slot: id,
                valueType: RuntimeTypeName.reflecting(Value.self),
                error: StateRestoreFailure.unsupportedEncoding(snapshot.encoding)
            )
            return nil
        }
        guard let decodableType = Value.self as? any Decodable.Type else {
            reportRestoreFailure(
                slot: id,
                valueType: RuntimeTypeName.reflecting(Value.self),
                error: StateRestoreFailure.valueIsNotDecodable
            )
            return nil
        }

        do {
            #if os(WASI)
            let decoded = try SwiftHTMLJSONDecoder.decode(
                decodableType,
                from: Data(snapshot.encodedValue.utf8)
            )
            #else
            let decoded = try JSONDecoder().decode(
                decodableType,
                from: Data(snapshot.encodedValue.utf8)
            )
            #endif
            guard let value = decoded as? Value else {
                reportRestoreFailure(
                    slot: id,
                    valueType: RuntimeTypeName.reflecting(Value.self),
                    error: StateRestoreFailure.decodedTypeMismatch
                )
                return nil
            }
            return value
        } catch {
            // A JSON snapshot of a Decodable type whose slot matched but failed to
            // decode is a genuine restore failure. Surface it instead of silently
            // resetting the control to its default — otherwise hydration loses the
            // user's value with no signal.
            reportRestoreFailure(slot: id, valueType: RuntimeTypeName.reflecting(Value.self), error: error)
            return nil
        }
        #else
        return nil
        #endif
    }

    private static func reportRestoreFailure(slot id: StateSlotID, valueType: String, error: Error) {
        let message = "[SwiftHTML] @State restore failed for slot \"\(id.rawValue)\" "
            + "(\(valueType)): \(RuntimeTypeName.errorDescription(error)). "
            + "The value was reset to its default."
        #if canImport(Foundation) && !canImport(FoundationEssentials)
        FileHandle.standardError.write(Data((message + "\n").utf8))
        #else
        // FoundationEssentials hosts have no FileHandle, and Embedded has no
        // Foundation at all; both route standard output to the console.
        print(message)
        #endif
    }

    private func install<Value: Sendable>(
        _ value: Value,
        for id: StateSlotID,
        valueType: String
    ) -> Value {
        // Keep the generic input out of the lock closure. The pre-materialized
        // box preserves the lock's concurrent winner check without carrying a
        // borrowed Optional through Mutex.withLock's deferred unlock.
        let boxedValue = RuntimeValueBox(value)
        var existingValue: Value?
        storage.withLock { storage in
            for index in storage.values.indices {
                if storage.values[index].id == id {
                    if let existing = storage.values[index].value.value(as: Value.self) {
                        existingValue = existing
                        return
                    }
                    storage.write(boxedValue, type: valueType, for: id, at: index)
                    return
                }
            }
            storage.write(boxedValue, type: valueType, for: id, at: nil)
        }
        return existingValue ?? value
    }

    private func installRestored<Value: Sendable>(
        _ value: Value,
        snapshot: StateSnapshotValue,
        for id: StateSlotID,
        valueType: String
    ) -> Value {
        // Keep the generic input out of the lock closure for the same Embedded
        // Debug borrow-scope constraint as install(_:for:valueType:).
        let boxedValue = RuntimeValueBox(value)
        var existingValue: Value?
        storage.withLock { storage in
            for index in storage.values.indices {
                if storage.values[index].id == id {
                    if let existing = storage.values[index].value.value(as: Value.self) {
                        existingValue = existing
                        return
                    }
                    storage.write(boxedValue, type: valueType, for: id, at: index)
                    storage.restoredValues.removeAll { entry in
                        entry.id == id && entry.value == snapshot
                    }
                    return
                }
            }
            storage.write(boxedValue, type: valueType, for: id, at: nil)
            storage.restoredValues.removeAll { entry in
                entry.id == id && entry.value == snapshot
            }
        }
        return existingValue ?? value
    }

    private func discardRestored(_ snapshot: StateSnapshotValue, for id: StateSlotID) {
        storage.withLock { storage in
            storage.restoredValues.removeAll { entry in
                entry.id == id && entry.value == snapshot
            }
        }
    }
}

private enum StateRestoreFailure: Error, CustomStringConvertible {
    case unsupportedEncoding(String)
    case valueIsNotDecodable
    case valueTypeMismatch(expected: String, actual: String)
    case decodedTypeMismatch

    var description: String {
        switch self {
        case .unsupportedEncoding(let encoding):
            "Unsupported state snapshot encoding: \(encoding)"
        case .valueIsNotDecodable:
            "The state value type does not conform to Decodable"
        case .valueTypeMismatch(let expected, let actual):
            "State snapshot type mismatch: expected \(expected), found \(actual)"
        case .decodedTypeMismatch:
            "The decoded state value did not match the requested type"
        }
    }
}

public struct Binding<Value: Sendable>: Sendable {
    private let getValue: @Sendable () -> Value
    private let setValue: @Sendable (Value) -> Void

    public init(
        get: @escaping @Sendable () -> Value,
        set: @escaping @Sendable (Value) -> Void
    ) {
        self.getValue = get
        self.setValue = set
    }

    public var wrappedValue: Value {
        get {
            getValue()
        }
        nonmutating set {
            setValue(newValue)
        }
    }
}

@propertyWrapper
public struct State<Value: Sendable>: Sendable {
    private let initialValue: Value
    private let source: StateSourceLocation
    private let local: LocalStateStorage<Value>
    private let identity: String?

    private let equals: (@Sendable (Value, Value) -> Bool)?

    public init(
        wrappedValue: Value,
        identity: StaticString? = nil,
        fileID: StaticString = #fileID,
        line: UInt = #line,
        column: UInt = #column
    ) {
        self.init(wrappedValue, identity: identity, fileID: fileID, line: line,
                  column: column, equals: nil)
    }

    public init(
        wrappedValue: Value,
        identity: StaticString? = nil,
        fileID: StaticString = #fileID,
        line: UInt = #line,
        column: UInt = #column
    ) where Value: Equatable {
        self.init(wrappedValue, identity: identity, fileID: fileID, line: line,
                  column: column, equals: { $0 == $1 })
    }

    private init(
        _ wrappedValue: Value, identity: StaticString?, fileID: StaticString,
        line: UInt, column: UInt, equals: (@Sendable (Value, Value) -> Bool)?
    ) {
        self.equals = equals
        self.initialValue = wrappedValue
        self.identity = identity.map { RuntimeTypeName.sourceFileID($0) }
        self.source = StateSourceLocation(
            fileID: RuntimeTypeName.sourceFileID(fileID),
            line: line,
            column: column
        )
        self.local = LocalStateStorage(wrappedValue)
    }

    public var wrappedValue: Value {
        get {
            guard let context = StateContext.current else { return local.value() }
            let slot = context.register(source: source, valueType: identity ?? RuntimeTypeName.reflecting(Value.self), identity: identity)
            return context.store.value(for: slot.id, default: initialValue)
        }
        nonmutating set {
            guard let context = StateContext.current else { local.set(newValue); return }
            let slot = context.register(source: source, valueType: identity ?? RuntimeTypeName.reflecting(Value.self), identity: identity)
            context.store.set(newValue, for: slot.id, componentID: context.componentID, equals: equals)
        }
    }

    public var projectedValue: Binding<Value> {
        // Capture the owning render context at projection time. `$state` is read
        // during the owner's body render, where `StateContext.current` is the
        // owner. The binding's get/set must target the owner's slot regardless of
        // which component later reads or writes through it, so we bind to the
        // captured context instead of re-resolving `StateContext.current` lazily.
        // Re-resolving would key the slot by whichever component is currently
        // rendering — passing `$state` to a child would then read and write a
        // different, phantom slot owned by the child, never updating the owner.
        let source = self.source
        let initialValue = self.initialValue
        let local = self.local
        let valueType = identity ?? RuntimeTypeName.reflecting(Value.self)
        let identity = self.identity
        let equals = self.equals
        let ownerContext = StateContext.current
        return Binding(
            get: {
                guard let context = ownerContext else { return local.value() }
                let slot = context.register(source: source, valueType: valueType, identity: identity)
                return context.store.value(for: slot.id, default: initialValue)
            },
            set: { newValue in
                guard let context = ownerContext else { local.set(newValue); return }
                let slot = context.register(source: source, valueType: valueType, identity: identity)
                context.store.set(newValue, for: slot.id, componentID: context.componentID, equals: equals)
            }
        )
    }
}

final class StateRenderContext: Sendable {
    private struct Storage: Sendable {
        var slots: [StateSlotRecord] = []
    }

    let componentID: ComponentID
    let componentType: String
    let path: String
    let store: StateStore
    let isClientOwned: Bool

    private let storage = SwiftHTMLMutex(Storage())

    init(
        componentID: ComponentID,
        componentType: String,
        path: String,
        store: StateStore,
        isClientOwned: Bool
    ) {
        self.componentID = componentID
        self.componentType = componentType
        self.path = path
        self.store = store
        self.isClientOwned = isClientOwned
    }

    func register(source: StateSourceLocation, valueType: String, identity: String? = nil) -> StateSlotRecord {
        let id = identity.map { StateSlotID("\(componentID.rawValue):state:identity:\($0.utf8.count):\($0)") }
            ?? StateSlotID(componentID: componentID, source: source)
        return storage.withLock { storage in
            for record in storage.slots {
                if record.id == id {
                    return record
                }
            }

            let record = StateSlotRecord(
                id: id,
                componentID: componentID,
                valueType: valueType,
                source: source
            )
            storage.slots.append(record)
            return record
        }
    }

    func stateSlots() -> [StateSlotRecord] {
        storage.withLock { storage in
            storage.slots.sorted { left, right in
                left.id.rawValue < right.id.rawValue
            }
        }
    }
}

enum StateContext {
    @TaskLocal static var current: StateRenderContext?

    // Keep dynamic scope entry opaque to Embedded Release specialization.
    // Inlining this boundary can hoist @State reads before the owning context;
    // the release fixture verifies slot registration and subsequent rendering.
    @inline(never)
    @_optimize(none)
    static func withValue<Result>(
        _ value: StateRenderContext?,
        operation: () throws -> Result
    ) rethrows -> Result {
        try $current.withValue(value, operation: operation)
    }
}

private final class LocalStateStorage<Value: Sendable>: Sendable {
    private struct ValueHolder: Sendable {
        let value: Value
    }

    private let storage: SwiftHTMLMutex<Value>

    init(_ value: Value) {
        self.storage = SwiftHTMLMutex(value)
    }

    func value() -> Value {
        storage.withLock { value in
            value
        }
    }

    func set(_ value: Value) {
        // Capture a concrete Sendable holder instead of the generic parameter;
        // Embedded Debug rejects the latter when Mutex.withLock is specialized
        // with Optional values.
        let valueHolder = ValueHolder(value: value)
        storage.withLock { storage in
            storage = valueHolder.value
        }
    }
}

#if !hasFeature(Embedded)
extension StateSourceLocation: Codable {}
extension StateSlotID: Codable {}
extension StateSlotRecord: Codable {}
#endif

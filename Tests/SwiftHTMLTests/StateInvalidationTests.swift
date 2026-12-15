@testable import SwiftHTML
import Testing

struct StateInvalidationTests {
    @Test func writesThroughOwnerAndBinding() {
        let store = StateStore()
        let owner = ComponentID("owner")
        let context = StateRenderContext(componentID: owner, componentType: "Owner",
            path: "root", store: store, isClientOwned: true)
        let state = State<Int?>(wrappedValue: nil)
        store.recordMutations()
        let binding = StateContext.withValue(context) {
            #expect(state.wrappedValue == nil)
            state.wrappedValue = nil
            return state.projectedValue
        }
        binding.wrappedValue = nil
        #expect(store.dirtyComponents().isEmpty)
        binding.wrappedValue = 8
        binding.wrappedValue = 8
        #expect(store.pendingUpdate().mutations.count == 1)
        #expect(store.dirtyComponents() == [owner])
        #expect(binding.wrappedValue == 8)
    }

    @Test func directWritesAndUnknownEquality() {
        struct Token: Sendable {}
        let store = StateStore()
        let owner = ComponentID("owner")
        store.recordMutations()
        for _ in 0..<2 {
            store.set(2, for: StateSlotID("count"), componentID: owner)
            store.set(Token(), for: StateSlotID("token"), componentID: owner)
        }
        #expect(store.pendingUpdate().mutations.count == 3)
    }
}

#if !os(WASI)
import Foundation

extension StateInvalidationTests {
    @Test(.timeLimit(.minutes(1)))
    func concurrentWritersRecordOneTransition() throws {
        struct Count: Equatable, Sendable {
            let number: Int
            let entered: DispatchSemaphore
            let resume: DispatchSemaphore
            static func == (lhs: Self, rhs: Self) -> Bool {
                if lhs.number == 0 && rhs.number == 1 {
                    lhs.entered.signal()
                    _ = lhs.resume.wait(timeout: .now() + 10)
                }
                return lhs.number == rhs.number
            }
        }
        let store = StateStore()
        let slot = StateSlotID("concurrent")
        let owner = ComponentID("item")
        let entered = DispatchSemaphore(value: 0)
        let resume = DispatchSemaphore(value: 0)
        let initial = Count(number: 0, entered: entered, resume: resume)
        let updated = Count(number: 1, entered: entered, resume: resume)
        _ = store.value(for: slot, default: initial)
        store.recordMutations()
        let writers = DispatchGroup()
        for _ in 0..<2 {
            writers.enter()
            Thread.detachNewThread {
                defer { writers.leave() }
                store.set(updated, for: slot, componentID: owner)
            }
        }
        for _ in 0..<2 { #expect(entered.wait(timeout: .now() + 3) == .success) }
        for _ in 0..<2 { resume.signal() }
        try #require(writers.wait(timeout: .now() + 5) == .success)
        let changes = store.pendingUpdate().mutations
        #expect(changes.count == 1)
        #expect(changes.first?.previous?.value(as: Count.self)?.number == 0)
        #expect(store.value(for: slot, default: initial).number == 1)
    }
}
#endif

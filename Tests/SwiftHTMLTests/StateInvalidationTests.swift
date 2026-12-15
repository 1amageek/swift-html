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

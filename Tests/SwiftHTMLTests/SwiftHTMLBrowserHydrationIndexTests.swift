import Foundation
import SwiftHTML
import Testing

private struct IndexCounterComponent: ClientComponent, Sendable {
    @State private var count = 0

    @ComponentBuilder
    var content: some Component {
        button(.type(ButtonType.button), .onClick {
            count += 1
        }) {
            "Count \(count)"
        }
    }
}

private struct IndexOuterClient: ClientComponent {
    @ComponentBuilder
    var content: some Component {
        div(.class("outer")) {
            IndexServerSlot()
        }
    }
}

private struct IndexServerSlot: ServerComponent {
    @ComponentBuilder
    var content: some Component {
        section(.class("server-slot")) {
            span {
                "Server"
            }
            IndexInnerClient()
        }
    }
}

private struct IndexInnerClient: ClientComponent {
    @ComponentBuilder
    var content: some Component {
        button(.type(ButtonType.button), .onClick {}) {
            "Inner"
        }
    }
}

private struct IndexRawStyleClient: ClientComponent, Sendable {
    @ComponentBuilder
    var content: some Component {
        style {
            rawHTML("a{color:red}")
        }
    }
}

@Suite
struct SwiftHTMLBrowserHydrationIndexTests {
    @Test
    func nodeStoragePreservesSparseAndNegativePublicIDs() throws {
        let negativeID = HTMLNodeID(-1)
        let sparseID = HTMLNodeID(Int.max)
        let negativeNode = HTMLDOMNode(id: negativeID, kind: .text("negative"))
        let sparseNode = HTMLDOMNode(id: sparseID, kind: .text("sparse"))
        var storage = HTMLDOMNodeStorage([
            negativeID: negativeNode,
            sparseID: sparseNode,
        ])

        #expect(storage.count == 2)
        #expect(storage[negativeID] == negativeNode)
        #expect(storage[sparseID] == sparseNode)

        let insertedID = HTMLNodeID(7)
        let insertedNode = HTMLDOMNode(id: insertedID, kind: .text("inserted"))
        storage[insertedID] = insertedNode
        #expect(storage.count == 3)
        #expect(storage[insertedID] == insertedNode)

        storage[negativeID] = nil
        #expect(storage.count == 2)
        #expect(storage[negativeID] == nil)
    }

    @Test
    func commandBufferCommitsBatchAndIndexAtomically() async {
        let buffer = BrowserDOMCommandBuffer()

        await withTaskGroup(of: Void.self) { group in
            for rawID in 0..<200 {
                group.addTask {
                    let id = HTMLNodeID(rawID)
                    let batch = BrowserDOMCommandBatch(commands: [
                        .updateText(node: id, value: "\(rawID)"),
                    ])
                    let index = BrowserHydrationIndex(
                        rootID: id,
                        nodes: [],
                        components: [],
                        serverSlots: [],
                        handlers: []
                    )
                    buffer.apply(batch, currentIndex: index)
                }
            }
        }

        let pairs = Array(zip(buffer.batches(), buffer.indexes()))
        #expect(pairs.count == 200)
        #expect(pairs.allSatisfy { batch, index in
            guard let command = batch.first,
                  case .updateText(let node, _) = command else {
                return false
            }
            return node == index.rootID
        })
    }

    @Test
    func rawHTMLInsideStyleIsAddressableThroughSoleChildParent() throws {
        let artifact = IndexRawStyleClient().renderArtifact()
        let index = artifact.browserHydrationIndex()

        // A rawHTML node carries no `data-node` marker and may expand to any
        // number of DOM nodes, so it cannot be resolved directly. The browser
        // runtime instead resolves it through its parent: the parent must be an
        // addressable element and the rawHTML must be its sole child for an
        // in-place content replacement to be unambiguous. This guards that contract.
        let rawNode = try #require(index.nodes.first { $0.role == .rawHTML })
        let parentID = try #require(rawNode.parentID)
        let parent = try #require(index.node(parentID))

        #expect(parent.role == .element)
        #expect(parent.name == "style")
        #expect(parent.childIDs == [rawNode.id])
    }

    @Test
    func indexRecordsNodesHandlersAndComponents() throws {
        let artifact = IndexCounterComponent().renderArtifact()
        let index = artifact.browserHydrationIndex()
        let component = try #require(artifact.hydration.components.first)
        let binding = try #require(index.handlers.first)
        let node = try #require(index.node(binding.nodeID))

        #expect(index.rootID == artifact.rootID)
        #expect(index.nodes.count == artifact.nodeCount)
        #expect(index.components.count == 1)
        #expect(index.component(component.id)?.nodeID == component.nodeID)
        #expect(binding.eventName == "click")
        #expect(binding.componentID == component.id)
        #expect(node.role == .element)
        #expect(node.name == "button")
        #expect(node.eventBindings == [binding])
    }

    @Test
    func indexLookupHandlesOutOfOrderRecords() throws {
        let exported = IndexOuterClient().renderArtifact().browserHydrationIndex()
        let index = BrowserHydrationIndex(
            rootID: exported.rootID,
            nodes: Array(exported.nodes.reversed()),
            components: Array(exported.components.reversed()),
            serverSlots: exported.serverSlots,
            handlers: exported.handlers
        )

        for expected in exported.nodes {
            #expect(index.node(expected.id) == expected)
        }
        for expected in exported.components {
            #expect(index.component(expected.id) == expected)
        }
        #expect(index.node(HTMLNodeID(Int.max)) == nil)
        #expect(index.component(ComponentID("missing")) == nil)
    }

    @Test
    func indexRecordsLayeredClientServerBoundaries() throws {
        let artifact = IndexOuterClient().renderArtifact()
        let index = artifact.browserHydrationIndex()
        let serverSlot = try #require(index.serverSlots.first)
        let serverSlotNode = try #require(index.node(serverSlot.nodeID))

        #expect(index.components.count == 2)
        #expect(index.serverSlots.count == 1)
        #expect(serverSlotNode.role == .serverSlot)
        #expect(serverSlotNode.serverSlotID == serverSlot.id)
        #expect(index.components.contains { component in
            component.id == serverSlot.ownerComponentID
                && component.serverSlotIDs == [serverSlot.id]
        })
        #expect(index.handlers.count == 1)
        #expect(index.handlers.first?.eventName == "click")
    }

    @Test
    func commandTargetsAreResolvableThroughHydrationIndex() throws {
        var session = try HydrationRuntimeSession(root: IndexCounterComponent())
        let index = session.artifact.browserHydrationIndex()
        let handler = try #require(session.artifact.clientHandlers.handlers.first)

        let update = try session.invoke(handlerID: handler.id)
        let targetIDs = update.commands.flatMap(targetNodeIDs)

        #expect(!targetIDs.isEmpty)
        #expect(update.hydrationIndex.nodes.count == session.artifact.nodeCount)
        #expect(targetIDs.allSatisfy { id in
            index.node(id) != nil
        })
    }

    @Test
    func indexIsCodableForClientRuntimeBoundary() throws {
        let artifact = IndexOuterClient().renderArtifact()
        let index = artifact.browserHydrationIndex()

        let data = try JSONEncoder().encode(index)
        let decoded = try JSONDecoder().decode(BrowserHydrationIndex.self, from: data)

        #expect(decoded == index)
    }

    private func targetNodeIDs(for command: BrowserDOMCommand) -> [HTMLNodeID] {
        switch command {
        case .replaceNode(let node, let replacement):
            [node, replacement]
        case .replaceSubtree(let node, _):
            [node]
        case .updateText(let node, _):
            [node]
        case .updateComment(let node, _):
            [node]
        case .updateAttributes(let node, _):
            [node]
        case .setProperty(let node, _, _):
            [node]
        case .insertNode(let parent, _, let node):
            [parent, node]
        case .insertHTML(let parent, _, _):
            [parent]
        case .remove(let parent, _, let node):
            [parent, node]
        case .move(let parent, _, _, _):
            [parent]
        case .moveKeyed(let parent, _, _):
            [parent]
        }
    }
}

extension SwiftHTMLBrowserHydrationIndexTests {
    @Test func sortedAndUnsortedIDsKeepFirstOccurrenceAfterRoundTrip() throws {
        let source = IndexOuterClient().renderArtifact().browserHydrationIndex()
        let fingerprint = try #require(source.nodes.first).fingerprint
        func node(_ number: Int, _ label: String) -> BrowserHydrationNodeRecord {
            .init(id: HTMLNodeID(number), parentID: nil, childIDs: [], role: .text, text: label, fingerprint: fingerprint)
        }
        let first = node(-7, "first")
        let last = node(-7, "last")
        let sparse = node(Int.max, "sparse")
        for records in [[first, last, sparse], [sparse, first, last]] {
            let index = BrowserHydrationIndex(rootID: sparse.id, nodes: records, components: source.components,
                serverSlots: [], handlers: [])
            let decoded = try JSONDecoder().decode(BrowserHydrationIndex.self, from: JSONEncoder().encode(index))
            #expect(decoded.nodes == records)
            #expect(decoded.node(first.id) == first)
            #expect(decoded.node(sparse.id) == sparse)
            #expect(decoded.node(HTMLNodeID(0)) == nil)
        }
    }
}

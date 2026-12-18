public struct BrowserHydrationIndex: Sendable, Equatable {
    public let rootID: HTMLNodeID
    public let nodes: [BrowserHydrationNodeRecord]
    public let components: [BrowserHydrationComponentRecord]
    public let serverSlots: [ServerSlotRecord]
    public let handlers: [BrowserHydrationEventBinding]
    private let nodeIndex: [Int]
    private let componentIndex: [Int]

    public init(
        rootID: HTMLNodeID,
        nodes: [BrowserHydrationNodeRecord],
        components: [BrowserHydrationComponentRecord],
        serverSlots: [ServerSlotRecord],
        handlers: [BrowserHydrationEventBinding]
    ) {
        self.rootID = rootID
        self.nodes = nodes
        self.components = components
        self.serverSlots = serverSlots
        self.handlers = handlers
        self.nodeIndex = Self.order(nodes) { $0.id.rawValue }
        self.componentIndex = Self.order(components) { $0.id.rawValue }
    }

    public static let empty = BrowserHydrationIndex(
        rootID: HTMLNodeID(0),
        nodes: [],
        components: [],
        serverSlots: [],
        handlers: []
    )

    public func node(_ id: HTMLNodeID) -> BrowserHydrationNodeRecord? {
        Self.find(id.rawValue, in: nodes, order: nodeIndex) { $0.id.rawValue }
    }

    public func component(_ id: ComponentID) -> BrowserHydrationComponentRecord? {
        Self.find(id.rawValue, in: components, order: componentIndex) { $0.id.rawValue }
    }

    // Exported nodes normally arrive in ID order. Only unsorted input needs
    // auxiliary storage. Stable sorting keeps the first record for duplicate IDs.
    private static func order<Record, ID: Comparable>(_ records: [Record], by key: (Record) -> ID) -> [Int] {
        for i in records.indices.dropFirst() where key(records[i]) < key(records[i - 1]) {
            return records.indices.sorted { key(records[$0]) < key(records[$1]) }
        }
        return []
    }

    private static func find<Record, ID: Comparable>(
        _ id: ID, in records: [Record], order: [Int], by key: (Record) -> ID
    ) -> Record? {
        var lower = 0
        var upper = records.count
        while lower < upper {
            let mid = lower + (upper - lower) / 2
            let record = records[order.isEmpty ? mid : order[mid]]
            if key(record) < id { lower = mid + 1 }
            else { upper = mid }
        }
        guard lower < records.count else { return nil }
        let result = records[order.isEmpty ? lower : order[lower]]
        return key(result) == id ? result : nil
    }

    #if !hasFeature(Embedded)
    private enum CodingKeys: String, CodingKey {
        case rootID
        case nodes
        case components
        case serverSlots
        case handlers
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            rootID: try container.decode(HTMLNodeID.self, forKey: .rootID),
            nodes: try container.decode([BrowserHydrationNodeRecord].self, forKey: .nodes),
            components: try container.decode([BrowserHydrationComponentRecord].self, forKey: .components),
            serverSlots: try container.decode([ServerSlotRecord].self, forKey: .serverSlots),
            handlers: try container.decode([BrowserHydrationEventBinding].self, forKey: .handlers)
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rootID, forKey: .rootID)
        try container.encode(nodes, forKey: .nodes)
        try container.encode(components, forKey: .components)
        try container.encode(serverSlots, forKey: .serverSlots)
        try container.encode(handlers, forKey: .handlers)
    }
    #endif

    public static func == (lhs: BrowserHydrationIndex, rhs: BrowserHydrationIndex) -> Bool {
        lhs.rootID == rhs.rootID
            && lhs.nodes == rhs.nodes
            && lhs.components == rhs.components
            && lhs.serverSlots == rhs.serverSlots
            && lhs.handlers == rhs.handlers
    }
}

#if !hasFeature(Embedded)
extension BrowserHydrationIndex: Codable {}
#endif

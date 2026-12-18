public enum RenderDestination: Sendable, Equatable {
    case automatic, edge, origin
}

/// A resource key never contains a DOM path, request or process hash.
public struct ComponentResourceKey: Hashable, Sendable {
    public let deployment: String
    public let namespace: String
    public let inputs: [String]
    public let publication: String?
}

public enum ComponentCachePolicy: Sendable, Equatable {
    case automatic, disabled, never
    case `static`, versioned

    @available(*, deprecated, renamed: "automatic")
    public static var unspecified: Self { .automatic }
    @available(*, deprecated, renamed: "disabled")
    public static var none: Self { .disabled }
    @available(*, deprecated, renamed: "never")
    public static var forbidden: Self { .never }

    /// Restricts the enclosing document without making child resources inherit this policy.
    public enum Sharing: Sendable, Equatable {
        case unrestricted, requiresVersion, prohibited
    }

    var requiresRegisteredContent: Bool {
        switch self {
        case .deployment, .publication: true
        default: false
        }
    }
    case deployment(namespace: String = "", varyingBy: [String] = [])
    case publication(namespace: String = "", varyingBy: [String] = [])

    public func key(deployment: String, publication: String?, identity: String? = nil) -> ComponentResourceKey? {
        guard !deployment.isEmpty else { return nil }
        let name: String
        let inputs: [String]
        let revision: String?
        switch self {
        case .static:
            return Self.deployment().key(deployment: deployment, publication: publication, identity: identity)
        case .versioned:
            return Self.publication().key(deployment: deployment, publication: publication, identity: identity)
        case .deployment(let namespace, let values):
            name = namespace
            inputs = values
            revision = nil
        case .publication(let namespace, let values):
            guard let publication, !publication.isEmpty else { return nil }
            name = namespace
            inputs = values
            revision = publication
        default:
            return nil
        }
        let stableName = name.isEmpty ? identity ?? "" : name
        guard !stableName.isEmpty else { return nil }
        return ComponentResourceKey(deployment: deployment, namespace: stableName, inputs: inputs, publication: revision)
    }

    func applying(_ replacement: Self) -> Self {
        if self == .never || replacement == .never { return .never }
        if replacement == .automatic { return self }
        if replacement == .disabled || self == .automatic || self == .disabled { return replacement }
        if self == .static && replacement == .versioned { return .versioned }
        // An override cannot drop required inputs or remove a revision check.
        if case .deployment(let name, let inputs) = self,
           case .publication(let other, let values) = replacement, name == other, inputs == values {
            return replacement
        }
        return self == replacement ? self : .never
    }
}

/// Only literal deployment assets are admissible. No response bytes or closures.
public struct PublishedContent: HTMLPrimitive {
    let markup: String
    let insertion: String?

    public init(_ literal: StaticString, edgeInsertion: StaticString? = nil) {
        insertion = edgeInsertion.map { marker in
            marker.withUTF8Buffer { String(decoding: $0, as: UTF8.self) }
        }
        markup = literal.withUTF8Buffer { String(decoding: $0, as: UTF8.self) }
    }

    func boundToEdge() -> Self {
        guard let insertion else { return self }
        return Self(markup: insertion)
    }

    private init(markup: String) {
        self.markup = markup
        insertion = nil
    }

    func buildNode(in builder: inout HTMLGraphBuilder) -> HTMLNodeID {
        builder.addNode(kind: .rawHTML(builder.intern(markup)), children: [])
    }
}

public struct ComponentRenderingOverride<Value: Component>: HTMLPrimitive {
    let value: Value
    let policy: ComponentCachePolicy
    let destination: RenderDestination?

    func buildNode(in builder: inout HTMLGraphBuilder) -> HTMLNodeID {
        value._render(in: &builder, policy: policy, destination: destination)
    }

    public func _render(in builder: inout HTMLGraphBuilder, policy outer: ComponentCachePolicy,
                        destination placement: RenderDestination?) -> HTMLNodeID {
        let effective = policy == .never || outer == .never ? .never : (policy == .automatic ? outer : policy)
        return value._render(in: &builder, policy: effective, destination: destination ?? placement)
    }
}

public extension Component {
    func cache(_ policy: ComponentCachePolicy) -> ComponentRenderingOverride<Self> {
        ComponentRenderingOverride(value: self, policy: policy, destination: nil)
    }

    func renderer(_ destination: RenderDestination) -> ComponentRenderingOverride<Self> {
        ComponentRenderingOverride(value: self, policy: .automatic, destination: destination)
    }
}

/// Immutable resources from a single deployment. Never populated from requests.
public struct ComponentResources: Sendable {
    public let deployment: String
    public let publication: String?
    public let entries: [ComponentResourceKey: PublishedContent]

    public init(deployment: String, publication: String? = nil, entries: [ComponentResourceKey: PublishedContent]) {
        self.deployment = deployment
        self.publication = publication
        self.entries = entries
    }
}

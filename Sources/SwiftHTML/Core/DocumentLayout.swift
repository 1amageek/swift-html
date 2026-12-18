/// A body insertion uses the enclosing graph, state store, style registry and ID space.
public struct DocumentBody<Body: Component>: HTMLPrimitive {
    let body: Body
    func buildNode(in builder: inout HTMLGraphBuilder) -> HTMLNodeID {
        builder.bodyInsertions += 1
        guard builder.bodyInsertions == 1 else {
            return builder.reject(.invalidBodyCount, "Layout repeated the document body")
        }
        return builder.append(body)
    }
}

public struct DocumentLayout<Layout: Component>: HTMLPrimitive {
    let layout: Layout
    func buildNode(in builder: inout HTMLGraphBuilder) -> HTMLNodeID {
        let before = builder.bodyInsertions
        builder.bodyInsertions = 0
        defer { builder.bodyInsertions = before }
        let node = builder.append(layout)
        if builder.bodyInsertions == 0 {
            return builder.reject(.invalidBodyCount, "Layout omitted the document body")
        }
        return node
    }
}

public struct ComposedDocument<Document: HTMLDocument, Layout: Component>: HTMLDocument {
    let document: Document
    let compose: @Sendable (DocumentBody<Document.Body>) -> Layout

    public var componentResources: ComponentResources? { document.componentResources }
    public var head: Document.Head { return document.head }
    public var htmlAttributes: [HTMLAttribute] { document.htmlAttributes }
    public var bodyAttributes: [HTMLAttribute] { document.bodyAttributes }
    public var body: DocumentLayout<Layout> {
        return DocumentLayout(layout: compose(DocumentBody(body: document.body)))
    }
}

public extension HTMLDocument {
    func layout<Layout: Component>(
        _ compose: @escaping @Sendable (DocumentBody<Body>) -> Layout
    ) -> ComposedDocument<Self, Layout> {
        ComposedDocument(document: self, compose: compose)
    }
}

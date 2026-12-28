/// A Markdown fragment rendered directly into the surrounding HTML graph.
public struct Markdown: Component {
    /// Parsed content that can be shared across renderings.
    public let document: Document
    private var providers: [@Sendable (MarkdownLink) -> ComponentContent?] = []
    private var renderLink: @Sendable (MarkdownLink) -> ComponentContent = { ComponentContent($0) }
    private var renderImage: @Sendable (MarkdownImage) -> ComponentContent = { ComponentContent($0) }
    private var target: Target?
    private var offset = 0

    /// Parses an article for display.
    public init(_ source: String) { self.init(Document(source)) }

    /// Displays an existing document without parsing it again.
    public init(_ document: Document) { self.document = document }

    /// Tries this component after earlier providers, for standalone links only.
    public func embed<Provider: MarkdownEmbed>(_ provider: Provider.Type) -> Self {
        var result = self
        result.providers.append { link in
            guard let component = Provider(link: link) else { return nil }
            return ComponentContent(component)
        }
        return result
    }

    /// Sets the target of ordinary links.
    public func linkTarget(_ target: Target) -> Self {
        var result = self
        result.target = target
        return result
    }

    /// Shifts heading levels, clamping the result to the HTML heading range.
    public func headingOffset(_ offset: Int) -> Self {
        var result = self
        result.offset = max(-5, min(5, offset))
        return result
    }

    /// Replaces ordinary link rendering. Return the supplied link to keep its default.
    public func link(@ComponentBuilder _ content: @escaping @Sendable (MarkdownLink) -> ComponentContent) -> Self {
        var result = self
        result.renderLink = content
        return result
    }

    /// Replaces image rendering. Return the supplied image to keep its default.
    public func image(@ComponentBuilder _ content: @escaping @Sendable (MarkdownImage) -> ComponentContent) -> Self {
        var result = self
        result.renderImage = content
        return result
    }

    public var content: some Component {
        for block in document.blocks {
            rendered(block)
        }
    }

    private func configured(_ link: MarkdownLink) -> MarkdownLink {
        MarkdownLink(destination: link.destination, inlines: link.inlines, target: target)
    }

    private func rendered(_ block: Block) -> ComponentContent {
        if !providers.isEmpty, let link = block.standaloneLink {
            let candidate = configured(link)
            for provider in providers {
                if let component = provider(candidate) { return component }
            }
        }
        switch block {
        case .heading(let level, let items):
            let heading = max(1, min(6, level + offset))
            return ComponentContent(Element("h\(heading)", attributes: []) { inline(items) })
        case .paragraph(let items): return ComponentContent(p { inline(items) })
        case .quote(let items): return ComponentContent(blockquote { p { inline(items) } })
        case .unorderedList(let items):
            return ComponentContent(ul { for item in items { li { inline(item) } } })
        case .orderedList(let start, let items):
            let list = ol { for item in items { li { inline(item) } } }
            return ComponentContent(start == 1 ? list : list.attribute(.start(start)))
        case .codeBlock(let source): return ComponentContent(pre { code { source } })
        case .thematicBreak: return ComponentContent(hr())
        }
    }

    static func label(_ items: [Inline]) -> ComponentContent {
        inline(items, link: { ComponentContent($0) }, image: { ComponentContent($0) })
    }

    private func inline(_ items: [Inline]) -> ComponentContent {
        Self.inline(items, link: { renderLink(configured($0)) }, image: renderImage)
    }

    private static func inline(
        _ items: [Inline], link: (MarkdownLink) -> ComponentContent,
        image: (MarkdownImage) -> ComponentContent
    ) -> ComponentContent {
        ComponentContent(array: items.map { item in
            switch item {
            case .text(let value): return ComponentContent(text(value))
            case .strong(let children): return ComponentContent(strong { inline(children, link: link, image: image) })
            case .emphasis(let children): return ComponentContent(em { inline(children, link: link, image: image) })
            case .code(let value): return ComponentContent(code { value })
            case .lineBreak: return ComponentContent(br())
            case .link(let value): return link(value)
            case .image(let value): return image(value)
            }
        })
    }
}

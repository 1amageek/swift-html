/// A validated link that also provides its default rendering to custom builders.
public struct MarkdownLink: Component {
    /// The authored HTTP or HTTPS address.
    public let destination: String
    /// The inline content of the link.
    public let inlines: [Markdown.Inline]
    let target: Target?

    /// The formatted label without its surrounding anchor.
    public var label: ComponentContent {
        Markdown.label(inlines)
    }

    /// The unformatted label.
    public var plainText: String { Markdown.plainText(inlines) }

    public var content: some Component {
        if let target {
            a(.href(destination), .target(target), .rel("noreferrer")) { label }
        } else {
            a(.href(destination)) { label }
        }
    }
}

/// A component that can represent a standalone Markdown link.
public protocol MarkdownEmbed: Component {
    /// Returns nil to let the next provider or the normal link handle the destination.
    init?(link: MarkdownLink)
}

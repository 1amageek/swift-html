/// An image with a validated destination and plain alternative text.
public struct MarkdownImage: Component {
    /// The authored HTTP or HTTPS address.
    public let source: String
    /// The alternative description.
    public let alt: String

    public var content: some Component {
        img(.src(source), .alt(alt), .loading(.lazy), .decoding(.async))
    }
}

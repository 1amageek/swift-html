extension Markdown {
    /// Inline content. Links contain formatted labels but never nested links.
    public enum Inline: Sendable {
        case text(String)
        case emphasis([Inline])
        case strong([Inline])
        case code(String)
        case lineBreak
        case link(MarkdownLink)
        case image(MarkdownImage)
    }

    /// A top-level block in source order.
    public enum Block: Sendable {
        case heading(level: Int, content: [Inline])
        case paragraph([Inline])
        case quote([Inline])
        case unorderedList([[Inline]])
        case orderedList(start: Int, items: [[Inline]])
        case codeBlock(String)
        case thematicBreak

        /// The sole link in a paragraph, excluding lists, quotes and other contexts.
        public var standaloneLink: MarkdownLink? {
            guard case .paragraph(let items) = self, items.count == 1,
                  case .link(let link) = items[0] else { return nil }
            return link
        }

        /// Text for indexing, excluding formatting and destinations.
        public var plainText: String {
            switch self {
            case .heading(_, let items), .paragraph(let items), .quote(let items):
                return Markdown.plainText(items)
            case .unorderedList(let items), .orderedList(_, let items):
                return items.map(Markdown.plainText).joined(separator: "\n")
            case .codeBlock(let code): return code
            case .thematicBreak: return ""
            }
        }
    }

    /// Immutable parsed content independent of the presentation or embed policy.
    public struct Document: Sendable {
        /// The top-level blocks in reading order.
        public let blocks: [Block]

        /// Parses the article dialect once for inspection and repeated rendering.
        public init(_ source: String) {
            blocks = MarkdownParser.blocks(in: source)
        }

        /// Readable text in document order, with a newline between blocks.
        public var plainText: String { blocks.map { $0.plainText }.joined(separator: "\n") }

        /// All authored links, including links inside lists and quotes.
        public var links: [MarkdownLink] {
            var result: [MarkdownLink] = []
            visit { if case .link(let link) = $0 { result.append(link) } }
            return result
        }

        /// All authored images in reading order.
        public var images: [MarkdownImage] {
            var result: [MarkdownImage] = []
            visit { if case .image(let image) = $0 { result.append(image) } }
            return result
        }

        private func visit(_ body: (Inline) -> Void) {
            func walk(_ items: [Inline]) {
                for item in items {
                    switch item {
                    case .strong(let children), .emphasis(let children): walk(children)
                    default: body(item)
                    }
                }
            }
            for block in blocks {
                switch block {
                case .heading(_, let items), .paragraph(let items), .quote(let items): walk(items)
                case .orderedList(_, let items), .unorderedList(let items): items.forEach(walk)
                case .thematicBreak, .codeBlock: break
                }
            }
        }
    }

    static func plainText(_ items: [Inline]) -> String {
        var result = ""
        for item in items {
            switch item {
            case .text(let value), .code(let value): result += value
            case .lineBreak: result += " "
            case .strong(let children), .emphasis(let children): result += plainText(children)
            case .link(let link): result += link.plainText
            case .image(let image): result += image.alt
            }
        }
        return result
    }
}

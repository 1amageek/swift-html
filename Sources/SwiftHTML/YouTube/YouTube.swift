/// A privacy-enhanced YouTube player with a native preview and an optional watch link.
public struct YouTube: MarkdownEmbed {
    private static let watchPrefix = "https://www.youtube.com/watch?v="
    private let videoID: String
    private var description: String?

    /// Creates a player. An invalid ID is displayed as escaped text without a request.
    public init(videoID: String) {
        self.videoID = videoID
    }

    /// Accepts canonical watch links with a nonempty, plain caption.
    public init?(link: MarkdownLink) {
        guard link.destination.hasPrefix(Self.watchPrefix),
              link.inlines.count == 1, case .text(let caption) = link.inlines[0],
              caption.contains(where: { !$0.isWhitespace }) else { return nil }
        let id = String(link.destination.dropFirst(Self.watchPrefix.count))
        guard Self.isValid(id) else { return nil }
        videoID = id
        description = caption
    }

    /// Adds a visible caption linking to the public watch page.
    public func caption(_ title: String) -> Self {
        var player = self
        player.description = title
        return player
    }

    private static func isValid(_ id: String) -> Bool {
        id.utf8.count == 11 && id.utf8.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) ||
            (48...57).contains($0) || $0 == 45 || $0 == 95
        }
    }

    public var content: some Component {
        if Self.isValid(videoID) {
            figure(.class("youtube")) {
                iframe(
                    .title(description.map { "YouTube · " + $0 } ?? "YouTube"),
                    .style("display:block;width:100%;aspect-ratio:16/9;border:0"),
                    .loading(.lazy), .referrerpolicy("strict-origin-when-cross-origin"),
                    .allow("fullscreen; picture-in-picture"), .attribute("allowfullscreen"),
                    .src("https://www.youtube-nocookie.com/embed/\(videoID)?playsinline=1")
                )
                if let description {
                    figcaption {
                        a(.href(Self.watchPrefix + videoID), .target(.blank), .rel("noopener noreferrer")) {
                            description
                        }
                    }
                }
            }
        } else {
            text(videoID)
        }
    }
}

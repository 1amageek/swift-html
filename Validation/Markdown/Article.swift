import SwiftHTML
#if os(WASI)
import WASILibc
#endif

/// Portable consumer exercising the public API without a browser, Foundation or test runtime.
private struct Place: MarkdownEmbed {
    let place: String

    init?(link: MarkdownLink) {
        guard link.destination == "https://example.org/park" else { return nil }
        place = link.plainText
    }

    var content: some Component { span(.class("place")) { place } }
}

@main
struct ArticleCheck {
    static func main() { verifyArticle() }

    nonisolated static func verifyArticle() {
        let link = "[弘前 & <雪>](https://www.youtube.com/watch?v=Lcb9YfbMVY4)"
        let source = "# Snow\n\n[公園](https://example.org/park)\n\n" + link + "\n\n- " + link
        let document = Markdown.Document(source)
        let original = Markdown(document)
        let page = article {
            original.embed(Place.self).embed(YouTube.self)
            original
        }
        let html = page.renderArtifact(options: .production).html
        func occurrences(_ fragment: String) -> Int {
            html.utf8.indices.reduce(0) { count, index in
                count + (html.utf8[index...].starts(with: fragment.utf8) ? 1 : 0)
            }
        }
        precondition(document.links.count == 3)
        precondition(occurrences("<span class=\"place\">公園</span>") > 0)
        precondition(occurrences("https://www.youtube-nocookie.com/embed/Lcb9YfbMVY4?playsinline=1") > 0)
        precondition(occurrences("弘前 &amp; &lt;雪&gt;") > 0)
        precondition(occurrences("<ul><li><a href=") > 0)
        precondition(occurrences("<iframe") == 1)
        precondition(occurrences("YouTube · 弘前 &amp; &lt;雪&gt;") == 1)
        precondition(occurrences("<figcaption") == 0)
        precondition(occurrences("srcdoc") == 0 && occurrences("autoplay") == 0)
        print("Verified Markdown and YouTube: \(html.utf8.count) bytes")
        #if os(WASI)
        fflush(nil)
        #endif
    }
}

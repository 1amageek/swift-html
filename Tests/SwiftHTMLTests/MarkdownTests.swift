import Testing
import SwiftHTML

@Suite("Markdown components")
struct MarkdownTests {
    let watch = "https://www.youtube.com/watch?v=Lcb9YfbMVY4"

    private struct Badge: MarkdownEmbed {
        let link: MarkdownLink

        init?(link: MarkdownLink) {
            guard link.destination.hasPrefix("https://www.youtube.com/") else { return nil }
            self.link = link
        }

        var content: some Component {
            strong { link.label }
        }
    }

    @Test("A parsed document renders through the graph and exposes readable content")
    func document() {
        let source = "# Title\r\n\r\nA **bold** *word* and `code`.  \r\n[B](https://b.org/)\r\n\r\n![Alt](https://b.org/p)"
        let document = Markdown.Document(source)
        #expect(document.blocks.count == 3)
        #expect(document.links.map(\.destination) == ["https://b.org/"])
        #expect(document.images.map(\.alt) == ["Alt"])
        #expect(document.plainText.contains("A bold word and code. B"))
        let html = Markdown(document).headingOffset(1).renderArtifact(options: .production).html
        #expect(html.contains("<h2>Title</h2>"))
        #expect(html.contains("<strong>bold</strong> <em>word</em> and <code>code</code>.<br>"))
        #expect(html.contains("<img src=\"https://b.org/p\" alt=\"Alt\""))
        #expect(Markdown(source).headingOffset(.max).renderArtifact(options: .production).html.contains("<h6>Title"))
    }

    @Test("Providers are opt-in, ordered, scoped and keep their place among siblings")
    func providers() {
        let source = "[Snow](\(watch))"
        let markdown = Markdown(source)
        let html = div {
            markdown
            markdown.embed(Badge.self).embed(YouTube.self)
            markdown.embed(YouTube.self).embed(Badge.self)
            markdown
        }.renderArtifact(options: .production).html
        #expect(html.hasPrefix("<div><p><a href=\"\(watch)\">Snow</a></p><strong>Snow</strong><figure"))
        #expect(html.contains(#"title="YouTube · Snow""#))
        #expect(!html.contains("<figcaption"))
        #expect(html.contains("</iframe></figure>"))
        #expect(html.hasSuffix("</figure><p><a href=\"\(watch)\">Snow</a></p></div>"))
        #expect(html.contains("src=\"https://www.youtube-nocookie.com/embed/Lcb9YfbMVY4?playsinline=1\""))
        #expect(html.contains("loading=\"lazy\""))
        #expect(!html.contains("autoplay"))
        #expect(!html.contains("srcdoc"))
    }

    @Test("Provider rejection and inline contexts preserve the normal component path")
    func rejection() {
        let link = "[Watch](\(watch))"
        for value in ["Hi \(link)", "\(link)\nnext", "- \(link)", "1. \(link)", "> \(link)", "# \(link)", "!\(link)", "`\(link)`", "```\n\(link)\n```", "[**Watch**](\(watch))", "[W](\(watch)&a=1)", "[W](https://www.youtube.com.attacker/watch?v=Lcb9YfbMVY4)", "[W](\(watch.dropLast())é)", "[W](\(watch)\")", "<iframe src=\"\(watch)\"></iframe>"] {
            let html = Markdown(value).embed(YouTube.self).renderArtifact(options: .production).html
            #expect(!html.contains("<iframe"), "\(value)")
        }
        let html = Markdown("[A](https://a.org/)").embed(YouTube.self).linkTarget(.blank).renderArtifact(options: .production).html
        #expect(html.contains("target=\"_blank\" rel=\"noreferrer\""))
    }

    @Test("Typed render customizations are downstream of URL validation")
    func custom() {
        let html = Markdown("[ok](https://a.org/) ![art](https://a.org/p) [bad](javascript:alert(1)) <script>")
            .link { link in span { link.label } }
            .image { image in em { image.alt } }
            .renderArtifact(options: .production).html
        #expect(html.contains("<span>ok</span> <em>art</em>"))
        #expect(!html.contains("<span>bad"))
        #expect(html.contains("&lt;script&gt;"))
    }

    @Test("YouTube works independently and retains a safely escaped caption")
    func player() {
        let html = YouTube(videoID: "Lcb9YfbMVY4").caption("A & <B>").renderArtifact(options: .production).html
        #expect(html.contains("<iframe"))
        #expect(!html.contains(" style="))
        #expect(html.contains("width=\"560\" height=\"315\""))
        #expect(html.contains("href=\"\(watch)\""))
        #expect(html.contains("<figcaption><a "))
        #expect(html.contains(">A &amp; &lt;B&gt;</a></figcaption>"))
        #expect(!YouTube(videoID: "bad<id>").renderArtifact(options: .production).html.contains("<iframe"))
    }

    @Test("Flat lists, quotes, code fences and rules are rendered semantically")
    func blocks() {
        let html = Markdown("3. three\n4. four\n\n> hi\n> there\n\n---\n\n```swift\n<Hello>\n```")
            .renderArtifact(options: .production).html
        #expect(html.contains("<ol start=\"3\"><li>three</li><li>four</li></ol>"))
        #expect(html.contains("<blockquote><p>hi there</p></blockquote><hr><pre><code>&lt;Hello&gt;</code></pre>"))
    }
}

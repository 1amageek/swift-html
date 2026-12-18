import Testing
import SwiftHTML
import Synchronization

private struct SharedTitle: Component {
    let language: String
    static let draws = Mutex(0)
    var cache: ComponentCachePolicy { .deployment(namespace: "title", varyingBy: [language]) }
    var renderer: RenderDestination { .edge }
    var content: PublishedContent {
        Self.draws.withLock { $0 += 1 }
        return PublishedContent("<b>source</b>")
    }
}
private struct Personal: Component {
    var cache: ComponentCachePolicy { .deployment(namespace: "title", varyingBy: ["en"]) }
    var content: some Component { p("private") }
}
struct ComponentRenderingTests {
    @Test func placementAndClosedReuse() {
        let en = SharedTitle(language: "en")
        let fr = SharedTitle(language: "fr")
        let key = en.cache.key(deployment: "build", publication: nil)!
        let options = HTMLRenderOptions(destination: .edge, resources: [key: PublishedContent("<b>hit</b>")], deployment: "build")
        let page = div {
            en
            fr
            en.cache(.none).cache(.deployment(namespace: "title", varyingBy: ["en"]))
            en
            Personal()
        }.renderArtifact(options: options)
        #expect(page.html == "<div><b>hit</b><b>source</b><b>source</b><b>hit</b><p>private</p></div>")
        #expect(SharedTitle.draws.withLock { $0 } == 2)
        #expect(page.errors.contains { $0.code == .unshareableComponent })
        #expect(en.renderArtifact().hasErrors)
        #expect(!en.renderer(.automatic).renderer(.edge).renderArtifact().hasErrors)
        #expect(en.cache.key(deployment: "other", publication: nil) != key)
        let versioned = ComponentCachePolicy.publication(namespace: "title", varyingBy: ["en"])
        #expect(versioned.key(deployment: "build", publication: nil) == nil)
        #expect(versioned.key(deployment: "build", publication: "1") != versioned.key(deployment: "build", publication: "2"))
    }
}

private struct Like: ClientComponent {
    @State private var saved = false
    var content: some Component {
        button(.onClick { saved.toggle() }) { saved ? "liked" : "like" }
    }
}

extension ComponentRenderingTests {
    @Test func layoutPreservesOneBodyAndRejectsOtherCounts() {
        let base = Document(htmlAttributes: [.lang("ja")], bodyAttributes: [.class("page")]) {
            title("Title")
        } body: {
            Like()
        }
        let result = base.layout { slot in div { slot } }.renderArtifact()
        #expect(result.html.contains("<title>Title</title>"))
        #expect(result.html.contains("class=\"page\""))
        #expect(result.hydration.components.count == 1)
        #expect(result.errors.isEmpty)
        #expect(base.layout { _ in div {} }.renderArtifact(options: .production).hasErrors)
        #expect(base.layout { slot in div { slot; slot } }.renderArtifact(options: .production).hasErrors)
        let plain = Like().renderArtifact()
        let modified = Like().cache(.none).renderer(.origin).renderArtifact()
        #expect(plain.hydration.componentIDs == modified.hydration.componentIDs)
        #expect(plain.html == modified.html)
    }
}

private struct Notice: Component {
    static let componentIdentity: String? = "fixture.notice"
    var cache: ComponentCachePolicy { .deployment(varyingBy: ["en"]) }
    var content: PublishedContent { return PublishedContent("<i>ordinary</i>") }
}

extension ComponentRenderingTests {
    @Test func resourcePlacementAndPrivacyAreLocalToTheBoundary() throws {
        let notice = Notice()
        let key = try #require(notice.cache.key(deployment: "release", publication: nil, identity: Notice.componentIdentity))
        let entry = PublishedContent("<i>published</i>", edgeInsertion: "<!--notice-->")
        let manifest = ComponentResources(deployment: "release", entries: [key: entry])
        let origin = HTMLRenderOptions.production.withResources(manifest, edgeDeployment: "old")
        let paired = HTMLRenderOptions.production.withResources(manifest, edgeDeployment: "release")
            .withBrowserHydrationMarkers(false).withClientHandlerClosures(false)
        #expect(notice.renderArtifact(options: origin).html == "<i>published</i>")
        #expect(notice.renderer(.edge).renderArtifact(options: origin).hasErrors)
        #expect(notice.renderer(.edge).renderArtifact(options: paired).html == "<!--notice-->")
        #expect(notice.renderer(.origin).renderArtifact(options: paired).html == "<i>published</i>")
        #expect(notice.cache(.forbidden).cache(.deployment()).renderArtifact(options: paired).html == "<i>ordinary</i>")
        #expect(notice.cache(.deployment()).renderArtifact(options: paired).html == "<i>ordinary</i>")
        let wrapped = div { notice }.cache(.none)
        #expect(wrapped.renderArtifact(options: paired).html == "<div><!--notice--></div>")
        #expect(wrapped.renderer(.edge).renderArtifact(options: paired).hasErrors)
    }
}

private struct Article: Component {
    let text: String
    var cache: ComponentCachePolicy { .versioned }
    var content: some Component { p(text) }
}

extension ComponentRenderingTests {
    @Test func pageConstraintsNeverReplaceSiblingContent() {
        let pair = div { Article(text: "one"); Article(text: "two") }.cache(.static)
        let result = pair.renderArtifact(options: .production)
        #expect(result.html == "<div><p>one</p><p>two</p></div>")
        #expect(result.sharing == .requiresVersion)
        #expect(!result.hasErrors)
        let blocked = div { pair; p("private").cache(.never).cache(.static) }.cache(.versioned)
        #expect(blocked.renderArtifact(options: .production).sharing == .prohibited)
        #expect(Article(text: "x").cache(.disabled).cache(.versioned).renderArtifact().sharing == .prohibited)
        #expect(Article(text: "x").cache(.static).renderArtifact().sharing == .prohibited)
        #expect(Like().cache(.never).renderArtifact().hydration.componentIDs == Like().renderArtifact().hydration.componentIDs)
    }
}

private struct ConditionalArticle: Component {
    let cache: ComponentCachePolicy
    var content: some Component { p("article") }
}

extension ComponentRenderingTests {
    @Test func aDeclarationCanBeDisabledOrPermanentlyPrivate() {
        let optional = ConditionalArticle(cache: .disabled)
        let personal = ConditionalArticle(cache: .never)
        #expect(optional.renderArtifact().sharing == .prohibited)
        #expect(optional.cache(.versioned).renderArtifact().sharing == .requiresVersion)
        #expect(personal.cache(.static).renderArtifact().sharing == .prohibited)
        #expect(optional.cache(.static).cache(.never).renderArtifact().sharing == .prohibited)
    }
}

# Changelog

## 0.22.1 - 2026-12-28

- Use the Markdown link label for the YouTube player title. Only an explicit `.caption(_:)` adds a visible watch link below the player.

## 0.22.0 - 2026-12-28

- Render article Markdown directly in SwiftHTML, with an inspectable document, heading offsets, and custom link and image components. The portable syntax is a subset of Markdown.
- Register standalone link embeds in order with `.embed(YouTube.self)` or your own `MarkdownEmbed` component. Ordinary links remain links by default.
- Use `YouTube(videoID:)` independently with a caption and a lazy, privacy-enhanced player. The player supports SwiftWeb rendering without raw inline styles.
- Exercise the same article rendering path on native Swift, WebAssembly and Embedded WebAssembly.

## 0.21.0 - 2026-12-18

- Declare component cache policy with `.automatic`, `.disabled`, `.never`, `.static` and `.versioned`. Earlier spellings remain available.
- Expose document sharing restrictions on render artifacts so a nested component can require a verified revision or prevent sharing.
- Preserve source order for hydration lookup and build the offset index only when needed.

## 0.20.0 - 2026-12-18

- Declare reuse and placement with Component.cache, Component.renderer and their scoped modifiers.
- Reuse trusted PublishedContent with deployment or publication keys independent of DOM position. Preserve client state, event handlers and hydration boundaries.
- Wrap a document body with layout(_:) while preserving its head and attributes. Report missing or duplicate body insertion and unsupported placement.

## 0.19.0 - 2026-12-16

- Render markup-only descendants of client components without extra hydration boundaries.
- Export mounted client subtrees directly from the render graph while preserving mount identity and order.

## 0.18.0 - 2026-12-15

- Equatable state and binding writes skip redundant invalidations outside rendering. Concurrent writers recheck the slot revision before recording a transition.
- Snapshot decoding uses Foundation's JSONDecoder for supported platforms. Tests cover data, integer bounds and nested values.
- The portable state fixture checks reentrant comparisons alongside mutation transactions.

## 0.16.0 - 2026-09-06

| Area | Included |
|---|---|
| State invalidation | Adds `StateStore.setInvalidationHandler(_:)` so runtime owners can schedule reconciliation after a component becomes dirty. Notifications are coalesced per dirty cycle and invoked after the store mutex is released. |
| Validation | Keeps the state mutation path and its host regression coverage, including the one-notification-per-cycle and post-lock callback contract. |
| Toolchain | Pins the release documentation and WASM example commands to the `swift-6.4.x-DEVELOPMENT-SNAPSHOT-2026-08-14-a` toolchain and matching Swift SDKs. |

## 0.15.0 - 2026-08-06

| Area | Included |
|---|---|
| Macro toolchain | Updates SwiftSyntax to `603.0.2`, keeping SwiftHTML's macro implementation on the Swift 6.4-compatible release line used by downstream packages. |
| Validation | Verifies the Native package tests and Standard and Embedded WASM client-runtime builds with the pinned Swift 6.4 snapshot. |

## 0.14.0 - 2026-07-30

| Area | Included |
|---|---|
| Standard WASM | Lowers environment modifiers, modified content, and `ForEach` execution into fixed `ComponentContent` storage so rendering does not depend on cross-module generic field metadata recovery at runtime. |
| Keyed content | Keeps `ForEach` key rendering, duplicate diagnostics, stable identity, and linear-time behavior while tracking duplicate identities by their rendered strings instead of generic `Set<Key>` storage. |
| API compatibility | Preserves the public generic builder APIs and keeps `ComponentContent` as builder-produced storage rather than exposing a new public construction path. |
| Validation | Verifies Native tests, Standard and Embedded WASM executable links, package generation, and a downstream SwiftWeb Storyboard bootstrap that reaches the browser-ready state. |
| Documentation | Uses the tagged `0.14.0` dependency syntax and documents the fixed runtime storage boundary used by typed builders. |

## 0.13.0 - 2026-07-28

| Area | Included |
|---|---|
| Browser runtime | Replaces dictionary-backed hydration index and DOM node storage paths that trap under the pinned Standard WASM runtime while preserving indexed lookup and update behavior. |
| Portability | Validates the client runtime storage changes against Native, Standard WASM, and Embedded WASM builds from the pinned Swift 6.4 snapshot. |

## 0.12.0 - 2026-07-27

| Area | Included |
|---|---|
| Component API | Breaking: component declarations now expose `Content` through `content` and use `@ComponentBuilder`. The builder preserves structural composition without the removed public tuple component implementation. Migrate custom components from `Body` / `body` to `Content` / `content`. |
| Documents | Adds `HTMLDocument` as the typed document entry point, including root environment propagation into both `head` and `body`, rendering support, and Xcode preview support. |
| Hydration | Stabilizes component identity across Native and WASM, makes restored state installation atomic, prevents duplicate state slots, and restores indexed browser hydration lookup. |
| Runtime | Makes DOM command batches atomic, supports sparse DOM node identifiers without trapping, and expands the portable JSON decoder to inherited `Codable` payloads and Base64 `Data`. |
| Portability | Moves the package to the pinned Swift 6.4 development snapshot and validates Native, standard WASM, and Embedded WASM builds from the same toolchain snapshot. Shared mutable state uses the same `Synchronization.Mutex` contract across profiles. |
| Embedded WASM | Adds a measured standard-versus-Embedded client runtime example and keeps Thread/Dispatch execution outside the Embedded build path. |
| Documentation | Updates README, DocC, and the generated reference for the component builder, documents, hydration, previews, and the Swift 6.4 WASM workflow. |

## 0.9.1

| Area | Included |
|---|---|
| Preview | Fixes a regression from 0.9.0 where the preview surface used `@_exported import WebKit` / `DeveloperToolsSupport`. Those leaked through any package that re-exports `SwiftHTML` (e.g. a server runtime) and broke unrelated type lookups downstream. The `#Preview` expansion now names only `SwiftHTML` SPI (`_HTMLPreviewRegistry`, `_HTMLPreviewValue`, `_makeHTMLPreview`), so WebKit and DeveloperToolsSupport stay regular imports inside `SwiftHTML` and nothing leaks. `import SwiftHTML` alone still writes a preview. |

## 0.9.0

| Area | Included |
|---|---|
| Preview | Adds SwiftHTML's own `#Preview { ... }` macro. Xcode's canvas discovers previews by the macro name `Preview`, so a single `import SwiftHTML` — no `import DeveloperToolsSupport`, no `#if DEBUG` guard — renders SwiftHTML content in an Xcode preview through a `WKWebView`. No SwiftUI dependency. |
| Preview | Moves the preview surface (`HTMLPreview`, `HTMLPreviewRenderer`) into `SwiftHTML` and replaces the SwiftUI-based `HTMLPreview` view with a WebKit-backed one. `HTMLPreview` is now a function returning `WKWebView`; the former SwiftUI `HTMLPreviewHost` is removed. |
| Preview | Gates the whole surface behind `#if DEBUG && canImport(WebKit)`, so release servers and WebAssembly builds link neither WebKit nor DeveloperToolsSupport. The `#Preview` macro plugin is a host-only build tool, excluded from WASM/Linux. |
| Package | `SwiftHTMLPreview` is now a compatibility re-export of `SwiftHTML`; existing `import SwiftHTMLPreview` code keeps resolving the preview types. |

## 0.8.0 - 2026-06-28

| Area | Included |
|---|---|
| Client runtime | Renames the static client runtime product from `SwiftHTMLEmbedded` to `SwiftHTMLClientRuntime`, with `ClientHTML*` and `ClientDOMHost` APIs replacing the old `EmbeddedHTML*` names. The source is now named by runtime responsibility rather than the Embedded Swift compiler profile. |
| WASM profiles | Replaces `SWIFTHTML_EXPERIMENTAL_EMBEDDED_WASM=1` with `SWIFTHTML_CLIENT_RUNTIME_PROFILE=embedded`. The same `SwiftHTMLClientRuntime` source builds under both standard WASM and Embedded Swift WASM. |
| Hydration | Caches the previous browser hydration index inside `HydrationRuntimeSession`, avoiding a duplicate full index export on each flush. |
| Documentation | Updates README, runtime docs, tests, and the EmbeddedWasm example to describe standard WASM and Embedded Swift as compiler profiles rather than separate source families. |

## 0.7.1 - 2026-06-25

| Area | Included |
|---|---|
| CSS | Adds typed `@container` stylesheet items through `StylesheetItem.container` and the `container(_:)` stylesheet builder helper. |

## 0.7.0 - 2026-06-25

| Area | Included |
|---|---|
| Environment | Breaking: Environment reads and writes now use SwiftUI-style key paths. Use `@Environment(\.value)` and `.environment(\.value, newValue)` instead of passing an `EnvironmentKey` type. The key-type storage and client snapshot registry remain internal framework mechanisms. |
| Context | `ContextKey` values are still read with `@Context(Key.self)`, but providers should expose an `EnvironmentValues` computed property and write through `.environment(\.value, newValue)`. There is no separate context provider. |
| CSS | Exposes typed style declaration access and typed attribute transform hooks so framework layers can inspect and rewrite structured style attributes before rendering. |
| Concurrency | SwiftHTML HTML values are `Sendable` where appropriate, aligning component/rendering contracts with Swift 6 strict concurrency. |
| Embedded | Adds the Embedded SwiftHTML WebAssembly support package and tests. |
| Documentation | Updates Environment, CSS, and runtime docs to describe the current SwiftUI-style API and removes stale styling-system wording. |

## 0.6.6 - 2026-06-22

| Area | Included |
|---|---|
| Docs | Document the timing/at-rule primitives (`media`/`supports`/`startingStyle`/`keyframes` + `TimingFunction`) under Styling, and `Transaction`/`TransactionAnimation` under State And Hydration. Documentation only — no code changes since 0.6.5. |

## 0.6.5 - 2026-06-22

| Area | Included |
|---|---|
| WASM | `withEnlargedStack` now runs its work directly on WASI, which has no `Thread`/`DispatchSemaphore`. This restores WebAssembly compilation of the package (the enlarged-stack worker is a non-WASI render path only). |
| Transaction | New `Transaction` reactivity context carrying a lowered `TransactionAnimation` (CSS transition timing + duration), plus a `BrowserDOMHost.apply(_:currentIndex:animation:)` overload (default ignores it) so a host that mutates the live DOM can animate an update's changes. This backs SwiftUI-style `withAnimation` in the presentation layer; `StateStore`, `flush`, and `HydrationRuntimeUpdate` are unchanged. |

## 0.6.4 - 2026-06-22

| Area | Included |
|---|---|
| Timing | `TimingFunction.spring` drops its unused `duration` parameter — the easing is normalized over its timeline, so the caller sets duration as the transition/animation duration rather than a curve parameter. The factory is now `spring(bounce:)`. |

## 0.6.3 - 2026-06-22

Adds CSS animation primitives.

| Area | Included |
|---|---|
| Timing | New `TimingFunction` value type: cubic-bezier presets (`ease`/`easeIn`/`easeOut`/`easeInOut`/`linear`), `cubicBezier`, `steps`, and `spring(duration:bounce:)` approximated as a sampled `linear()` easing. |
| At-rules | `Stylesheet` models `@media`/`@supports`/`@starting-style`/`@keyframes` as typed items (`media`/`supports`/`startingStyle`/`keyframes` + `Keyframe`), so a stylesheet needs no raw CSS strings. `Stylesheet.items` is the full list; `Stylesheet.rules` still returns the flat top-level rules. |

## 0.6.2 - 2026-06-22

Hardens the runtime against silent failures.

| Area | Included |
|---|---|
| State | A `@State` snapshot whose type matches its slot but fails to decode now reports the failure to stderr instead of silently resetting the value to its default during hydration. Restores that are impossible by design (non-JSON encoding, non-`Decodable` type) still fall through to the default quietly. |
| Rendering | The enlarged-stack render worker always signals its completion semaphore via `defer`, so an abnormal worker exit surfaces as the `box.take()` precondition failure instead of deadlocking the calling thread. |

## 0.6.1 - 2026-06-22

Removes the `@HTMLAttributeBuilder` introduced in 0.6.0. Swift cannot express a clean per-line attribute syntax — consecutive leading-dot factories chain into method calls, and lowercase attribute functions collide with the same-named tag types — so the builder did not improve on plain attribute arrays. The enlarged-stack rendering fix from 0.6.0 is unaffected.

| Area | Included |
|---|---|
| Attributes | Removed `@HTMLAttributeBuilder` and its `Element` / container / void tag initializers. Compose attributes with initializer arguments and arrays, as before. |

## 0.6.0 - 2026-06-21

Fixes deep-tree rendering and adds a declarative attribute builder.

| Area | Included |
|---|---|
| Rendering | `HTMLRenderer.render` now builds and serializes on a dedicated enlarged-stack thread so deeply composed (statically typed) trees no longer overflow the runtime's type-metadata decoder. No type erasure of the public DSL. |
| Attributes | New `@HTMLAttributeBuilder` and matching `Element` / container / void tag initializers compose conditional or assembled attribute lists declaratively (`if`/`switch`/`for`, plus `[HTMLAttribute]` splicing) instead of `(cond ? [x] : []) + extra`. |
| Documentation | README and `docs/SwiftHTML.md` document the attribute builder. |

## 0.5.0 - 2026-06-19

Simplifies Xcode preview support by using SwiftUI's built-in `#Preview` as the only preview discovery entry point.

| Area | Included |
|---|---|
| Preview | Replaced the freestanding preview macro with the `HTMLPreview` SwiftUI view. |
| API | Removed public preview configuration and viewport types; use `.style(_:)`, `.language(_:)`, `.baseURL(_:)`, and `.renderOptions(_:)` on `HTMLPreview`. |
| Package | Removed the SwiftSyntax macro dependency from `SwiftHTMLPreview`. |
| Documentation | Updated README and DocC examples to use `#Preview { HTMLPreview { ... } }`. |

## 0.3.0 - 2026-06-17

Promotes state and hydration runtime contracts for client WASM runtimes and component-level HMR.

| Area | Included |
|---|---|
| State | New `StateStoreSnapshot`, `StateSnapshotValue`, `StateSnapshotError`, and `StateSchema` public contracts. |
| Hydration | Browser hydration component records now carry state slots and derived state schema hashes. |
| Loading | `ClientComponentAsset` now includes state and environment schema hashes for split WASM loading. |
| Runtime | `StateStore` can snapshot and restore Codable state behind a schema guard. |
| Documentation | README and DocC now describe runtime snapshot and schema preservation semantics. |

## 0.2.0 - 2026-06-17

Adds Xcode preview support for SwiftHTML.

| Area | Included |
|---|---|
| Preview | New `SwiftHTMLPreview` product with `#HTMLPreview`, `HTMLPreviewHost`, `HTMLPreviewRenderer`, `HTMLPreviewConfiguration`, and `HTMLPreviewViewport`. |
| Macro | New `SwiftHTMLPreviewMacros` target that expands `#HTMLPreview` directly to SwiftUI `#Preview` while forwarding preview traits. |
| Documentation | README and DocC coverage for preview usage, configuration, and build behavior. |
| Tests | Preview renderer tests, compile smoke tests, and macro expansion tests. |
| Tooling | Swift package tools version remains Swift 6.3. |

## 0.1.0 - 2026-06-16

Initial public release.

| Area | Included |
|---|---|
| HTML DSL | Lowercase HTML tags, typed attributes, text initializer shortcuts, raw HTML, and builder control flow. |
| Components | `Component`, `ServerComponent`, `ClientComponent`, `@State`, `Binding`, and environment propagation. |
| Rendering | HTML string rendering, render artifacts, diagnostics, hydration manifests, and internal graph diffing. |
| CSS | `Style`, generated standard CSS property helpers, `@StyleBuilder`, `Stylesheet`, `CSSRule`, and `@StylesheetBuilder`. |
| Hydration | Browser hydration indexes, DOM patch commands, command batches, and browser host contracts. |
| Loading | Split WASM bundle manifests, load plans, and loading runtime contracts. |
| Actions | `ActionRepresentable`, `Action`, `ActionField`, and hidden-field rendering contracts. |

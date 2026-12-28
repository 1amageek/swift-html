# State updates and restoration

For a statically Equatable state or binding, writing the current stored
value outside rendering preserves the pending mutations, dirty flags and
invalidation count. Equality runs outside the store lock against a captured
slot. The read is the linearization point of a skipped write. First writes,
render projections and unconstrained values retain their write semantics.
A changed write records the transition and notifies after unlocking.
Snapshot decoding follows JSONDecoder, including base64 Data, integer bounds,
nested containers and inheritance. Test these contracts in StateInvalidationTests,
SwiftHTMLJSONDecoderTests and the portable state fixture.

Concurrent writes must also obey this rule. After an out-of-lock comparison,
commit a change only if the slot still has the observed revision (including
absence). Retry against its current value on conflict. Installing or restoring
a value must never reuse a live revision. StateInvalidationTests overlaps two
writers; the portable fixture exercises reentrant comparison.

## Structural descendants in client islands

A nested, implicit Component that contributes only markup must render that markup
without allocating a separate hydration boundary. The render-local builder owns
the decision after evaluating content and diagnostics. Keep every explicit
ClientComponent, state owner, environment or capability reader, handler owner
(including lifecycle), and server-slot owner. Children retain their own paths,
identities and event bindings. Branches may gain or lose behavior on a later
render. Verify initial rendering, nested interactive descendants, updates and
slot ownership in the hydration tests and the paired browser application.

## Client subtree export

The render graph owns node selection. A client export visits the union of
mounted component subtrees in graph order, including structural descendants
needed for reconciliation. Exclude server ancestors and unrelated siblings
before constructing records. Root parents outside the union become nil.
Keep original IDs, slot boundaries, first handler ownership, and a separate
whole-document allocation ceiling even for empty projections. Full export
remains available. Verify both exports against the same rendered artifacts.

## Component rendering decisions
Component.cache and renderer are independent, default to unspecified and automatic,
and apply to the next component only. The closest modifier wins per attribute.
Explicit disable and a forbidden declaration cannot be widened. A modifier cannot
remove a declared variant or weaken publication validation. Do not derive lookup
keys from graph positions. Never record arbitrary content on a miss. Only closed,
prepublished markup can be reused outside a client island. Preserve slots,
observation, state, handlers and paths. Report invalid placement and duplicate
or missing body insertion even in production. Verify direct, erased, repeated,
nested and mixed interactive siblings on the native graph and web application.

### Hydration lookup storage
Keep one immutable record array per kind. Auxiliary lookup storage contains only
source offsets and is empty for sorted input. Preserve first occurrence, sparse
IDs, original order, serialization and lookup results after decoding.

## Document reuse constraints
A render reports the strongest component restriction, including primitives.
Automatic leaves the decision to the enclosing document. Static permits reuse
within a build. Versioned also requires matching published data. Disabled
vetoes this render, never cannot be relaxed. These constraints do not memoize
arbitrary subtrees. Only registered literal resources may skip local traversal.

## Markdown and opt-in embedding

The SwiftHTML product exposes Markdown as a synchronous, Sendable Component.
Accept a String or a reusable Markdown.Document. Parsing has no network, UI,
global registry, application dependency or render side effects. The same
source and modifiers must work on native Swift, WASM and Embedded WASM.

| Input or decision | Required result |
| --- | --- |
| Article syntax | ATX headings 1–6, paragraphs, soft and hard breaks, emphasis, strong, backtick code, fenced code, flat lists, quotes, rules, HTTP(S) links and images. Normalize CR/LF. Retain unsupported syntax as text. This is a bounded article dialect, not full CommonMark. |
| Safety | Emit typed elements and escaped text through the existing graph. Reject unsafe destinations before custom rendering. Never interpret source HTML. Limit inline nesting and retain excess content as text. |
| Inspection | Expose ordered blocks, plain text, links and images independent of embed settings. Avoid parsing rendered HTML. |
| Configuration | Heading offsets clamp to 1...6. Custom link and image builders receive usable default components. No implicit third-party player. |
| Embeds | Only a single standalone link in a top-level paragraph is eligible. Try the locally registered MarkdownEmbed types in declaration order. The first successful init(link:) supplies the component. Otherwise render the normal paragraph. Lists, quotes, headings, code, images and prose cannot embed. |
| YouTube | Independently usable component. Accept only 11 ASCII letters, digits, hyphens or underscores as the video ID. Invalid direct IDs display escaped text only. Link recognition requires a canonical HTTPS www.youtube.com/watch?v= destination and a nonempty plain label. Use the escaped label as the iframe title. Render a visible linked figcaption only for an explicit `.caption(_:)`. Preserve ordinary Markdown links. Render a lazy privacy-enhanced iframe with intrinsic dimensions, native preview, no raw style, no srcdoc and no autoplay. |

MarkdownTests cover the public API, ordered dispatch, escaped text, rejected
contexts and graph composition. Run the portable consumer with Swift 6.4.1
and matching SDKs. Verify the Calendar consumer against localized article
fixtures and the actual embedded Worker. Existing component placement, caching,
hydration and escaping guarantees apply to provider output.

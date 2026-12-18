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

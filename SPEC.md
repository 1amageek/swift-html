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

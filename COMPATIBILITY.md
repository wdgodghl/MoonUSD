# Compatibility profile: 0.1.2

This file describes the current implementation. The final delivery scope is specified separately in [ACCEPTANCE.md](ACCEPTANCE.md); planned capabilities there are not current compatibility claims.

The expanded acceptance scope includes USDC reading, USDZ packaging, additional types/composition mechanisms and spatial/schema queries. Those extensions are not implemented by this baseline. Exclusions below describe the current code, not exclusions from the final commitment.

MoonUSD provides a bounded, independently implemented USD scene-data profile. Its Stage is a composed snapshot of supported authored data; it does not synthesize schema properties or evaluate geometry, transforms, materials, physics, or rendering.

## Supported

- Absolute prim paths with portable ASCII identifiers; colon-namespaced property names; `def`, `over`, and `class` specs and nested prims.
- Attribute declarations, defaults, whole-value blocks, `custom` and `uniform`; `bool`, `int`, `int64`, `float`, `double`, `string`, `token`, `asset` and their one-dimensional arrays.
- Attribute metadata `interpolation` (constant/uniform/varying/vertex/faceVarying) and `doc`, including field-wise composition and flattening. These fields describe primvar data; they do not evaluate geometry. Metadata belongs on the attribute declaration, not the `.timeSamples` statement.
- Two-, three-, and four-component float/double tuples and the aliases listed by `tuple_width` in `value.mbt` (including point, normal, vector, color and texture coordinates).
- Explicit relationships to absolute prim/property paths, including empty target lists. Reference targets must remain inside the imported subtree.
- Root metadata: `defaultPrim`, `upAxis`, `doc`, `customLayerData`, `metersPerUnit`, start/end time, time codes per second and frames per second. Prim metadata: `active`, `hidden`, `instanceable`, `kind`, `doc`, `customData`.
- USDA header, comments, quoted strings and common escapes, asset/path literals, finite numeric values, tuples, arrays and typed dictionary entries. Metadata dictionaries use canonical inferred entry types on export rather than preserving original entry type spelling.
- Strong root opinions over an ordered sublayer stack; the first sublayer is strongest. Dictionary metadata merges by key. Layer metadata comes from the layer-stack root. Conflicting property kinds or attribute types fail explicitly.
- Internal and external references, an explicit target or external `defaultPrim`, relative asset anchoring at the authoring layer, explicit/prepend/append/delete reference opinions, reference ordering, and relationship path remapping.
- Reference imports are weaker than local opinions, including local descendant opinions. This covers the tested local/reference profile, rather than the complete LIVRPS composition algorithm.
- One variant set per Prim, multiple named options, selection/empty selection, stronger-layer selection and reference-site overrides; variant opinions can author attributes, relationships and plain descendants. Public authoring/query APIs take owned snapshots. Flattened stages contain only selected data and no variant arcs.
- Sorted finite time samples; linear interpolation for floating scalars, tuples and equally sized arrays; held interpolation for discrete values, mismatched array lengths or explicit Held mode; endpoint clamping. Stronger sample maps replace weaker sample maps, while stronger defaults suppress weaker samples.
- Deterministic lexical property/path ordering and USDA export of authored layers or a flattened Stage. Exporting an authored layer retains its reference list opinions.

`float`-family values are normalized to finite binary32 precision on authoring and interpolated queries, then stored in MoonBit Double containers. Overflow is rejected; double-family data retains binary64 precision. Integer bounds are validated. Stage inspection reports authored values, so a property without an authored default is JSON null even if a complete OpenUSD schema would provide a fallback. Attribute inspection includes an authored `metadata` object.

## Explicit boundaries

The parser rejects unsupported constructs instead of discarding them. The current profile excludes nested variants, multiple sets on the same Prim, composition arcs inside variants, payloads, inherits, specializes, relocates, reference/sublayer time offsets, relationship list edits, relative relationship paths, connections, relationship metadata, attribute metadata beyond the two fields above, Unicode identifiers, triple-delimited strings/assets, half/matrix/quaternion values, and time-sample value blocks.

Activation and instancing metadata can be read and written, but composition rejects `active = false` and `instanceable = true`. Missing dependencies, missing reference targets, cycles and conflicting types are errors. These strict errors differ from OpenUSD's warning-and-recovery behavior for some invalid scenes.

The resolver uses logical forward-slash identifiers supplied through `LayerStore`. It does not access a filesystem or network; schemes, drive letters, query/fragment identifiers, and paths escaping the store root are rejected. Asset-valued attributes retain their authored strings; there is no texture/resource resolution service.

The Node file host accepts ordinary USDA files with an explicit asset root. It discovers dependencies through the MoonBit parser, rejects directory escapes and symlink aliases, and limits loading to 1,024 layers, 8 MB per file and 64 MB total. Library parsing limits may reject a source before those byte limits are reached. Source parse failures include the logical layer identifier and coordinates; composition failures identify the affected dependency or Prim.

USDC binary crates, USDZ packaging, plugins, schema fallback, scene instances and instance proxies are not implemented. Flattening covers the profile above, not arbitrary production USD scenes.

## Bounds and tests

Default tokenization limits are 2,000,000 UTF-16 source units and 200,000 tokens per layer. Parser/composition defaults are depth 128 and 100,000 composed prims, with a maximum configurable depth of 512. Writer nesting is bounded at 128; JSON bundles accept up to 1,024 layers. These are defensive limits, not performance guarantees. Programmatic model authors should supply acyclic value containers.

`tools/verify_openusd.py` uses the separately installed `usd-core==26.11` reference and locally authored fixtures. It compares authored properties, supported metadata at each level, relationship targets and query results, then reopens MoonUSD's flattened USDA with OpenUSD and repeats the comparison. Twenty-seven fixtures exercise sublayers, references, list edits, variants, metadata, mesh data and animation; a generated MoonBit mesh is also opened with OpenUSD. Integers and booleans compare exactly; floating comparisons use relative and absolute tolerances of 1e-6. Scale tests cover 5,000 Prims, 32 hierarchy levels and 32 dependent layers. The suite is a bounded regression baseline, not a full specification certification or performance benchmark.

# Changelog

All notable changes to the `ea` gem are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- `Ea::Model::DiagramConnector` now carries `source_port` / `target_port`
  — the absolute connection points EA docks each connector endpoint
  at, derived from the `t_diagramlinks.Geometry` SX/SY and EX/EY
  offsets by ray-casting from the element center through
  center+offset to the box border (fixes #52; semantics verified
  against EA-published reference SVGs). QEA-built connectors route
  from these ports instead of edge-midpoint guesses, so arrows and
  aggregation diamonds terminate on the element border exactly where
  EA places them.
- QEA `diagram_builder` maps per-element `font_size` (EA's tenth-point
  `fontsz`, custom values only) and `font_underline` from the
  objectstyle string (fixes #53).
- `Ea::Svg::Parity::Checker` compares font-family and font-size
  histograms across all emitted text (was: first-text only), so a
  single wrong-size compartment fails the parity check (#54).

### Changed
- Dependencies: raise `moxml` to `~> 0.7` and `lutaml` to `~> 0.12`
  (moxml 0.7.1, lutaml 0.12.90)

### Fixed
- The streaming XMI metadata readers now carry the in-scope namespace
  declarations (xmi:, uml:, ...) onto reconstructed `<connector>` /
  `<element>` fragments, so moxml 0.7's strict parser no longer raises
  `Moxml::ParseError` for unbound attribute prefixes such as `xmi:idref`.
- QEA diagram coordinates are now mirrored into EA's screen-down
  space at build time (stored t_diagramobjects rects are bottom-up;
  EA's own published SVGs draw the mirrored view). Connector ports,
  Path waypoints, and bend fallbacks flip consistently, so SVG and
  SPA output matches EA's orientation exactly.
- Element font sizes stored as EA's classic defaults (fontsz 80/90)
  are treated as use-default markers: rendering falls back to the
  7pt theme size EA actually emits, and only genuinely custom sizes
  override it.
- Attribute multiplicity bounds stored as EA's "n" no longer parse
  to 1 (which silently dropped the `[1..n]` suffix); unbounded
  uppers render as `[1..n]` like EA.
- `Ea::Svg::EaEmitter::TextRenderer` no longer raises
  `TypeError: can't convert nil into Float` on degenerate placements
  with missing coordinates or font size — it renders at the origin
  with zero-width estimation instead (fixes #51; 297 of 3,702 PLATEAU
  CG3 diagrams previously crashed `ea svg --all` and shipped without
  SVG in SPA output).

## [0.6.4]

### Added
- `Ea::Spa::Projector` embeds model statistics (packages, classes,
  attributes, operations, associations, diagrams) in the skeleton
  metadata hash, restoring the stats panels in the SPA sidebar and
  welcome view.
- Classifier shards now carry relationship stubs — `generalizations`,
  `specializations`, and `associations` (with other-end id, role,
  cardinality, aggregation) — so the SPA can render inheritance and
  association tables without extra round trips.
- Diagram shards now embed the pre-rendered SVG from
  `Ea::Svg::EaEmitter::Document`, plus skeleton entries for packages
  and diagrams so every shard is addressable by id.

### Fixed
- Sharded SPA output was unbootable: `index.html` published
  `__SPA_SKELETON_URL__`/`__SPA_SEARCH_URL__`/`__SPA_SHARD_BASE__`
  globals that the frontend bundle never read (and no shard loader
  existed). The frontend now boots from skeleton.json + search.json
  and lazily fetches shards with per-request dedupe and bounded
  concurrency.
- Single-file SPA embedded the skeleton entries under
  `skeletonEntries` while skeleton.json used `entries`; both now
  emit `entries`.
- Package tree `childIds`/`classifierIds`/`diagramIds` and the
  package shard payload now derive children/classifiers/diagrams
  from the document (`parent_id`, `package_id` links) — the parser
  leaves `Package#sub_package_ids`, `Package#classifier_ids`, and
  `Package#diagram_ids` empty, which flattened the whole tree under
  an empty root.
- SPA views (class/package/diagram details, tree, search modal) are
  rewired to the `Ea::Model` shard payload shape; the header search
  modal now actually queries the search index.

## [0.5.1] — 2026-08-03

### Added
- Stereotype decorator icons now render inside element bodies via the
  new `Compartment::StereotypeIcon` module. Falls back to hardcoded
  polygons for FeatureType/Type; uses MDG-provided ShapeScript when
  available.
- OCL constraint evaluation wired into `ea validate`. Invariants from
  `t_objectconstraint` are parsed and evaluated against owning
  objects' attribute values.
- Image rendering infrastructure: `Document#emit_images` walks the
  `:images` collection and inlines `EmfRenderer` output. Gracefully
  skips when `emfsvg` returns nil (current state — upstream parser
  can't decode EA's EMF variant yet).
- Diff comparator detects `:modified` changes via `to_hash`
  comparison (was: add/remove/rename only).
- PlantUML export now emits package nesting, generalizations
  (`<\|--`), and composition arrows (`o--`, `*--`).
- JSON export uses a per-class projection schema (no more raw
  `to_hash` dumping Lutaml::Model internals).
- CHANGELOG.md with full release history.

### Changed
- `ea export xmi` now routes to the full `Ea::Transformers::QeaToXmi`
  (142 KB Sparx XMI) instead of the toy hand-rolled generator. The
  toy `Ea::Export::Xmi` namespace is deleted.

### Fixed
- Removed all `respond_to?` calls from lib code (5 sites) — replaced
  with `is_a?` type checks per the typing rule.
- Renamed `object_id` attribute to `ea_object_id` in 12 new QEA
  models to avoid collision with Ruby's `Object#object_id`.
- XSD Generator no longer hardcodes `spec/fixtures/` paths; the CLI
  layer loads fixtures and passes parsed data.
- Bumped `lycheeverse/lychee-action` v1 → v2 (dependabot alert).

## [0.5.0] — 2026-08-03

### Added — CLI commands (13 new)
- `ea diff OLD NEW` — structural comparison of two QEA files
  (`--format=html` produces a color-coded HTML report).
- `ea render NAME FILE` — unified rendering (SVG/PNG/PDF via
  rsvg-convert or ImageMagick).
- `ea export SUB FILE` — exports: `xmi`, `json`, `json-schema`,
  `plantuml`, `xsd`.
- `ea mdg ACTION` — list registered MDG technologies, show
  stereotype details, list all stereotypes.
- `ea lint FILE` — model quality checks (naming convention,
  orphan elements, duplicate names, cyclic generalizations,
  missing stereotypes).
- `ea query FILE` — filter elements via a chainable DSL
  (by type, package, stereotype, name).
- `ea info NAME FILE` — show details of a single element.

### Added — Subsystems
- `Ea::Sources::Qea::Xref` — parser for `t_xref.Description`
  (stereotype applications, tagged-value specs, legend definitions).
- `Ea::Mdg::StereotypeAliasRegistry` — canonicalizes variant
  stereotype spellings via GMLStereotypes.xml.
- `Ea::Export::Xsd::Generator` — GMLClassMapping-driven XSD
  schema generation.
- `Ea::Export::JsonSchema::Generator` — JSON Schema (draft
  2020-12) export.
- `Ea::Export::Json::Generator`, `Ea::Export::PlantUml::Generator`
  — JSON and PlantUML exports.
- `Ea::Image::EmfRenderer` — lazy emfsvg adapter for EMF→SVG.
- `Ea::Render::ImageConverter` — SVG → PNG / PDF via system tools.
- `Ea::Lint` — engine + 5 rules (OCP: new rule = new class).
- `Ea::Ocl` — OCL invariant parser + evaluator (subset: exists,
  forAll, matches, and/or/not, attribute access).
- `Ea::Shapescript` — ShapeScript parser + renderer with
  variables, arithmetic, conditionals, subshapes, labels.
- `Ea::Svg::EaEmitter::Element::HeaderLinePipeline` — OCP-friendly
  provider chain replacing the monolithic HeaderLines module.
- `Ea::Svg::EaEmitter::Element::StereotypeIconRenderer` — emits
  stereotype decorator icons inside element bodies.

### Added — QEA table coverage (24 → 43 tables)
- `t_image`, `t_glossary`, `t_lists`, `t_versions`, `t_phase`,
  `t_authors`, `t_secrypt`, `t_palette`, `t_paletteitem`,
  `t_implement`, `t_roleconstraint`, `t_objectproblems`,
  `t_objectrisks`, `t_objecttests`, `t_objecteffort`,
  `t_objectresource`, `t_objectscenarios`, `t_objectrequires`,
  `t_objecttrx`.

### Changed
- `Ea::Svg::EaEmitter::Element::HeaderLines` is now a thin alias
  to the new `HeaderLinePipeline` (OCP provider chain).
- Per-label styling fields (`BLD`, `ITA`, `UND`, `CLR`, `ALN`,
  `DIR`, `ROT`) parsed from `t_diagramlinks.Geometry`.
- Six new PDATA flag accessors on `Ea::Diagram::DisplayConfig`:
  `ShowEStereo`, `ShowSN`, `OpParams`, `UseAlias`, `SuppCN`,
  `ShowCons`, `ScalePI`.
- `TableReader#table_exists?` — DatabaseLoader skips missing
  tables gracefully instead of raising.
- `Ea::Export::Xmi` removed — `ea export xmi` now routes through
  the established `Ea::Transformers::QeaToXmi` (full-fidelity
  Sparx round-trip) instead of a toy generator.

### Removed
- `Ea::Codegen` — speculative. We don't know what EA's actual
  codegen does, so building our own was wrong.
- Plugin system TODO — not needed.
- Liquid template integration TODO — `lutaml` already
  supports liquid drops natively.

### Fixed
- Replaced all `respond_to?` calls in lib code with `is_a?`
  type checks.
- Renamed `object_id` attribute to `ea_object_id` in 12 new
  QEA models to avoid collision with Ruby's `Object#object_id`.

### Spec coverage
- 1974 examples, 0 failures, 55 pending.

## [0.4.0] — 2026-07-21

Initial public release of the standalone parser (QEA + Sparx XMI),
diagram SVG rendering, and UML bridge.

## [0.1.0] — 2026-05-23

- Initial release

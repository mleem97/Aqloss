---
type: "query"
date: "2026-12-14T15:24:22.691160+00:00"
question: "Should `Rust Core API Types` be split into smaller, more focused modules?"
contributor: "graphify"
outcome: "useful"
source_nodes: ["Rust Core API Types"]
---

# Q: Should `Rust Core API Types` be split into smaller, more focused modules?

## Answer

No. The community mixes declarations from rust/src/api.rs with generated FRB Dart and Rust codecs, so low cohesion reflects a type and codegen bucket rather than a module. The API surface is defined in rust/src/api.rs and regenerated; do not restructure generated code by hand.

## Outcome

- Signal: useful

## Source Nodes

- Rust Core API Types
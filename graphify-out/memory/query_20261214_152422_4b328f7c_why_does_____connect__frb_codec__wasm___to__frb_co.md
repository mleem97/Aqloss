---
type: "query"
date: "2026-12-14T15:24:22.201171+00:00"
question: "Why does `_` connect `FRB Codec (WASM)` to `FRB Codec (IO)`, `lib/services`, `Rust API Surface`, `lib/src/rust`?"
contributor: "graphify"
outcome: "useful"
source_nodes: ["_"]
---

# Q: Why does `_` connect `FRB Codec (WASM)` to `FRB Codec (IO)`, `lib/services`, `Rust API Surface`, `lib/src/rust`?

## Answer

`_` is a label collision, not one entity: anonymous members in lib/src/rust/frb_generated.web.dart (degree 83), lib/plugins/plugin_io_service.dart (degree 42) and lib/src/rust/lib.freezed.dart (degree 2) all carry the label `_`. The bridge is an artifact of label-based question generation. Treat them as three unrelated nodes and do not refactor anything because of this question.

## Outcome

- Signal: useful

## Source Nodes

- _
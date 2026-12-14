---
type: "query"
date: "2026-12-14T15:24:21.715617+00:00"
question: "Why does `()` connect `Rust Core API Types` to `rust/src`, `Metadata Cache`, `Rust Logging`, `FLAC Decoder` and others?"
contributor: "graphify"
outcome: "useful"
source_nodes: ["()"]
---

# Q: Why does `()` connect `Rust Core API Types` to `rust/src`, `Metadata Cache`, `Rust Logging`, `FLAC Decoder` and others?

## Answer

`()` is not an abstraction: it is the single AST node rust_src_frb_generated for an anonymous function in the generated flutter_rust_bridge dispatcher (rust/src/frb_generated.rs, degree 78). It bridges many rust/src communities because the generated dispatcher calls every API exposed from rust/src/api.rs. Do not treat it as architecture and never hand-edit it; regenerate with flutter_rust_bridge_codegen generate after Rust API changes.

## Outcome

- Signal: useful

## Source Nodes

- ()
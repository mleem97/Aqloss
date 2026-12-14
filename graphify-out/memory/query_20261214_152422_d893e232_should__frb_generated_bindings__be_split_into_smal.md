---
type: "query"
date: "2026-12-14T15:24:22.022590+00:00"
question: "Should `FRB Generated Bindings` be split into smaller, more focused modules?"
contributor: "graphify"
outcome: "useful"
source_nodes: ["FRB Generated Bindings"]
---

# Q: Should `FRB Generated Bindings` be split into smaller, more focused modules?

## Answer

No. That community is generated bridge code (AqlossCoreApiImpl, frb_generated.io/web.dart, dco_* codecs). Its low cohesion is expected from flat repetitive codec functions, not a design smell. It is regenerated, never split by hand: change rust/src/api.rs and run flutter_rust_bridge_codegen generate.

## Outcome

- Signal: useful

## Source Nodes

- FRB Generated Bindings
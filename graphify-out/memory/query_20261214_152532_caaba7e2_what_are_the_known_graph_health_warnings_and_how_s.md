---
type: "query"
date: "2026-12-14T15:25:32.449500+00:00"
question: "What are the known graph health warnings and how should an agent treat them?"
contributor: "graphify"
outcome: "useful"
---

# Q: What are the known graph health warnings and how should an agent treat them?

## Answer

The build reports 419 dangling-endpoint edges, 7 self-loop edges and same-endpoint collapsed edges (59 directed / 65 undirected). Their exact cause was not audited; treat them as known and bounded. The graph stays usable as a navigation map: verify specific facts in the source files, and triage the warnings on each rebuild instead of ignoring them. Never hand-edit graph.json or generated extraction files - if a warning grows, inspect the source files that changed.

## Outcome

- Signal: useful
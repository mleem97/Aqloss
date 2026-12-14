---
type: "query"
date: "2026-12-14T15:24:22.534474+00:00"
question: "Why does `AudioEngine` connect `rust/src` to `Rust Core API Types`, `Audio Decoder`, `Metadata Cache`, `Rust Logging`, `FLAC Decoder`?"
contributor: "graphify"
outcome: "useful"
source_nodes: ["AudioEngine"]
---

# Q: Why does `AudioEngine` connect `rust/src` to `Rust Core API Types`, `Audio Decoder`, `Metadata Cache`, `Rust Logging`, `FLAC Decoder`?

## Answer

AudioEngine (rust/src/audio_engine.rs, degree 54) is the central player type of the Rust engine: it owns playback, decoder/output wiring, DSP and plugin dispatch, so it legitimately bridges those communities. This is expected core-type coupling. Reduce it only by extracting collaborators, not by splitting the node; keep FRB-unexposed helpers private.

## Outcome

- Signal: useful

## Source Nodes

- AudioEngine
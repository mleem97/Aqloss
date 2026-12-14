---
type: "query"
date: "2026-12-14T15:24:21.840196+00:00"
question: "What connects `kAppVersion`, `kAppBuildNumber`, `uninstall` to the rest of the system?"
contributor: "graphify"
outcome: "useful"
source_nodes: ["kAppVersion", "kAppBuildNumber", "uninstall"]
---

# Q: What connects `kAppVersion`, `kAppBuildNumber`, `uninstall` to the rest of the system?

## Answer

kAppVersion and kAppBuildNumber are generated constants: tool/sync_version.dart writes them into lib/app_version.dart and installer/lib/app_version.dart, so each is a leaf (degree 1). `uninstall` is four unrelated functions sharing a label (installer/lib/main.dart, installer/lib/services/uninstall_service.dart, lib/providers/plugin_provider.dart, lib/plugins/plugin_registry.dart). The graph is dominated by leaves (4,531 nodes have degree <= 1) because it is symbol-level; use file or community level for architecture questions. Maintain versions only via version.yaml plus dart tool/sync_version.dart.

## Outcome

- Signal: useful

## Source Nodes

- kAppVersion
- kAppBuildNumber
- uninstall
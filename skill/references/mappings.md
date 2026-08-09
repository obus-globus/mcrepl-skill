# Mappings, namespaces, and the cache

## Model

Namespaces are exact identifiers, composed as a directed weighted graph — never heuristic. Source namespaces you write in: `mojmap`, `yarn`, `mcp`, `feather`, `runtime` (identity — code already targets the running names). Runtime namespaces code lands in: side-scoped Mojang-obfuscated, Fabric `intermediary`, Forge SRG generations, or `mojmap` itself (modern Forge ≥1.20.6, NeoForge, unobfuscated 26.1+).

Preparation picks a deterministic shortest path, e.g. `MCP → SRG → official`, `Feather → Calamus → official → Intermediary`, `Mojmap → official → Intermediary`, then materializes only the selected edges with checksum validation. Mappings are not restricted by loader convention: MCP source can target Fabric, Yarn source can target Vanilla or Forge, whenever an exact graph exists. Missing/ambiguous edges fail closed naming the unavailable transition. Verbose compilation reports `graphPath`, `graphCost`, and per-edge providers.

## Provider coverage (built-in catalog)

| Family | Coverage |
|---|---|
| Vanilla 1.14.4+ | dynamic official Mojmap provider (any exact manifest version publishing side mappings) |
| Vanilla 1.7.10–1.14.3 | all 32 releases pinned: all have Feather profiles, 21 also MCP |
| Fabric | all 47 releases; Yarn required 1.14–1.14.3, Mojmap from 1.14.4, Yarn additionally pinned where noted (e.g. 1.21.4); no Yarn profile for 26.2 (Mojmap is its friendly default) |
| Legacy Fabric 1.7.10–1.13.2 | all 16 releases, pinned Legacy Yarn/Intermediary |
| Forge | all 54 releases: MCP through 1.14.3 (classic/compressed SRG, TSRG1), Mojmap+TSRG1 1.14.4–1.16.5, official TSRG2 1.17.1–1.20.4, Mojmap identity from 1.20.6 |
| NeoForge | all 22 releases, Mojmap |

Caveats: universal compile classpaths expose Minecraft classes only — Fabric API, loader dev artifacts, and target mods are not automatic universal compile dependencies (attached `run` does see the live mod classpath). Forge compile inputs are unpatched, so Forge-added Minecraft members are not claimed.

## Cache and offline

Artifacts (game JARs, mappings, generated named compile JARs) download on demand into the platform user cache — they are never inside `mcrepl.jar`. Control with `--cache=<dir>` or `-Dmcrepl.cache=<dir>`, `--offline` (forbid downloads; works once the exact artifacts are cached), `--refresh` (refresh provider references; conflicts with `--offline`).

`mappings status [--minecraft=<v>] [--loader=<l>]` is read-only JSON: the pinned catalog, the dynamic Vanilla policy, and per-version availability/certification — use it to answer "can I compile friendly-name source for this target?" without attaching.

## Rules that bite

- **Reflection strings are never remapped.** The remapper rewrites bytecode references only. `Class.forName`, `getDeclaredField("...")`, mixin-style string selectors in *arbitrary* strings, and resource-name lookups keep the literal you wrote — which must therefore be the **runtime** name (SRG `field_…`/`func_…` on old Forge, obfuscated on old Vanilla). Direct typed calls in the same file are remapped fine.
- Exact identity is fail-closed: `auto` requires authoritative evidence for version + runtime namespace. If detection can't prove it, pass `--minecraft=<exact>` (and, rarely, `--loader`); overrides are honest but mark the result `overridden`, not `certified`.
- Errors name the failed stage: identity, resolution, download, mapping parse, compile classpath, compilation, remap, verification, transport, definition, or invocation — trust that label when diagnosing.

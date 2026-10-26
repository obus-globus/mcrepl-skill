# Mappings, namespaces, and the cache

## Model

Namespaces are exact identifiers, composed as a directed weighted graph — never heuristic. Source namespaces you write in: `mojmap`, `yarn`, `mcp`, `feather`, `runtime` (identity — code already targets the running names; the default). Runtime namespaces code lands in: side-scoped Mojang-obfuscated, Fabric `intermediary`, Forge SRG generations, or `mojmap` itself (Forge ≥1.20.6, NeoForge ≥1.20.2, unobfuscated 26.1+).

Preparation picks a deterministic shortest path, e.g. `MCP → SRG → official`, `Feather → Calamus → official → Intermediary`, `Mojmap → official → Intermediary`, then materializes only the selected edges with checksum validation. Mappings are not restricted by loader convention: MCP source can target Fabric, Yarn source can target Vanilla, Forge, or NeoForge (e.g. Yarn 1.21.4 on NeoForge 1.21.4), whenever an exact graph exists. When there is no route, the loader's own provider says which namespaces it accepts. Verbose compilation reports `graphPath`, `graphCost`, and per-edge providers; identity profiles report zero mapping steps.

## Provider coverage (built-in catalog)

`mappings status` lists 195 pinned profiles plus the dynamic Vanilla Mojmap policy:

| Family | Coverage |
|---|---|
| Vanilla 1.14.4+ | dynamic official Mojmap provider (any exact manifest version publishing side mappings) |
| Vanilla 1.7.10–1.14.3 | all 32 releases pinned: all have Feather profiles, 21 also MCP |
| Fabric | all 48 releases; Yarn required 1.14–1.14.3, Mojmap from 1.14.4, Yarn additionally pinned for 1.21.4; no Yarn profile for 26.1+ (Mojmap is their friendly default) |
| Legacy Fabric 1.7.10–1.13.2 | all 16 releases, pinned Legacy Yarn/Intermediary; compile classpath adds the official libraries, so Mojang metadata/libraries must be downloaded or cached. When Legacy Fabric's Maven is unreachable, Intermediary falls back to the pinned upstream Tiny file on GitHub (enough for `feather`/`mcp`/`mojmap` sources targeting Legacy Fabric); Legacy Yarn has no fallback |
| Forge | all 55 releases: MCP through 1.14.3 (classic/compressed SRG, TSRG1), Mojmap only from 1.14.4 (TSRG1 to 1.16.5, official TSRG2 1.17.1–1.20.4, identity from 1.20.6) |
| NeoForge | all 23 releases, Mojmap; 1.20.1 maps through its checksum-pinned MCPConfig and accepts any 1.20.1 Loader build |

Caveats: mapped compile classpaths expose Minecraft classes only — Fabric API, loader dev artifacts, and target mods are not compile dependencies, even when running against a live process. Use `--source-namespace=runtime` (which compiles against the target's real game + mod classpath) or `--classpath` for mod APIs. Forge compile inputs are unpatched, so Forge-added Minecraft members are not claimed.

## Cache and offline

Artifacts (game JARs, mappings, generated named compile JARs) download on demand into the platform user cache — they are never inside `mcrepl.jar`. Control with `--cache=<dir>` or `-Dmcrepl.cache=<dir>`, `--offline` (forbid downloads; works once the exact artifacts are cached), `--refresh` (refresh provider references; conflicts with `--offline`). A corrupted cache object is treated as a miss and re-downloaded.

`mappings status [--minecraft=<v>] [--loader=<l>]` is read-only JSON: the pinned catalog, the dynamic Vanilla policy, and per-version availability/certification — use it to answer "can I compile friendly-name source for this target?" without attaching.

## Rules that bite

- **Reflection strings are never remapped.** The remapper rewrites bytecode references only. `Class.forName`, `getDeclaredField("...")`, mixin-style string selectors in *arbitrary* strings, and resource-name lookups keep the literal you wrote — which must therefore be the **runtime** name (SRG `field_…`/`func_…` on old Forge, obfuscated on old Vanilla). Direct typed calls in the same file are remapped fine.
- Exact identity is fail-closed: mapped source needs the target's exact version and runtime namespace. `--minecraft=<exact>` is the only override and must agree with any reported version. Vanilla providers prove it against official artifact hashes; Forge accepts it when the runtime namespace proves the SRG generation; Fabric, Legacy Fabric, and NeoForge need the loader-reported version, so `--minecraft` can only confirm it there.
- Errors carry the underlying message (no stage label); per-target `check`/`build` failures are prefixed with the target selector.

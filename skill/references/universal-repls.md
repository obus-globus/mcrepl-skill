# Universal REPLs — one source, every version

A universal REPL is one maintained `.java` source graph, specialized and compiled separately for every declared catalog target, then optionally packaged into a `.mcrepl` bundle. Per-target javac compilation is the ground truth: if a member reference doesn't exist on some target, that target's compile fails with a normal, precise error naming the exact target tuple.

## Annotations (`dev.mcrepl.api`)

`@ReplTarget`, `@SourceMapping`, and `@Ver` are source-retention only; the specializer recognizes them structurally and strips them before compilation, so they never become a game-side dependency. They may be imported or written fully qualified.

**`@ReplTarget`** — entry class only, required for universal use:

```java
@ReplTarget(
    versions = "[1.7.10,26.3]",      // required, must be a CLOSED range
    loaders = "*",                    // or {"vanilla","fabric","legacy-fabric","forge","neoforge"}
    sides = "client",                 // default {"client","server"}
    defaultMapping = "feather")       // optional fallback source namespace
```

The catalog expands this to exact `(version, loader, side, runtime-namespace)` tuples; only pairs the catalog contains are selected (e.g. Legacy Fabric stops at 1.13.2). Unknown loader or side names are rejected, and a declaration that selects no catalog target is an error.

**`@SourceMapping`** — repeatable (or an explicit `@SourceMappings({...})` container), entry class only. Attributes: `value` (namespace), `versions` (default `"[,]"`, open bounds allowed), `loaders`, `sides`. Per exact target: two matches = error, one match wins, no match falls back to `defaultMapping`, neither = error. One namespace applies to the whole specialized graph for a target — members cannot mix namespaces.

**`@ReplMode("client-main")`** — entry class; `server-main` and `async` are the other values. Declare it on every REPL that touches game state. It is not stripped (CLASS retention), so `run`, `toggle`, bundles, and GUI drops all run the REPL on the declared thread; `--mode` on a single command overrides it for that run.

**`@Ver`** — on fields, methods, constructors, and type declarations (including top-level sidecar types; Java forbids annotations on initializer blocks). Attributes: `value` or `versions` (range), `loaders`, `sides`; open bounds fine. Non-matching members are removed for that target, matching ones retained with the annotation stripped.

Range syntax: `"[1.7.10,26.2]"` inclusive range, `"1.14.4"` exact, `"[1.21.2,]"` / `"[,1.12.2]"` open-ended.

## The `$suffix` variant convention

Java forbids duplicate signatures in one file, so same-name era variants use a suffix that is stripped when the member is retained:

```java
@Ver(versions = "[,1.16.5]")  private static boolean fly$classic() { ... }
@Ver(versions = "[1.17,]")    private static boolean fly$modern()  { ... }
// call sites always use the logical name:  fly();
```

Rewriting is declaration-only. Two retained members that normalize to the same signature = error. Variants need not cover every target — a helper used only by another conditional member is fine. The same convention applies to `@Ver`-selected nested classes (e.g. per-era `@Mixin` definition classes `RenderHook$feather1710`, `RenderHook$mojmapModern` all install as `RenderHook.class` — see examples/Fullbright.java).

## Import restrictions (universal frontend only)

Before specialization, explicit imports are inlined as qualified names and removed — so a wrong-era type is harmless when it only appears inside members that get removed for that target. The frontend rejects: wildcard imports, static imports, colliding imported simple names, and shadowing that makes qualification unsafe. Fully qualified names are always safe; era-specific types are typically written fully qualified inside `@Ver`'d members. Attached (non-universal) compilation has no such restrictions.

## Authoring loop

```
java -jar mcrepl.jar check Repl.java --minecraft=1.21.4   # one version, all its loaders — fast boundary loop
java -jar mcrepl.jar check Repl.java                      # full catalog: specialize + compile + dry-remap everything
java -jar mcrepl.jar build Repl.java                      # same proof + write .mcrepl beside the source
java -jar mcrepl.jar run <pid|+> Repl.mcrepl              # runs on the thread @ReplMode declares
```

- `check`/`build` never launch Minecraft. They take no `--source-namespace` (the annotations choose it), and a `runtime` mapping is rejected because it is attached-only. Only `check` accepts `--minecraft`; `build` accepts `--out`.
- The catalog holds 218 version/loader combinations (76 Vanilla, 48 Fabric, 16 Legacy Fabric, 55 Forge, 23 NeoForge); client and dedicated server are distinct compile targets (436 max). A warm-cache full check takes seconds to low minutes. First run needs network to populate the mapping cache; afterwards `--offline` works.
- Running an annotated entry `.java` directly against an attached instance specializes the graph for that exact instance and uses its declared mapping automatically; a conflicting explicit `--source-namespace`/`--minecraft` is rejected, a matching one is accepted.
- Iterate boundary-first: get one version green, then widen the range and let `check` failures tell you exactly where the next API break is.

## Era facts that drive @Ver boundaries

- **Source names:** Feather (or MCP) through 1.14.3; Mojmap from 1.14.4. The standard header is `defaultMapping = "feather"` plus `@SourceMapping(value = "mojmap", versions = "[1.14.4,26.3]")`.
- **The remapper translates obfuscation, not API changes.** A renamed method, moved class, or changed signature needs separate `@Ver` branches even under one mapping. E.g. Feather-era `net.minecraft.client.render.*` vs Mojmap `net.minecraft.client.renderer.*`; `player.abilities.canFly` (≤1.14.3) → `abilities.mayfly` (1.14.4–1.16.5) → `getAbilities().mayfly` (1.17+).
- **Java baselines per target** (language level is capped to this; code in members covering old targets must be Java 8-compatible): through 1.16.x → 8; 1.17.x → 16; 1.18–1.20.4 → 17; 1.20.5–1.21.x → 21; 26.x → 25. The catalog, not this table, is authoritative.
- **26.1+ is unobfuscated** — it ships Mojmap names, so `mojmap` is an identity mapping there and `runtime` source also sees friendly names.
- Universal compile classpaths expose **Minecraft classes only** — Fabric API, loader dev artifacts, and installed mods are not automatic compile dependencies. This also holds when an annotated source is run against a live process, because it compiles in its mapped namespace; only plain `--source-namespace=runtime` sources see the target's mods. Forge compile inputs are unpatched: Forge-*added* Minecraft members are not available.

## Diagnostics

Every per-target failure reads `universal target <version>/<loader>/<side>/<runtime-namespace> failed: <message>`; there is no separate stage label, so read the message. Overlapping selectors name both annotations; a missing mapping route names the namespaces the loader accepts; compile errors preserve file/line against your canonical source. `--verbose` prints the compiler, per-target mapping profile, and graph path.

examples/EnableFlight.java is a complete, minimal universal REPL exercising all of the above.

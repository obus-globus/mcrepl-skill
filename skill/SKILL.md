---
name: mcrepl
description: Attach to a running Minecraft Java Edition client or server (1.7.10 through 26.4.1, Vanilla/Fabric/Legacy Fabric/Forge/NeoForge) and execute Java code inside it using the bundled mcREPL CLI. Use when asked to control, inspect, or debug a live Minecraft instance; run or hot-patch Java snippets in a running game; write universal REPLs that work across many Minecraft versions; install reversible mixin-style hooks into loaded game classes; or build distributable .mcrepl bundles.
---

# mcREPL

One JAR — `mcrepl.jar` in this skill directory — is simultaneously a CLI, a graphical injector, a Java agent, and a Fabric/Legacy Fabric/Forge/NeoForge mod. It attaches to a running Minecraft JVM (loopback, per-process token auth) and executes Java you submit. Compilation, mapping resolution, and remapping all happen CLI-side; the game only receives finished bytecode, so the target may run on a plain JRE.

Requirements: run the CLI with a JDK (source compilation needs one; `--javac=<path>` selects an external compiler). First use of mapped source per Minecraft version downloads mappings into a per-user cache — needs network once, then `--offline` works.

## Quick start: run code in a running game

The jar lives in this skill directory; invoke it by its absolute path. The commands below abbreviate that to `java -jar mcrepl.jar`.

```
java -jar mcrepl.jar candidates            # list likely Minecraft JVMs (--all for every JVM)
java -jar mcrepl.jar attach +              # attach; same version joins, a different version replaces
java -jar mcrepl.jar run + Probe.java --source-namespace=mojmap
```

`+` resolves only when exactly one candidate exists (commands other than `attach` first look for a single process with a live mcREPL endpoint); otherwise pass the PID. `java -jar mcrepl.jar help <command>` (or `<command> --help`) prints a command's options.

Attaching a `mcrepl.jar` of a different version (newer or older) than the one already running replaces the running core: its resident REPLs are uninstalled and their hooks restored, and the attach output and `info` report `replacedCore {previousVersion, removedRepls}`. Re-attaching the same version is harmless.

A one-shot snippet needs no mapping annotations; `@ReplMode` names the thread it runs on:

```java
import dev.mcrepl.api.ReplMode;
import net.minecraft.client.Minecraft;

@ReplMode("client-main")
public class Probe {
    public static Object run() {
        Minecraft mc = Minecraft.getInstance();
        return mc.player == null ? "no player" : mc.player.position().toString();
    }
}
```

- Entry is `run()` or `run(java.util.Map<String, Object> context)`. The returned value is reported back as `String.valueOf(result)` — put your findings in the return value; that is what the CLI reports.
- Context keys: `instrumentation`, `mixins`, `activationModes`, `runtime`, `executionMode`.
- With the default `--source-namespace=runtime`, compilation uses the target's real game + mod classpath, so you can import installed mod APIs directly. Mapped namespaces (`mojmap`, `yarn`, `mcp`, `feather`) compile against Minecraft classes only. `--classpath=<paths>` adds extra entries (OS path separator) in either case.
- `info <pid|+>` prints the detected version/loader/side/namespace/capabilities and the core `version` as JSON — check it when unsure what you attached to.
- Running the JAR with no arguments opens the GUI injector (process picker + drag-drop for `.java`/`.mcrepl`).

## Choosing --source-namespace

The default `runtime` means "names exactly as they exist in the running JVM" — that is obfuscated names on most production clients, so it suits JDK-only/reflection snippets, installed mod APIs, and targets whose runtime names already are Mojmap (Forge 1.20.6+, NeoForge 1.20.2+, everything 26.1+). For typed Minecraft calls pick the friendly namespace for the era:

| Target | Namespace |
|---|---|
| Anything 1.14.4+ (all loaders) | `mojmap` |
| 1.7.10–1.14.3 | `feather` (all 32 old Vanilla releases, also reaches Fabric/Legacy Fabric/Forge) or `mcp` (21 Vanilla releases; Forge through 1.14.3) |
| Fabric, if you specifically want Yarn names | `yarn` (required on Fabric 1.14–1.14.3, where Mojmap doesn't exist; pinned for 1.21.4) |
| Legacy Fabric 1.7.10–1.13.2 | `yarn` (Legacy Yarn) |

`--minecraft=<exact-version>` helps only on Vanilla (and Forge) targets whose version the CLI cannot prove; on Fabric, Legacy Fabric, and NeoForge it can only confirm the loader-reported version. Feather and Mojmap disagree on package names (e.g. `net.minecraft.client.render` vs `.renderer`) — see the era table in [references/universal-repls.md](references/universal-repls.md).

## Execution modes

- Declare the thread on the entry class with `@dev.mcrepl.api.ReplMode("client-main")` (or `server-main`/`async`) whenever the code touches game state. The annotation stays in the compiled class, so `run`, `toggle`, `.mcrepl` bundles, and GUI drops all run the REPL on that thread. Without it, `run --replace` keeps the installed generation's mode and everything else runs `async`.
- `--mode=<mode>` on a single command overrides the annotation for that run — handy for a throwaway probe or for trying a REPL on another thread once.
- `async`: off-thread, with no deadline.
- `client-main` / `server-main`: synchronized onto that main thread. These are separate threads; an integrated server in a client process uses `server-main`.
- Synchronized work has a 120-second deadline; the CLI waits for it. Queued work is cancellable, but once the game thread starts it, a timeout returns HTTP 504 with `executionState=running-result-unknown` — the code may still be running; check state before retrying.
- At most two executions run or wait at once; a third gets HTTP 503 `execution-busy`. Two never-ending async snippets therefore block every further run, since they hold their slots until they return; `uninstall` and `stop` are admitted separately and stay available.

## Resident REPLs and lifecycle

A submission becomes *resident* (kept installed, retained classloader) when it installs mixin hooks or declares `public static Object uninstall(Map<String, Object> context)`. Otherwise it is one-shot and released.

- Identity = entry class binary name. Re-running an installed identity is an error (`run` is create-only): use `toggle` to invert, `uninstall` to remove, `run --replace` to atomically update.
- `installed <pid|+>` lists resident REPLs as JSON. `uninstall <pid|+> <entry-class|source.java|bundle.mcrepl>` removes one and runs its cleanup.
- `stop <pid|+>` uninstalls everything in reverse order, verifies hook restoration, and closes the endpoint.

## Universal (multi-version) REPLs

One annotated `.java` source graph can be checked and compiled against the whole built-in catalog (226 version/loader combinations, client and server separately: 452 targets) without launching Minecraft, then packaged as a `.mcrepl` bundle that runs anywhere with a JRE:

```
java -jar mcrepl.jar check Repl.java --minecraft=1.21.4   # fast single-version loop
java -jar mcrepl.jar check Repl.java                      # full catalog proof
java -jar mcrepl.jar build Repl.java                      # writes Repl.mcrepl beside the source
java -jar mcrepl.jar run + Repl.mcrepl                    # runs on the thread @ReplMode declares
```

Read [references/universal-repls.md](references/universal-repls.md) before writing one.

## Supplementary references

Read only what the task needs:

- [references/universal-repls.md](references/universal-repls.md) — writing REPLs that target many versions/loaders: `@ReplTarget`, `@SourceMapping`, `@Ver`, `@ReplMode`, the `$suffix` variant convention, era boundaries, the check/build loop.
- [references/mixins.md](references/mixins.md) — persistent, reversible hooks into loaded game classes: `@Inject`/`@Replace`/`@Redirect`/`@ModifyReturn`, `Mixins.install`, resident lifecycle details, uninstall semantics.
- [references/projects-and-bundles.md](references/projects-and-bundles.md) — multi-file REPLs (`<entry>/src` + `<entry>/resources` sidecars), the `.mcrepl` bundle format, distribution, `prepare`.
- [references/mappings.md](references/mappings.md) — the namespace/mapping graph model, provider coverage, cache/offline behavior, diagnosing mapping and identity failures.
- [references/gotchas.md](references/gotchas.md) — runtime behavior: reflection strings, retransformation scope, loader event buses, GTNH/lwjgl3ify, server authority, upgrading the attached JAR. Read this before writing anything nontrivial.
- [examples/EnableFlight.java](examples/EnableFlight.java) — complete minimal universal REPL (three `@Ver` era branches).
- [examples/Fullbright.java](examples/Fullbright.java) — complete mixin REPL (per-era `@Redirect`/`@ModifyReturn` hook classes).

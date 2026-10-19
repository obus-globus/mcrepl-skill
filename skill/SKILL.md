---
name: mcrepl
description: Attach to a running Minecraft Java Edition client or server (1.7.10 through 26.2, Vanilla/Fabric/Legacy Fabric/Forge/NeoForge) and execute Java code inside it using the bundled mcREPL CLI. Use when asked to control, inspect, or debug a live Minecraft instance; run or hot-patch Java snippets in a running game; write universal REPLs that work across many Minecraft versions; install reversible mixin-style hooks into loaded game classes; or build distributable .mcrepl bundles.
---

# mcREPL

One JAR — `mcrepl.jar` in this skill directory — is simultaneously a CLI, a graphical injector, a Java agent, and a Fabric/Legacy Fabric/Forge/NeoForge mod. It attaches to a running Minecraft JVM (loopback, per-process token auth) and executes Java you submit. Compilation, mapping resolution, and remapping all happen CLI-side; the game only receives finished bytecode, so the target may run on a plain JRE.

Requirements: run the CLI with a JDK (source compilation needs one; `--javac=<path>` selects an external compiler). First use of mapped source per Minecraft version downloads mappings into a per-user cache — needs network once, then `--offline` works.

## Quick start: run code in a running game

```
java -jar mcrepl.jar candidates            # list likely Minecraft JVMs (--all for every JVM)
java -jar mcrepl.jar attach +              # attach mcREPL (or add the agent to a mod-only one); idempotent
java -jar mcrepl.jar run + Probe.java --mode=client-main --source-namespace=mojmap
```

`+` resolves to the PID only when exactly one filtered candidate exists; otherwise pass the PID. Every command accepts `help <command>` or `--help`.

A one-shot snippet needs no annotations:

```java
import net.minecraft.client.Minecraft;

public class Probe {
    public static Object run() {
        Minecraft mc = Minecraft.getInstance();
        return mc.player == null ? "no player" : mc.player.position().toString();
    }
}
```

- Entry is `run()` or `run(java.util.Map<String, Object> context)`. The returned value is reported back as `String.valueOf(result)` — put your findings in the return value; do not rely on stdout.
- Context keys: `instrumentation`, `activationModes`, `runtime`, `executionMode`, `mixins`.
- Attached compilation automatically compiles against the target's real game + mod classpath, so you can import installed mod APIs directly. `--classpath=<paths>` adds extra entries (OS path separator).
- `info <pid|+>` prints the detected version/loader/side/namespace/capabilities as JSON — check it when unsure what you attached to.
- Running the JAR with no arguments opens the GUI injector (process picker + drag-drop for `.java`/`.mcrepl`).

## Choosing --source-namespace

The default `runtime` means "names exactly as they exist in the running JVM" — that is obfuscated names on most production clients, so it only suits JDK-only/reflection snippets or unobfuscated 26.1+ targets. For typed Minecraft calls pick the friendly namespace for the era:

| Target | Namespace |
|---|---|
| Anything 1.14.4+ (all loaders) | `mojmap` |
| 1.7.10–1.14.3 | `feather` (covers all 32 old Vanilla releases) or `mcp` (21 releases; matches old Forge docs/tutorials) |
| Fabric, if you specifically want Yarn names | `yarn` (required on Fabric 1.14–1.14.3, where Mojmap doesn't exist) |
| Legacy Fabric 1.7.10–1.13.2 | `yarn` (Legacy Yarn) |

Add `--minecraft=<exact-version>` when the CLI reports it cannot prove the target's exact version from evidence. Note Feather and Mojmap disagree on package names (e.g. `net.minecraft.client.render` vs `.renderer`) — see the era table in [references/universal-repls.md](references/universal-repls.md).

## Execution modes

- `--mode=async` (default): off-thread.
- `--mode=client-main` / `--mode=server-main`: synchronized onto that main thread. The lanes are separate; an integrated server in a client process uses the `server-main` lane.
- Synchronized work has a 120-second deadline. Queued work is cancellable, but once the game thread starts it, a timeout returns HTTP 504 with `executionState=running-result-unknown` — the code may still be running; do not blindly retry.

## Resident REPLs and lifecycle

A submission becomes *resident* (kept installed, retained classloader) when it installs mixin hooks or declares `public static Object uninstall(Map<String, Object> context)`. Otherwise it is one-shot and released.

- Identity = entry class binary name. Re-running an installed identity is an error (`run` is create-only): use `toggle` to invert, `uninstall` to remove, `run --replace` to atomically update.
- `installed <pid|+>` lists resident REPLs as JSON. `uninstall <pid|+> <entry-class|source.java|bundle.mcrepl>` removes one and runs its cleanup.
- `stop <pid|+>` uninstalls everything in reverse order, verifies hook restoration, and closes the endpoint.

## Universal (multi-version) REPLs

One annotated `.java` source graph can be checked and compiled against the whole built-in catalog (214 version/loader combinations, client and server separately) without launching Minecraft, then packaged as a `.mcrepl` bundle that runs anywhere with a JRE:

```
java -jar mcrepl.jar check Repl.java --minecraft=1.21.4   # fast single-version loop
java -jar mcrepl.jar check Repl.java                      # full catalog proof
java -jar mcrepl.jar build Repl.java                      # writes Repl.mcrepl beside the source
java -jar mcrepl.jar run + Repl.mcrepl --mode=client-main
```

Read [references/universal-repls.md](references/universal-repls.md) before writing one.

## Supplementary references

Read only what the task needs:

- [references/universal-repls.md](references/universal-repls.md) — writing REPLs that target many versions/loaders: `@ReplTarget`, `@SourceMapping`, `@Ver`, the `$suffix` variant convention, era boundaries, the check/build loop.
- [references/mixins.md](references/mixins.md) — persistent, reversible hooks into loaded game classes: `@Inject`/`@Replace`/`@Redirect`/`@ModifyReturn`, `Mixins.install`, resident lifecycle details, uninstall semantics.
- [references/projects-and-bundles.md](references/projects-and-bundles.md) — multi-file REPLs (`<entry>/src` + `<entry>/resources` sidecars), the `.mcrepl` bundle format, distribution, `prepare`.
- [references/mappings.md](references/mappings.md) — the namespace/mapping graph model, provider coverage, cache/offline behavior, diagnosing mapping and identity failures.
- [references/gotchas.md](references/gotchas.md) — runtime footguns: reflection strings, retransformation limits, loader event buses, GTNH/lwjgl3ify, server authority. Skim this before writing anything nontrivial.
- [examples/EnableFlight.java](examples/EnableFlight.java) — complete minimal universal REPL (three `@Ver` era branches).
- [examples/Fullbright.java](examples/Fullbright.java) — complete mixin REPL (per-era `@Redirect`/`@ModifyReturn` hook classes).

# Runtime gotchas

Traps that have bitten real sessions. Skim before writing anything nontrivial.

## Reflection lookups need runtime names

`getDeclaredField("worldObj")` throws `NoSuchFieldException` on an old Forge production runtime — the field is `field_70170_p` there. String literals are invisible to the remapper (see references/mappings.md). Use runtime names in any string-based lookup, or better, direct typed access so the remapper handles it.

## Retransformation cannot change class schema

Stock HotSpot allows method-body changes only: no new fields, methods, signature or hierarchy changes — ever, on any JDK. All mcREPL mixin operations respect this. When you need per-object state on a game class: payload-owned subclass + `@Redirect` of the construction site (preferred, ordinary fields), or an external `WeakHashMap`/`IdentityHashMap` keyed by the game object.

## Loader event buses vs submitted classes

Registering a `@SubscribeEvent` listener defined in your submission with Forge's `EVENT_BUS` can crash later: Forge's `ASMEventHandler` generates a wrapper class in a loader that cannot see your submission's child classloader, producing `NoClassDefFoundError` when the event first fires (on 1.7.10 this can kick you off the server via the netty pipeline). Prefer mcREPL mixin hooks — they are designed for the classloader split. If you must use a loader API that generates classes referencing yours, verify visibility and unregister in `uninstall`.

## Registrations outlive one-shot snippets

Class unloading is GC-driven; anything you register globally (event buses, transformers, threads, static maps elsewhere) keeps firing after the snippet returns, holding its classloader alive with possibly-broken state. Either become resident — declare `uninstall(Map)` and clean up there — or make the snippet an idempotent self-toggle.

## The server is authoritative

Client-side mutations (abilities, position, inventory) send no packets and can be reverted by the next server sync — e.g. flight enabled locally lasts until the next abilities update. That's often exactly what you want for a debug probe; it is not a persistence mechanism. For world changes in singleplayer, declare `@ReplMode("server-main")` (the integrated server thread) instead of mutating from the client thread.

## An open options screen writes stale values back

GUI screens snapshot values when opened; changing options programmatically while the screen is open means closing it can overwrite your change. Apply settings with menus closed. Similar snapshot-on-open patterns exist in other GUIs.

## `running-result-unknown` is not a failure to retry

A synchronized submission that exceeds its 120 s deadline after the game thread started it returns HTTP 504 with `executionState=running-result-unknown`. The code may still be running (long resource reloads, world loads). Re-submitting can double-execute. Check state (e.g. `installed`, or a probe snippet) before retrying.

## Attaching a different mcrepl.jar replaces the running core

Since 0.4.8, `attach` with a different version (newer or older) than the core already in the game — agent- or mod-started, even 0.4.7 or earlier — replaces it without a restart. The old core is stopped first, which **uninstalls all its resident REPLs** (hooks restored, `uninstall` cleanup run); the attach output and `info` list them under `replacedCore.removedRepls`. Re-run any you still need. Re-attaching the same version only joins. A submission that needs a capability the target lacks can trigger this replacement automatically; the CLI warns which REPLs it removes.

Since 0.4.9, `attach` hands the game an immutable copy of the jar from the per-user cache (the attach output prints `copy=`), so replacing or rebuilding `mcrepl.jar` while a game runs is safe. A core attached by 0.4.8 or earlier keeps reading the original file: overwriting it in place makes that core's later stop or replacement fail (`IllegalAccessError` in the game log, core stuck in `stopping`) until the game restarts. Only replace such a jar while its game is closed.

A 0.4.8+ CLI keeps discovery records in `<tmpdir>/mcrepl-<user>`, so it cannot reach a never-attached mod-only target running ≤0.4.7 (`info`/`run` time out waiting for its discovery file); `attach <pid>` works and upgrades it.

## Sinytra Connector packs are Forge/NeoForge

Connector runs Fabric mods on (Neo)Forge by bundling Fabric Loader. mcREPL 0.4.7+ reports these targets as `forge`/`neoforge` with an FML runtime namespace; older agents misdetected them as `fabric` (`fabric-runtime:<ver>:srg`), which broke mapped-source and universal REPLs. Use the namespace for the underlying Forge/NeoForge version (`mojmap` on 1.20.1).

Modern Forge/NeoForge load Minecraft and mods through securejarhandler `union:` filesystems. Before 0.4.9 the agent reported those as unusable, so a `--source-namespace=runtime` compile saw only plain libraries — not even `net.minecraft` or `net.minecraftforge.fml`. 0.4.9 resolves each union to its jar on disk, so Forge, mod, and (on Connector packs) Fabric Loader APIs compile directly. Jar-in-jar contents (`META-INF/jarjar/…`, e.g. Fabric API's individual modules) remain unavailable; extract them and pass them with `--classpath` if you need them.

## GTNH / lwjgl3ify (1.7.10 modernized packs)

- lwjgl3ify redirects mod bytecode from `org.lwjgl` (LWJGL2) to its `org.lwjglx` shims — but **submitted snippet bytecode bypasses that redirect**, so calling LWJGL2-only methods breaks at runtime. Avoid binding against `org.lwjgl` classes in snippets on such packs: use Minecraft's own wrappers, or write raw values directly (e.g. keycode literal `28` for Enter instead of `Keyboard.KEY_RETURN`; GL constants like `GL_DEPTH_TEST = 2929` are stable integers).
- The system classloader is `RfbSystemClassLoader`, not the JDK app loader — treat classloader hierarchy as opaque, don't assume `URLClassLoader` shapes.
- Hodgepodge nulls `ChunkProviderClient`'s chunk-listing field and redirects reads to the chunk map — iterate chunks via `provideChunk(cx, cz)` around the player rather than the flat list.
- Coremods/mixins from the pack transform classes before mcREPL sees them; mcREPL hooks apply on top of the loader-transformed baseline (this is by design and usually what you want).

## Old-version thread marshaling

Don't hand-marshal between threads with era-specific helpers (`Minecraft.addScheduledTask` doesn't exist in 1.7.10; the server has no equivalent there at all). mcREPL's `client-main` / `server-main` execution modes work uniformly across the whole range — declare the right one with `@ReplMode` on each REPL instead.

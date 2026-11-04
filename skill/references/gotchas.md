# Runtime behavior

Read this before writing anything nontrivial.

## Reflection lookups need runtime names

`getDeclaredField("worldObj")` throws `NoSuchFieldException` on an old Forge production runtime — the field is `field_70170_p` there. String literals are invisible to the remapper (see references/mappings.md). Use runtime names in any string-based lookup, or better, direct typed access so the remapper handles it.

## Retransformation changes method bodies only

Stock HotSpot allows method-body changes only, on every JDK: fields, methods, signatures and the class hierarchy stay as loaded. All mcREPL mixin operations stay within this. When you need per-object state on a game class: payload-owned subclass + `@Redirect` of the construction site (preferred, ordinary fields), or an external `WeakHashMap`/`IdentityHashMap` keyed by the game object.

## Loader event buses vs submitted classes

Registering a `@SubscribeEvent` listener defined in your submission with Forge's `EVENT_BUS` can crash later: Forge's `ASMEventHandler` generates a wrapper class in a loader that cannot see your submission's child classloader, producing `NoClassDefFoundError` when the event first fires (on 1.7.10 this can kick you off the server via the netty pipeline). mcREPL mixin hooks are designed for the classloader split and are the better fit. For a loader API that generates classes referencing yours, verify visibility first and unregister in `uninstall`.

## Registrations outlive one-shot snippets

Class unloading is GC-driven; anything you register globally (event buses, transformers, threads, static maps elsewhere) keeps firing after the snippet returns, holding its classloader alive with possibly-broken state. Either become resident — declare `uninstall(Map)` and clean up there — or make the snippet an idempotent self-toggle.

## The server is authoritative

Client-side mutations (abilities, position, inventory) send no packets and can be reverted by the next server sync — e.g. flight enabled locally lasts until the next abilities update. That's often exactly what you want for a debug probe; it is not a persistence mechanism. For world changes in singleplayer, declare `@ReplMode("server-main")` (the integrated server thread) instead of mutating from the client thread.

## An open options screen writes stale values back

GUI screens snapshot values when opened; changing options programmatically while the screen is open means closing it can overwrite your change. Apply settings with menus closed. Similar snapshot-on-open patterns exist in other GUIs.

## `running-result-unknown` means the code may still be running

A synchronized submission that exceeds its 120 s deadline after the game thread started it returns HTTP 504 with `executionState=running-result-unknown`. The code may still be running (long resource reloads, world loads), so a re-submission would run it a second time. Check state (e.g. `installed`, or a probe snippet) before retrying.

## Attaching a different mcrepl.jar replaces the running core

`attach` with a different version (newer or older) than the core already in the game — agent- or mod-started — replaces it without a restart. The old core is stopped first, which uninstalls all its resident REPLs (hooks restored, `uninstall` cleanup run); the attach output and `info` list them under `replacedCore.removedRepls`. Re-run any you still need. Re-attaching the same version only joins. A submission that needs a capability the target lacks can trigger this replacement automatically; the CLI warns which REPLs it removes.

`attach` hands the game an immutable copy of the jar from the per-user cache (the attach output prints `copy=`), so replacing or rebuilding `mcrepl.jar` while a game runs is safe. The CLI and the in-game core share discovery records in `<tmpdir>/mcrepl-<user>`.

## Sinytra Connector packs are Forge/NeoForge

Connector runs Fabric mods on (Neo)Forge by bundling Fabric Loader. mcREPL reports these targets as `forge`/`neoforge` with an FML runtime namespace. Use the namespace for the underlying Forge/NeoForge version (`mojmap` on 1.20.1).

Modern Forge/NeoForge load Minecraft and mods through securejarhandler `union:` filesystems; mcREPL resolves each union to its jar on disk, so Forge, mod, and (on Connector packs) Fabric Loader APIs compile directly with `--source-namespace=runtime`. Jar-in-jar contents (`META-INF/jarjar/…`, e.g. Fabric API's individual modules) join the compile once extracted and passed with `--classpath`.

## GTNH / lwjgl3ify (1.7.10 modernized packs)

- lwjgl3ify redirects mod bytecode from `org.lwjgl` (LWJGL2) to its `org.lwjglx` shims, and submitted snippet bytecode bypasses that redirect, so calling LWJGL2-only methods breaks at runtime. On such packs, use Minecraft's own wrappers instead of `org.lwjgl` classes, or write raw values directly (e.g. keycode literal `28` for Enter instead of `Keyboard.KEY_RETURN`; GL constants like `GL_DEPTH_TEST = 2929` are stable integers).
- The system classloader is `RfbSystemClassLoader`, not the JDK app loader — treat the classloader hierarchy as opaque instead of assuming `URLClassLoader` shapes.
- Hodgepodge nulls `ChunkProviderClient`'s chunk-listing field and redirects reads to the chunk map — iterate chunks via `provideChunk(cx, cz)` around the player rather than the flat list.
- Coremods/mixins from the pack transform classes before mcREPL sees them; mcREPL hooks apply on top of the loader-transformed baseline (this is by design and usually what you want).

## Old-version thread marshaling

Declare the thread with `@ReplMode` on each REPL: mcREPL's `client-main` / `server-main` execution modes work uniformly across the whole range, whereas era-specific marshaling helpers vary (`Minecraft.addScheduledTask` is absent in 1.7.10, and the server has no equivalent there at all).

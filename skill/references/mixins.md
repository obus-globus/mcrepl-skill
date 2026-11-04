# Post-load hooks (mcREPL Mixins) and the resident lifecycle

Use these to reversibly change already-loaded game classes. The API lives in `dev.mcrepl.api.mixin` and is a deliberately small, post-classload-safe subset — familiar Sponge Mixin names where semantics match, but **not** Sponge-compatible. All transformations are schema-neutral (method bodies only) and fully reversible: uninstall retransforms targets back and verifies no bridge calls remain.

Using mixins opts the submission into class retransformation, which needs `Instrumentation`. If the target lacks a needed capability, the CLI attaches its own agent automatically: a mod-only core of the same version just gains `Instrumentation`; a core of a different or unknown version is replaced, which uninstalls its resident REPLs (the CLI warns first). The runtime advertises Mixin API 7; a payload needs 7 only for a static `@Inject` target or a selector that matches both an instance and a static method.

## Shape

```java
public static Object run(java.util.Map<String, Object> context) throws Exception {
    return Mixins.install(context, MyHook.class);      // service comes from context key "mixins"
}

@Mixin(net.minecraft.client.Minecraft.class)           // one target class literal
static final class MyHook {
    @Inject(method = "tick", at = @At("HEAD"))
    static void beforeTick(net.minecraft.client.Minecraft self) { ... }
}
```

Handler rules:

- Handlers are **static** and live in the submitted classes; transformed game code reaches them through a bootstrap-visible `invokedynamic` bridge — no reflection, boxing, or `Object[]` on the steady-state path.
- Instance-target handlers receive the receiver as first parameter, then the target method's arguments, all as **exact JVM types** (post-remap). Static targets omit the receiver. The target must be concrete and declared on the `@Mixin` class itself (inherited methods are not found).
- When the handler's first parameter is the target class, the instance method taking the remaining parameters wins; `staticTarget = true` (on `@Inject`, `@Replace`, `@ModifyReturn`) selects the static method whose first argument is the target class instead. On `@Redirect`, `staticTarget` marks the redirected operation as static.
- Selectors must resolve to an exact owner/name/descriptor and an unambiguous occurrence *before* any live class changes; malformed or ambiguous selectors fail pre-publication.

## Operations

- **`@Inject(method, at, [staticTarget])`** — adds an exact static `void` handler at `@At("HEAD")` or at every normal `@At("TAIL")` of a **`void`** instance or static method (value-returning methods: use `@ModifyReturn`). No cancellation, no CallbackInfo object. Handler exceptions are swallowed (no-op).
- **`@Replace(method)`** — replaces the entire method body. Handler takes receiver + args, returns the target's exact result type (`void` target → `void` handler). Constructors and `<clinit>` are not replaceable. Handler exceptions propagate.
- **`@ModifyReturn(method)`** — filters every normal non-void return. Handler signature: `(originalResult, receiver, args...) → replacement`. On handler failure the original result is kept. For `void` methods use `@Inject(TAIL)`.
- **`@Redirect(method, descriptor, at, [staticTarget])`** — replaces one selected operation *inside* a method. `descriptor` is the source-namespace JVM descriptor of the **enclosing** target method (e.g. `"(F)V"`). `@At` selects the operation:
  - `value`: `"INVOKE"` (handler = invoked receiver if instance + invocation args → invocation result), `"FIELD_GET"` (owner → field value), `"FIELD_SET"` (owner + new value → void), or `"NEW"` (constructor args → constructed object; only canonical paired `NEW`/`DUP`/`<init>` flows).
  - `owner` = class literal, `name` = method/field name, and **either** `ordinal = <0-based occurrence>` **or** `all = true` — one is mandatory; implicit first-match is forbidden.
  - The operation descriptor and staticness are inferred from the handler. Redirect failures propagate; there is no fallback to the original operation.

Failure reports name the installation identity and hook signature. A call site whose installation is gone (e.g. a frame still running during uninstall) skips an inject, keeps the original value for `@ModifyReturn`, and throws for `@Replace`/`@Redirect`.

Not yet implemented (spec'd, don't rely on): `@ModifyArg`, `@ModifyConstant`, `@Inject` before/after a selected operation or into constructors, automatic access adaptation to non-public members. Omitted by design: `@Shadow`, `@Unique`, cancellable callbacks, local-variable capture, configs/refmaps/priorities, raw `byte[]` transformers.

Standard workarounds: cancellation → `@Replace` with a conditional body. Extra state on game objects → schema changes are impossible, so use a payload-owned **subclass** of the game type and `@Redirect` the `NEW`/factory site to construct it (fields stay ordinary, calls stay virtual), or an external `WeakHashMap` keyed by the game object.

## Install transaction

`Mixins.install(context, definitions...)` stages everything, validates, retransforms as one batch, and commits — or rolls back completely. The overload `Mixins.install(context, afterInstall, definitions...)` runs the `Runnable` *after* the hooks are visible, in the same execution mode — for rebuilding live state that must observe the new hooks (e.g. reconstructing an active renderer through a redirected factory). Callback failure rolls the hooks back and runs ordinary cleanup.

Overlapping non-additive operations (replace/redirect/return on the same instruction) from different installations conflict with a diagnostic naming both; distinct additive injects compose. Universal `@Ver` composes naturally: select a different `@Mixin` definition class per era and pass the logical name to `Mixins.install` (see examples/Fullbright.java — five eras of `LightmapHook$...`).

## Resident lifecycle

Installing hooks — or merely declaring `public static Object uninstall(Map<String, Object> context)` — makes the REPL resident: its submission classloader is retained and the installation is recorded under the **entry class binary name**.

- Two unrelated resident REPLs need different entry class names.
- `run` on an installed identity is an error, never a toggle. Use:
  - `toggle <pid|+> X.mcrepl|X.java` — uninstalls if present, else normal run; toggling an installed artifact reads only its entry identity (no compile/remap/upload).
  - `uninstall <pid|+> <entry-class|X.java|X.mcrepl>` — removes hooks (retransform back), severs call sites, then runs the payload's `uninstall` in its stored execution mode.
  - `run ... --replace` — serialized generation replacement; the new generation runs on the thread its `@ReplMode` declares (an explicit `--mode` still overrides it; with neither, the installed generation's mode is kept); failures during compile/selection leave the old install untouched; no rollback-to-old once removal happened.
- `uninstall` cleanup owns payload-specific teardown: stopping worker threads, releasing GPU resources, unregistering anything registered outside mcREPL's management.
- `stop <pid|+>` uninstalls all resident REPLs in reverse commit order, verifies restoration, returns the ledger, and closes the endpoint.
- Cleanup has a 120 s deadline in its stored execution mode (async cleanup runs on a separate executor). A timeout after cleanup started reports `cleanup-running-result-unknown` (async) or `running-result-unknown` (main thread); treat it like any unknown result and check `installed` before retrying.
- Attaching a different `mcrepl.jar` version replaces the core and uninstalls every resident REPL the same way (see SKILL.md).

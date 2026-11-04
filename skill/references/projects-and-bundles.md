# Multi-file REPLs and .mcrepl bundles

## Sidecar convention (multi-file source)

A single entry file is the whole project until a sibling directory named after it exists. Commands always name only the entry file:

```
FastRenderer.java                          <- entry: owns @ReplTarget/@SourceMapping, declares run()
FastRenderer/
  src/dev/example/ChunkRenderer.java       <- every *.java below <entry>/src joins the compile
  resources/assets/fr/shaders/chunk.glsl   <- every file below <entry>/resources is carried opaquely
```

Discovery rules: deterministic traversal; symlinks not followed; duplicate normalized paths and case-folding collisions rejected; bounded file count/sizes; nothing else (neighboring files, build dirs, JARs) is discovered implicitly. There is no project descriptor or separate project mode.

- The entry file alone owns `@ReplTarget` and `@SourceMapping`; `@Ver` works in every file and may select whole top-level types (a helper class can exist only for some targets; empty compilation units are discarded).
- The chosen mapping namespace and Java release apply to the entire graph per target.
- Submitted classes are forbidden inside JDK (`java`, `javax`, `jdk`, `sun`, `com.sun`), Minecraft (`net.minecraft`, `com.mojang`), loader (`net.fabricmc`, `net.minecraftforge`, `net.neoforged`, `cpw.mods.fml`), and mcREPL (`dev.mcrepl`) packages — use your own package.

Resources are opaque: carried byte-for-byte without remapping or preprocessing, and included in every target variant. At runtime they are served by the retained submission classloader (`getResource`, `getResources`, `getResourceAsStream`). Carrying a resource leaves Minecraft's resource manager untouched — a payload that needs it registered adapts it itself. Era-specific resources use distinct paths, with specialized Java picking the right path.

## .mcrepl bundles

`build` writes a deterministic, source-free bundle beside the source: an XZ/LZMA2-compressed archive whose class/resource bytes are content-addressed (identical bytes stored once across all target variants), with a manifest mapping target selectors to variants. It contains no source and no dependency JARs — the `.java` graph is the maintained artifact; the bundle is disposable, reproducible output.

Running a bundle:

```
java -jar mcrepl.jar run <pid|+> Repl.mcrepl          # runs on the thread the entry class's @ReplMode declares (async if none)
```

- Selection at run time uses only facts the game reports: exact version, loader family, side, runtime namespace, Java feature. No JDK, no mappings, no network needed — bundle execution is fully JRE-safe, so `.mcrepl` + `mcrepl.jar` is the complete distribution to another machine.
- `run` on a bundle accepts only `--mode` and `--replace`; source options such as `--source-namespace` or `--minecraft` are rejected.
- `uninstall` and `toggle` accept the same bundle path. Dropping files on the GUI (`java -jar mcrepl.jar` with no args) has click-like semantics: a new identity installs, a changed payload of the same identity updates, dropping the identical installed payload toggles it off. Drops run on the thread `@ReplMode` declares; a replacing drop without it keeps the installed generation's mode, otherwise async.
- Bundle execution waits up to 30 seconds for an attached JVM that is recognizably still starting; a timeout reports `target-not-ready` plus the last observed identity.

## prepare — compile without executing

```
java -jar mcrepl.jar prepare <pid|+> Src.java --out=submission.zip [source options]
```

Source options match `run` (`--source-namespace`, `--minecraft`, `--classpath`, `--javac`, `--release`, `--class`, `--cache`, `--offline`, `--refresh`, `--verbose`); `--mode` and `--replace` apply only to execution. `prepare` compiles and remaps for the attached target but sends nothing — the principal debugging/reproducibility command when you want to inspect what would be submitted. The archive holds only your compiled classes and resources; the preparation report (including the mapping profile) is printed as JSON. It still needs the attached target for identity.

For low-level precompiled work, `exec`/`exec-client`/`exec-server <pid|+> <class-or-archive> <binary-name> [method]` submit a raw `.class` or submission archive and allow a non-`run` entry method name.

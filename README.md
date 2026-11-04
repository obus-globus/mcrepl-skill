# mcrepl skill

An agent skill that teaches Claude to use [mcREPL](https://github.com/obus-globus/mcrepl): attach to a running Minecraft Java Edition client or server (1.7.10 through 26.3, on Vanilla, Fabric, Legacy Fabric, Forge or NeoForge) and execute Java code inside it. The skill covers one-shot snippets, universal REPLs that compile against many game versions, reversible mixin-style hooks, and distributable `.mcrepl` bundles.

## Layout

- `skill/` is the skill: `SKILL.md`, `references/*.md` and `examples/*.java`.
- `skill/mcrepl.jar` and `skill/licenses/` are produced by the build script and stay out of git.
- `scripts/build.ps1` downloads a pinned mcREPL release and packages the skill.
- `dist/mcrepl.skill` is the packaged skill the build writes.

## Install

Run the build script first; it fills `skill/` and writes `dist/mcrepl.skill`. Then either install the `dist/mcrepl.skill` package, or use the `skill/` folder directly as a skill directory named `mcrepl`, for example `~/.claude/skills/mcrepl`.

## Build

```powershell
pwsh scripts/build.ps1
```

The script (PowerShell 7) downloads `mcrepl.jar` from the pinned release at https://github.com/obus-globus/mcrepl/releases, verifies it against the SHA-256 the release publishes, downloads the license texts into `skill/licenses/`, and packages everything under a top-level `mcrepl/` folder as `dist/mcrepl.skill`. `-Version` selects another release; `-JarSha256` pins the expected hash of its jar.

## Requirements

- A JDK to run the bundled CLI, because it compiles Java source. The game itself runs on a JRE.
- mcREPL attaches to running game JVMs owned by the same user. On JVMs without the JDK Attach API it extracts and runs the jattach executables bundled in the jar.
- First use of mapped source per Minecraft version downloads mappings into a per-user cache; later runs work with `--offline`.

## License

The skill content is MIT, see [LICENSE](LICENSE). After a build, `skill/licenses/` holds mcREPL's MIT license, `THIRD_PARTY_NOTICES.md`, `ASM-LICENSE.txt` (BSD-3-Clause) and `jattach-LICENSE.txt` (Apache-2.0), covering the third-party code inside the jar. mcREPL's source is at https://github.com/obus-globus/mcrepl.

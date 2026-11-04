# mcrepl skill

An agent skill that teaches Claude to use [mcREPL](https://github.com/obus-globus/mcrepl): attach to a running Minecraft Java Edition client or server (1.7.10 through 26.3, on Vanilla, Fabric, Legacy Fabric, Forge or NeoForge) and execute Java code inside it. The skill covers one-shot snippets, universal REPLs that compile against many game versions, reversible mixin-style hooks, and distributable `.mcrepl` bundles.

## Install

Download `mcrepl.skill` from the [latest release](https://github.com/obus-globus/mcrepl-skill/releases) and install it as a skill. Each release is tagged with the mcREPL version it bundles, for example `v0.4.10`.

To install from a checkout instead, run the build script (see below); it fills `skill/` and writes `dist/mcrepl.skill`. Then install that package, or use the `skill/` folder directly as a skill directory named `mcrepl`, for example `~/.claude/skills/mcrepl`.

## Layout

- `skill/` is the skill: `SKILL.md`, `references/*.md` and `examples/*.java`.
- `skill/mcrepl.jar` and `skill/licenses/` come from the mcREPL release; the build script downloads them and git ignores them.
- `scripts/build.ps1` pins the mcREPL version and its jar's SHA-256, and packages the skill as `dist/mcrepl.skill`.
- `.github/workflows/release.yml` builds the package on every `v*` tag and attaches it to a GitHub release.

## Build

```powershell
pwsh scripts/build.ps1
```

The script (PowerShell 7) downloads `mcrepl.jar` from the pinned release at https://github.com/obus-globus/mcrepl/releases, checks its SHA-256 against both the pinned hash and the checksum the release publishes, downloads the license texts into `skill/licenses/`, and packages `SKILL.md`, the jar, the references, the examples and the licenses under a top-level `mcrepl/` folder as `dist/mcrepl.skill`. Entries carry a fixed timestamp, so the same inputs give the same package.

To bundle another mcREPL release, update the `-Version` and `-JarSha256` defaults together (the parameters override them for a one-off build) and push the matching tag, `v` plus the version; the release workflow checks that the tag and the pinned version agree, builds the package and publishes the release.

## Requirements

- A JDK to run the bundled CLI, because it compiles Java source. The game itself runs on a JRE.
- mcREPL attaches to running game JVMs owned by the same user. On JVMs without the JDK Attach API it extracts and runs the jattach executables bundled in the jar.
- First use of mapped source per Minecraft version downloads mappings into a per-user cache; later runs work with `--offline`.

## License

The skill content is MIT, see [LICENSE](LICENSE). After a build, `skill/licenses/` holds mcREPL's MIT license, `THIRD_PARTY_NOTICES.md`, `ASM-LICENSE.txt` (BSD-3-Clause) and `jattach-LICENSE.txt` (Apache-2.0), covering the third-party code inside the jar. mcREPL's source is at https://github.com/obus-globus/mcrepl.

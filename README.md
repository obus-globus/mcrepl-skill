# mcrepl skill

An agent skill that teaches Claude to use [mcREPL](https://github.com/obus-globus/mcrepl): attach
to a running Minecraft Java Edition client or server and run Java code inside it. mcREPL covers
1.7.10 through 26.4.1 on Vanilla, Fabric, Legacy Fabric, Forge, and NeoForge.

With the skill installed, Claude can:

- run a one-shot snippet in a live game and read back the result,
- write universal REPLs that compile against many game versions from one source file,
- install reversible mixin-style hooks into classes the game has already loaded,
- build distributable `.mcrepl` bundles.

The skill bundles `mcrepl.jar`, so nothing else needs downloading.

## Install

Download `mcrepl.skill` from the
[latest release](https://github.com/obus-globus/mcrepl-skill/releases) and install it as a skill.
Each release is tagged with the mcREPL version it bundles, for example `v0.4.11`.

To install from a checkout instead, run the build script below. It fills `skill/` and writes
`dist/mcrepl.skill`. Install that package, or use the `skill/` folder directly as a skill directory
named `mcrepl`, for example `~/.claude/skills/mcrepl`.

## Requirements

- A JDK to run the bundled CLI, because it compiles Java source. The game itself may run on a JRE.
- The game must be a JVM owned by the same user. Where the JDK Attach API is unavailable, the jar
  extracts and runs its bundled jattach binary instead.
- The first use of mapped source for a Minecraft version downloads mappings into a per-user cache
  and needs network access. Later runs work with `--offline`.

## What is in it

`skill/` is the skill itself:

- `SKILL.md`, the instructions Claude reads: quick start, choosing a source namespace, execution
  modes, the resident REPL lifecycle, universal REPLs, and when to open each reference.
- `references/universal-repls.md`, `mixins.md`, `mappings.md`, `projects-and-bundles.md`, and
  `gotchas.md`, read on demand.
- `examples/EnableFlight.java` and `examples/Fullbright.java`, two complete universal REPLs, one
  plain and one with hooks.
- `mcrepl.jar` and `licenses/`, downloaded from the pinned mcREPL release by the build script and
  ignored by git.

`scripts/build.ps1` pins the mcREPL version and its jar's SHA-256 and packages the skill.
`.github/workflows/check.yml` builds the package for every pull request and compiles the examples with
the bundled jar. `.github/workflows/release.yml` builds the package on every `v*` tag and attaches it
to a GitHub release.

## Build

```powershell
pwsh scripts/build.ps1
```

The script needs PowerShell 7. It downloads `mcrepl.jar` from the pinned release, checks its
SHA-256 against both the pinned hash and the checksum the release publishes, downloads the license
texts into `skill/licenses/`, and packages `SKILL.md`, the jar, the references, the examples, and
the licenses under a top-level `mcrepl/` folder as `dist/mcrepl.skill`. Entries carry a fixed
timestamp, so the same inputs give the same package byte for byte.

To move to another mcREPL release, change the `-Version` and `-JarSha256` defaults together, then
push the matching tag, `v` plus the version. The parameters can also be passed on the command line
for a one-off build. The release workflow checks that the tag and the pinned version agree before
it builds and publishes.

## License

The skill content is MIT; see [LICENSE](LICENSE). After a build, `skill/licenses/` holds mcREPL's
MIT license, `THIRD_PARTY_NOTICES.md`, `ASM-LICENSE.txt` (BSD-3-Clause), and
`jattach-LICENSE.txt` (Apache-2.0), covering the third-party code inside the jar. mcREPL's source
is at https://github.com/obus-globus/mcrepl.

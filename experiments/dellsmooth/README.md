# Recovered DellSmooth daemon and CLI

This is the retained final DellSmooth source from the December investigation, **not** the upstream AnimationFix application. It is an experimental historical snapshot, not a newly validated fix.

- `main.swift` and `Info.plist`: copied unchanged from the retained installed app bundle.
- `build.sh`: new, build-only packaging for that recovered source.
- `LaunchAgent.plist.in`: the retained service definition with machine-specific executable/log paths replaced by build-time substitutions.
- The source contains both the daemon and command client; there is no separate final CLI-only source. The new build exposes the client through a symlink to the app executable.
- The final historical install commands updated the CLI binary and the app's `Resources/main.swift`, but did **not** replace `Contents/MacOS/DellSmooth`. The two installed historical binaries were not byte-identical. Bundled source alone therefore does not establish the bundled executable's provenance; this packaging does not claim to reproduce either historical binary or signature.

The earlier [menu-bar revisions](../archive/2026-12-10-14/README.md) and this later CLI daemon are different revisions. This revision has no menu UI. Its last historical state was **stopped/disabled after a permission-blocked rebuild/re-signing**. Publishing/building these files does not repair that grant or restart the installed helper.

## Build without installation

Requires macOS, Apple's Command Line Tools, and an Apple SDK containing ScreenCaptureKit.

```sh
./experiments/dellsmooth/build.sh
./experiments/build/dellsmooth/dellsmooth --help
```

An optional first argument selects a different output directory. Existing app, CLI, plist, or log-directory outputs are refused rather than overwritten. The script compiles the retained source, assembles an ad-hoc-signed app, creates the CLI symlink, and renders a LaunchAgent plist. It does **not** install anything, load/enable a service, request capture access, start capture, or modify display settings.

Generated output:

```text
experiments/build/dellsmooth/
  DellSmooth.app/
  dellsmooth -> DellSmooth.app/Contents/MacOS/DellSmooth
  local.jieniu.DellSmooth.plist
  logs/
```

The generated plist contains absolute paths into that output directory. Keep it in place; regenerate into a fresh output directory rather than moving it and loading a stale plist. `LaunchAgent.plist.in` itself is not loadable. The original bundle's macOS 13 minimum is preserved metadata, not a tested compatibility claim across macOS versions.

## Capture behavior and permissions

The daemon selects exactly one screen whose localized name contains `U3219Q`. It requests a 36×64 ScreenCaptureKit stream with a one-second minimum interval, queue depth three, cursor included, and no audio. It discards image content, while publishing status/PID files under the current user's `.local/state/dellsmooth` directory.

`completeFrames` is a first-complete-frame health flag: it becomes one and stops counting. Frame production continues. This is **not** the upstream first-frame-latch/quiet-delivery implementation, nor a measurement of current frame flow.

Screen Recording permission is required. This revision checks permission before starting and can remain disabled with a permission-required status; it does not implement an interactive permission-repair workflow. Rebuilding/re-signing can invalidate an existing grant. Sleep/wake and display-change recovery exist in the source but were not validated as a complete reliability suite.

## CLI

No arguments, `help`, and `--help` print usage without contacting the service. Other commands use a per-user Mach XPC service.

| Command | Behavior / caveat |
| --- | --- |
| `daemon` | Starts the background capture controller; default state is capture enabled. Intended to run through the generated LaunchAgent. |
| `status [--json]` | Queries daemon state; connection can launch an enabled on-demand service. |
| `wait [--json]` | Waits for running capture with a first complete frame; not an animation-smoothness test. |
| `pause` | Requests capture stop; reply may precede completion of the stop. |
| `resume` | Enables capture, subject to display availability and permission. |
| `restart` | Requests capture restart. |
| `quit` | Requests daemon exit; the client attempts to disable the LaunchAgent after a successful reply. Not a substitute for explicit service shutdown if the request fails. |
| `probe init` | Acknowledges app/display initialization. Does not disable capture. |
| `probe create` | Creates a Dell display link without starting callbacks. |
| `probe start` | Starts timing callbacks, without adding drawing or a new capture stream. Existing capture is unaffected. |
| `probe stop` | Stops/releases the timing link. Does not stop capture. |

Even `status` is not guaranteed to be observational at the service-lifecycle level: connecting to an enabled Mach service can launch the daemon, whose initial state enables capture. A timing-only comparison must separately pause capture and confirm that stopping completed. Do not interpret `probe start` as making an already-running capture session disappear.

## Optional service loading

**Not run as part of artifact publication.** The original service/bundle identifiers are preserved. They collide with an existing DellSmooth installation, including an installed service that is currently disabled. Do not load this alongside that installation or overwrite its files. The following is for an account without an already-registered DellSmooth service, after deliberate permission/setup decisions:

```sh
OUTPUT="$(cd experiments/build/dellsmooth && pwd)"
DOMAIN="gui/$(id -u)"
launchctl enable "$DOMAIN/local.jieniu.DellSmooth"
launchctl bootstrap "$DOMAIN" "$OUTPUT/local.jieniu.DellSmooth.plist"
"$OUTPUT/dellsmooth" status --json
```

`RunAtLoad` is true, matching the retained service definition: loading it launches the daemon and may start capture immediately if authorized. These commands register it in the current GUI session; the build does not copy it into `Library/LaunchAgents` for persistent login startup.

To stop this service without depending on a successful capture-control reply:

```sh
DOMAIN="gui/$(id -u)"
launchctl disable "$DOMAIN/local.jieniu.DellSmooth"
launchctl bootout "$DOMAIN/local.jieniu.DellSmooth"
```

Use those only for the DellSmooth service you intentionally loaded. They change service state. Re-enabling/reloading is an explicit choice, not part of building or checking CLI help.

## Evidence boundary

See [the investigation ledger](../../INVESTIGATION.md#d13-03--cli-replacement-and-last-verified-dellsmooth-state) for the historical CLI cutover, and [the tiny-capture test](../../INVESTIGATION.md#d11-04--completed-tiny-capture-off--on--off-experiment) for the earlier positive user-observed comparison. The successful historical capture comparison was not a proof that this later permission-blocked build was capture-healthy.

The independently recovered final historical source matches the retained `main.swift` byte for byte. The new build compiles that source once and shares the resulting executable between app and CLI; it avoids source/binary ambiguity in the new output, not the historical capture-permission failure.

The upstream README's minimal-access claims apply to the upstream application, not automatically to this helper or the other experimental tools. DellSmooth uses XPC, writes local status/log data, and has explicit service-control behavior.

## Publication verification

The build completed in Swift 5 language mode. The resulting CLI printed help and rejected an invalid `probe` argument before contacting XPC. Generated plist paths containing spaces and an ampersand resolved correctly; signature verification passed, and a repeat build refused to overwrite the existing binary.

The unchanged historical source emitted **actor-isolation and non-Sendable capture warnings**. It is not Swift 6-clean, and this build check is not a concurrency or daemon-reliability validation. Those warnings were not suppressed or repaired as part of source recovery.

No daemon, capture session, or LaunchAgent was started for these checks. Generated proof artifacts were removed afterward; the installed helper was untouched.

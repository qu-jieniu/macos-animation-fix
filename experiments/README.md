# Investigation source and tooling

Companion source for the [December investigation ledger](../INVESTIGATION.md). This directory separates recovered experimental code from new build packaging. It does not replace the upstream AnimationFix app or provide an automatic benchmark suite.

## Start here

| Location | Contents / status |
| --- | --- |
| [dellsmooth](dellsmooth/README.md) | Retained final DellSmooth daemon/client source, original bundle metadata, a portable LaunchAgent template, and a new build-only script. Build and CLI-help checks passed; historical concurrency warnings remain. |
| [December 8 archive](archive/2026-12-08/README.md) | Recovered Safari benchmark fixtures/drivers/evaluation cells, Metal presentation timing, cursor-crossing versions and probes, event watcher, and EDID generator source. |
| [December 10–14 archive](archive/2026-12-10-14/README.md) | 98 recovered files: historical DellSmooth menu/socket revisions, capture/cursor/timing probes, Metal variants, Calendar/Safari instrumentation, AX/menu attempts, recorder controllers, and original embedded commands. |
| [display-modes.swift](probes/display-modes.swift) | Retained read-only screen/mode enumeration source. |
| [menu-bar-widths.m](probes/menu-bar-widths.m) | Retained Accessibility/menu geometry probe; historical assumptions and measurements, not a general validated inspector. |
| [menu-bar-first-attempt.m](archive/menu-bar-first-attempt.m) | Preliminary retained snapshot with import/type and ownership problems. Preserved as an unsuccessful attempt, not offered as a working tool. |
| [SOURCES.json](SOURCES.json) | Canonical inventory of 124 recovered artifacts: provenance, hashes, modifications, limitations, and original DellSmooth compiler/signing invocations. |

## Build DellSmooth without running it

```sh
./experiments/dellsmooth/build.sh
./experiments/build/dellsmooth/dellsmooth --help
```

Only those build/help commands are non-activating. Read the [DellSmooth lifecycle notes](dellsmooth/README.md#cli) before using other commands: even an XPC status query can launch an enabled on-demand daemon. Loading the generated LaunchAgent can immediately start capture if permission is available. The build does not load it, install anything, or repair the historical capture-permission failure.

## What “recovered” means

- Complete source bodies were recovered from retained files or full historical source-write/post-edit records. They were not recreated from prose descriptions or invented to match the measured results.
- `*.inline.*` and `*.eval.*` files are preserved commands/evaluation cells with descriptive archive filenames, not claims that standalone files existed originally.
- Significant superseded implementations remain identified as snapshots. Original errors and misleading comments are not silently converted into new historical results; consult the ledger and per-file limitations.
- New packaging is identified as such. A newly compiled binary is not the historical executable, signature, permission grant, or a repeat of the original performance trial.
- Source hashes establish which recovered text is included, not scientific validity or runtime safety.

## Execution and privacy boundaries

**Do not run every archived file.** Some scripts actively move the pointer, resize/select Safari tabs, change display rotation or private debug settings, start capture, request permissions, stop/reopen helpers, terminate Instruments, invoke privileged tracing, or write diagnostic data. They may assume historical coordinates, PIDs, display identifiers, private API addresses/ABIs, temporary paths, browser state, or an existing evaluation namespace. Compilation alone does not validate those assumptions or make an old trial safe on the current desktop.

Review the relevant source, provenance, required permissions, target selection, and restoration steps before a deliberate experiment. Keep fixture servers and generated output in an isolated working directory. Raw logs, samples, captured buffers, screenshots, real browser/event data, hardware-identifying EDID/profile files, and compiled binaries are not included in this archive and should not be added as public test output.

The upstream README's minimal-access description applies to its own app, **not** automatically to these experiments. DellSmooth uses XPC and local status/log files; other probes use Accessibility, mouse events, process inspection, or loopback HTTP. This publication did not enable services, grant permissions, change displays/VMs, or repeat the performance experiments.

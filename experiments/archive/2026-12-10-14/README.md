# December 10–14 source archive

98 recovered source/configuration files and command snapshots. The byte-identical final daemon/CLI source is stored once in [dellsmooth/main.swift](../../dellsmooth/main.swift), outside this historical archive. Together with the earlier archive and retained files, [SOURCES.json](../../SOURCES.json) inventories 124 recovered artifacts, their SHA-256 hashes, provenance, privacy substitutions, and limitations.

These are complete recorded source bodies, not implementations recreated from the investigation narrative. Successful edits are applied in recorded order; significant superseded or failed variants remain separate. The cutoff is the original publication request, `2026-12-14T18:36:29.735Z`; later recovery/build commands are not recast as historical experiments.

## Catalog

| Family | Source / status |
| --- | --- |
| DellSmooth menu revisions | [1.0](dellsmooth-menu/1.0/main.swift), [1.1](dellsmooth-menu/1.1/main.swift), their bundle metadata, and the [cursor-test controller](dellsmooth-menu/cursor-test/run.sh). Distinct from the later CLI daemon. |
| Tiny capture and GPU-load comparison | [capture helper](dell-capture/main.swift), [GPU heartbeat](dell-gpu-heartbeat/main.swift). Source presence alone does not establish a successful comparison. |
| Cursor and quiet-delivery controls | [CursorCause](dell-cursor-cause/main.swift), [FrameFlow](dell-frameflow/main.swift), bundle metadata and controllers. FrameFlow QUIET is an active stream with a long delivery interval, not capture off. |
| Private-API queries and code inspection | [GPU query](dell-gpu-query/query.m), `dell-counter-code`, `dell-flag-receiver`, `dell-update-signature`, `dell-update-flags`, `dell-packed-flags`, and the `inspect.c` probes. Unsupported build-specific addresses/ABIs, not portable APIs. |
| Local display/debug controls | [detachment attempt](dell-detach-trial/option.c), [alternative controls](dell-alternative-controls/), [cursor scale](dell-cursor-policy/cursor.mm). Includes setters; guard-rejected attempts are not successful setting changes. |
| Timing and display-link controls | [cadence policy](dell-cadence-policy/timing.m), [display-link client](dell-displaylink-trial/client.mm), [staged probe](dell-staged-probe/staged.mm), [animation timing](dell-animation-measure/). Callback/counter values are not physical presentation FPS. |
| Original CLI support | [XPC probe](dellsmooth-build/xpcprobe.swift), [probe LaunchAgent](dellsmooth-build/local.jieniu.DellSmooth.probe.plist), [permission helper](dellsmooth-build/permission.swift). The permission helper requests access; it is not a passive check. |
| Display/window inventories and invalid collectors | [native-trace snapshots](dell-native-trace/), [window counter](dell-wincount.swift), [passive-latency helper](dell-passive-latency.c). Historical display IDs/PIDs and known measurement defects remain. |
| Native Metal variants | [invalid prohibited window](metal/invalid-prohibited-window.m), [visible default-drawable probe](metal/default-drawable-count.m), [two-drawable probe](metal/drawable-count-2.m). Separate attempts, not interchangeable results. |
| Calendar | [AX structure](calendar-ui-structure.swift), [single-cycle capture](calendar-animation-capture.m), [trace-value transform](calendar-trace-values.xsl). No real event data or captured pixels are published. |
| Safari | [animation observer](safari-animation-observer.m), [corrected synthetic drag](safari-animation/drag.m). Software timing/pixel-change proxies, not optical panel measurements. |
| AX/menu inventories | [Swift AX attempt](dell-axdepth.swift), [Objective-C AX attempt](dell-axdepth.m), `dell-ferdium*.m`, [menu-bar attempt](dell-menubar.m), [menu geometry](dell-mb.m). Includes failed compilations; AX depth is not render-layer depth. |
| Recorder lifecycle and watchdogs | [initial watchdog](dell-watchdog-8310.sh), [comparison driver](dell-compare-8310.applescript), [GUI lifecycle](dell-gui-lifecycle/), [transition controls](dell-transition/). Can stop Instruments; failed/aborted traces remain failed/aborted. |
| Embedded original commands | [recorded-commands](recorded-commands/): compilation/rotation attempts, tracing, privileged sampling, signpost collection, and marker-owned Safari controls. Timestamp filenames are archive labels, not an ordered runner. |
| Unfinished dirty-rectangle capture | [original source](dell-dirty.m), [SDK bridge attempts and export assembly](dirty-rectangle/). Failed source is preserved without inventing missing implementations. |
| Superseded daemon | [socket-control prototype](dellsmooth-daemon/superseded-socket-prototype/main.swift). Not the final XPC implementation; build the [final daemon/CLI](../../dellsmooth/README.md) instead. |

The manifest also records the observed original menu 1.0, menu 1.1, and final CLI compiler/signing invocations. Those historical temporary paths are provenance, not current build instructions.

## Execution and privacy boundaries

**Do not execute this directory as a suite.** Historical controllers can change display modes/rotation/cursor scale, stop or reopen helpers, terminate Instruments, generate input, request capture permission, record private desktop content, or invoke privileged tracing. Some restoration paths are not interrupt-safe. Hardcoded PIDs, coordinates, temporary directories, addresses, marker files, and external runtime bindings are not current targets or a standalone environment.

Private home literals were parameterized where recorded in provenance. Three watchdogs require an explicit `INSTRUMENTS_CACHE_DIRECTORY` instead of publishing the original private cache path. These substitutions do not make the scripts generally portable or safe. No private input datasets, captured output, device-identifying payloads, credentials, or compiled binaries are included. The historical `vm_io.sh` remains source provenance only; memory/RAM is not a causal line of this investigation.

Read the [ledger's source-level invalidations](../../../INVESTIGATION.md#source-level-invalidations) before interpreting the collectors. In particular, an empty cadence array, incorrect CPU units, a failed compiler command, or stopping one capture client must not become a successful measurement or a capture-free baseline.

## Publication verification boundary

The final DellSmooth build and non-activating CLI checks are documented [separately](../../dellsmooth/README.md#publication-verification). This later archive is source recovery, not a new performance trial or a blanket claim that these historical programs compile or run. No archived diagnostic, controller, capture session, service, or UI action was executed for publication.

Publication-only checks passed: all 98 new source hashes match the manifest; 25 shell files pass `bash -n`; seven property lists pass `plutil -lint`; the XSL file parses as XML. The manifest contains 124 unique recovered paths. A targeted private-path/token/address scan found no matches. These checks do not validate the historical experiments or the uncompiled Swift/C/Objective-C variants.

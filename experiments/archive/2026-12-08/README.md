# December 8 recovered experiment source

Recovered from complete source-write arguments and successful post-edit source snapshots in the original session records. These are historical experiments, including unsuccessful and superseded approaches, **not a safe automatic test suite**. No collected logs, browsing data, screenshots, EDID blobs, or color profiles are included.

Files named `*.inline.*` or `*.eval.py` preserve complete commands/evaluation cells that were originally inline, not independently saved programs. Their descriptive filenames are new packaging. Evaluation cells can depend on earlier cells and the original execution environment; do not mistake them for standalone runners.

## Source groups

| Source | Purpose | Side effects / important limit |
| --- | --- | --- |
| [display-watch.sh](observation/display-watch.sh) | WindowServer/BetterDisplay event watcher | Writes a local system-event log; errors are not causal proof |
| [build-65hz.eval.py](edid/build-65hz.eval.py) | Original 65 Hz EDID generator/inspection cell | Reads the connected display and writes identifying EDID files; does not itself apply an override. Historical tag/descriptor offsets are device-specific, not a general-purpose editor. No input/output EDID data is included. |
| [presentlat.swift](lagbench/presentlat.swift) | Metal drawable-presentation timing | Opens/resizes a test window; the original “on-glass” comment is incorrect: `presentedTime` is software telemetry, not optical measurement |
| [generate-pages.inline.py](lagbench/generate-pages.inline.py), [instrument-pages.inline.sh](lagbench/instrument-pages.inline.sh), [probe.js](lagbench/probe.js) | Synthetic Safari pages and page-side timing instrumentation | Generates/modifies fixture HTML; page timing is not panel presentation |
| [server.py](lagbench/server.py) | Loopback fixture/logging server | Serves its working directory and writes an event log; run only in an isolated fixture directory, not a personal-data directory |
| [open-pages.inline.applescript](lagbench/open-pages.inline.applescript), [drive.applescript](lagbench/drive.applescript), [drive.js](lagbench/drive.js) | Open/drive the synthetic Safari window | Opens tabs, changes bounds and selection; historical paths/geometry, not general UI automation. `drive.js` is JXA for `osascript`, not browser JS. |
| [safari-baseline.eval.py](lagbench/safari-baseline.eval.py) | Original benchmark setup/analysis cell | Creates a browser test window, writes the JXA driver, truncates the local event log, and depends on the fixture server |
| [betterdisplay-function.eval.py](lagbench/betterdisplay-function.eval.py), [safari-landscape.eval.py](lagbench/safari-landscape.eval.py) | Historical orientation comparison cells | **Changes display rotation** using a historical ephemeral BetterDisplay tag. Not portable; restoration is not protected by `finally`. The original runtime supplied additional state/helpers. |
| [ax.swift](cursor-cross/ax.swift), [bounds.swift](cursor-cross/bounds.swift), [size.swift](cursor-cross/size.swift) | Permission/geometry preflights | Read-only queries; metadata is not an optical or physical-alignment measurement |
| [probe.swift](cursor-cross/probe.swift), [push.swift](cursor-cross/push.swift) | Synthetic cursor-crossing attempts | **Moves the pointer** using historical coordinates. Synthetic moves bypassed real edge resistance and were rejected as a valid physical-crossing test. |
| [cursor-cross.swift](cursor-cross/cursor-cross.swift) | Final physical/proportional/straight mapping experiment | **Actively warps the pointer**. Owner rejected the physical-mode crossing jump; no permanent deployment was adopted. |
| [AppKit monitor snapshot](cursor-cross/snapshots/appkit-monitor.swift), [Quartz edge-mode snapshot](cursor-cross/snapshots/quartz-edge-modes.swift) | Earlier distinct cursor-helper approaches | Superseded, state-changing experimental implementations; preserved for the investigation history, not recommended alternatives |

The original source is preserved without correcting its implementation or re-running the user trials. Known interpretation corrections and outcomes are in the [investigation ledger](../../../INVESTIGATION.md#december-8-display-orientation-settings-and-crossing-experiments). The [source manifest](../../SOURCES.json) identifies provenance, snapshot status, hashes, and per-file limitations.

## Reproduction boundaries

- Historical paths such as `/tmp/lagbench`, coordinates, display tags, and assumed application state are not portable configuration. Do not run the archived orientation or pointer scripts against the current desktop unchanged.
- The fixture generator and exact instrumentation statement are retained instead of claiming that newly generated HTML would be an original recovered artifact.
- The Metal collector is an original experimental implementation, not a vetted benchmark library. Its historical figures must retain their measurement limitations.
- The evaluation cells are complete cells, not invented replacements for the original runtime. No fake `sh` helper or synthetic historical result has been added.
- Existing private workstation configuration utilities are outside this archive; their relevant observed outcomes remain in the ledger.

## Publication checks

The nine recovered Swift sources passed type checking in Swift 5 language mode; six Python sources/cells, two JavaScript sources, and two shell snippets passed syntax parsing. These checks did not execute the archived programs, apply the EDID, move the pointer, change rotation, open Safari, or repeat the measurements. A complete parsed evaluation cell can still depend on unavailable runtime state.

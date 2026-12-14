# Display and native-animation investigation — December 2026

This is an independent investigation record for the `qu-jieniu/macos-animation-fix` fork. It supplements, rather than rewrites, the upstream README's experiments. The documentation baseline is upstream revision `9d0c26ef024854aca4f075184b5bb39ee0cbc48e`.

**Status: no confirmed common root cause or durable animation fix.** The reported lag is accepted as real. Software timing, capture output, user observations, and hypotheses are distinguished below; none is silently substituted for optical input-to-photon measurement.

This record consolidates the December 8–14 investigation, including native-animation tests, controls, and forum research. It publishes aggregate measurements and methods, not private screen contents, event titles, browser URLs, credentials, machine identifiers, or raw system logs. Temporary diagnostic programs are not a maintained benchmark suite.

Recovered test source, DellSmooth daemon/CLI code, and explicitly identified new build packaging are available in [experiments](experiments/README.md). The archive preserves failed attempts and measurement limitations; it is not an automatic test suite or a claim that the historical trials were repeated.

## Contents

- [Environment and configuration history](#environment-and-configuration-history)
- [December 8: display and orientation experiments](#december-8-display-orientation-settings-and-crossing-experiments)
- [December 10–13: topology, capture, and replacement controls](#december-1013-topology-capture-and-replacement-controls)
- [December 14: native presentation, Calendar, and Safari](#december-14-native-presentation-calendar-and-safari)
- [External forum research](#forum-research-external-evidence-not-local-test-results)
- [Alignment with macos-animation-fix](#alignment-with-macos-animation-fix)
- [Interpretation and outstanding controls](#interpretation-and-outstanding-controls)

## Reading the evidence

- **Observed:** a diagnostic returned the stated result.
- **Owner-observed:** the user reported the visual/interaction outcome; this is not a software benchmark.
- **Invalid/incomplete:** an attempted method did not yield the intended measurement.
- **[INFERENCE]:** an explanation or ranking, not an established cause.
- A new window being registered, its geometry becoming visible, pixels changing in a capture, and pixels appearing on the physical panel are different endpoints.
- Capture is an intervention: it can add work, and external reports suggest that it can also suppress some animation stutter. Profilers and repeated window queries add work too.
- A stopped temporary observer does not, by itself, prove that every background capture client on the machine is inactive.

## Environment and configuration history

| Property | December 14 observed configuration |
| --- | --- |
| Computer / OS | Apple M6 Mac mini; macOS 27.0.1, build 26A434 |
| Affected examples | Calendar event popovers; Safari tab tear-out/reinsertion; earlier Safari tab switching and window resizing |
| Dell | U3219Q, portrait at 270°, 60 Hz |
| Dell logical / backing / panel pixels | 1080×1920 / 2160×3840 / rotated 3840×2160 panel |
| Dell output | 10-bit SDR RGB Full; original Dell ICC profile |
| Other display | Samsung S85F, main display, 120 Hz; 3008×1692 logical, 6016×3384 backing, 3840×2160 output; sRGB |
| Arrangement | Dell left of the main display; Dell origin (−1080, 0) in the later tests |
| Dell transport | Native USB-C DisplayPort, four HBR2 lanes; not a DisplayLink software-display path |
| Relevant utility versions checked December 14 | BetterDisplay 5.4.1; Karabiner Core Service 16.3.0; Rectangle 2.0.3 |

The Dell's baseline backing dimensions match its native rotated panel dimensions. Generic claims about fractional downsampling do not directly describe that Dell mode. This does not establish that rotation or multi-display scheduling is free of problems.

**Configuration changes were made earlier.** December 8 included authorized changes to display modes, orientation, monitor controls, accessibility preferences, and layout. Most were reverted, but an alternative density-matched layout was accepted that day. The later December 14 configuration above is not identical to that alternative. Do not describe the entire investigation as having left all settings untouched.

BetterDisplay 5.1.1 was observed in the December 8 session; 5.4.1 was observed in the December 14 inventory. Cached update metadata was not treated as proof that an offered version was already running. The historical BetterDisplay-off rating belongs to the earlier version and configuration.

During the later Safari/Calendar controls and forum research, S85F configuration was held unchanged. Ferdium was not quit for those controls, and VM state was not changed. Earlier phases did change those states, as recorded below; memory/RAM was subsequently excluded as a causal line of investigation.

## December 8: display, orientation, settings, and crossing experiments

### D08-01 — Logs, client responsiveness, and transport

Methods included System Information, BetterDisplay readbacks, scoped display registry/DDC queries, unified logs, a temporary live watcher, and short application samples.

- Two BetterDisplay modesets appeared around the initial observation interval, but cursor-surface errors continued afterward. Continuous reconfiguration was not established as the cause.
- Clients named in missed WindowServer pings had idle sampled main threads; the warnings did not demonstrate application hangs.
- Direct WindowServer sampling was denied for insufficient privileges.
- No active Dell virtual-display/mirroring path or DisplayLink driver/application was found. No link-retraining or HPD event was observed in the examined interval; DSC was not exposed by the queries.
- The owner clarified that Safari tab switching and window resizing were the issue, not primarily cursor movement, and that the S85F felt fine.

These are bounded observations, not proof that all transport or compositor faults were absent.

### D08-02 — Portrait versus landscape, then 90° versus 270°

The owner changed the Dell to landscape and initially reported that the lag went away. Mode readbacks later showed equivalent 1920×1080 and 1080×1920 HiDPI dimensions across the orientations. Portrait was restored. **On December 10 the owner retracted the generalization and reported lag in landscape too**; the initial rating must not be presented as the final outcome.

The separate 90° test was initially deferred but **was eventually performed**: the monitor was physically flipped and macOS rotation changed to 90°. The owner confirmed an upright image and rated lag as the same as at 270°. The monitor was returned to its original physical position and 270° setting.

DDC's orientation value did not track the physical/OS change and was not a valid orientation verifier. The explanation that rotation necessarily introduces an extra GPU pass or a fixed extra frame was not demonstrated and was withdrawn.

### D08-03 — Software timing comparison

| Method / endpoint | Portrait | Landscape | Interpretation |
| --- | --- | --- | --- |
| Metal drawable-presentation timing, static probe | Approximately 33 ms median | Approximately 33 ms median | No clear orientation separation for this probe; not optical panel timing |
| Safari page-side first-frame timing during scripted tab switches | 14.7 ms aggregate value | 15.8 ms aggregate value | Page-side instrumentation, not physical display response |
| Safari resize: median of worst-frame-gap summaries | 19.2 ms | 18.0 ms | No consistent portrait penalty in these runs |
| Safari resize: p90 of worst-frame-gap summaries | 29 ms | 31 ms | Same limitation; does not negate the owner's observation |

Additional Safari-load Metal runs also failed to consistently separate the orientations. Equal software timings do **not** locate the fault inside the panel or after the Mac's output. Panel scan direction/perception remained a hypothesis; no camera or photodiode measurement was performed.

### D08-04 — 65 Hz EDID experiment

A temporary custom EDID was applied after an initial failed application attempt. Both macOS and the monitor's DDC readback reported 65 Hz. Output changed to 8-bit RGB Full.

This demonstrated signal acceptance, not verified frame delivery, lack of frame skipping, or improved animation. The owner requested restoration before rating it. Factory EDID restoration was checked byte-for-byte; portrait 270°, 60 Hz, and 10-bit RGB were restored, and the stored custom EDID was later cleared. A frame-skipping camera test and higher 70–75 Hz proposals were not performed.

### D08-05 — Guided subjective setting sweep

| Intervention actually tried | Owner-observed result | Disposition |
| --- | --- | --- |
| Quit BetterDisplay | Same | Relaunched |
| 8-bit RGB instead of 10-bit | Worse | Reverted |
| 1080×1920 without HiDPI | Better, much blurrier | Reverted |
| 900×1600 HiDPI | Same | Reverted |
| Native 2160×3840 without HiDPI | Smooth, text tiny | Reverted |
| 1440×2560 without HiDPI | Initially smooth; later only acceptable; too small | Reverted |
| 1296×2304 without HiDPI | Laggy | Reverted |
| Reduce Transparency and Reduce Motion together | Windows better; menu still laggy | Initially retained, subsequently reverted |
| Global window-animation defaults | Same | Removed |
| BetterDisplay standard/static menu and no icon bounce | Its dropdown improved; hidden-item expansion unchanged | Initially retained, subsequently reverted |
| Physically flipped monitor / 90° rotation | Same as 270° | Restored |

The inconsistent resolution ratings do not justify a simple pixel-count or HiDPI-only diagnosis. The paired accessibility change did not isolate which setting affected the experience. Some mode-selection commands did not select the requested mode; a later mode-number selection and readback established the 1440×2560 trial.

### D08-06 — Monitor color controls and Smart HDR

The initial identification of the monitor preset as Standard was corrected: Custom Color was identified through DDC preset value 12, with gains 100/99/97. Response Time was already Fast and Smart HDR initially Off according to the owner; the queried DDC values did not independently verify subsequent changes to those controls.

An owner-operated Response Time Normal / Smart HDR Desktop trial changed the monitor's reported identity, added advertised HDR metadata, and selected 1296×2304 HiDPI. The active Mac signal remained SDR. Returning Smart HDR Off restored the prior identity and baseline mode/protections. Response Time restoration remained owner-reported.

A separate configuration-repair exercise established that explicitly writing preset value 11 selected Color Temp., whereas rewriting the existing gains selected Custom Color again. The owner confirmed the OSD. A revised configuration script passed a sequence of unchanged state → forced wrong preset → three corrective gain writes → preset readback 12 → unchanged state. This was a preset-restoration fix, not an animation fix.

### D08-07 — Spaces, restoration, and configuration-script checks

- “Displays have separate Spaces” was changed in preferences, but no logout had occurred when the owner rated a slight improvement. The change had not taken effect: **this was not a valid separate-Spaces A/B**. The original/default enabled value was restored.
- Brightness was restored from 0.25 to 0.32 through a temporary configuration-script copy. An initial main-display assertion failed because BetterDisplay returned `on` rather than `true`; the protection-restoration trap ran. After correcting that temporary check, application succeeded and a subsequent run made no changes.
- Menu-bar hidden-item expansion and BetterDisplay's own dropdown animation were treated as separate behaviors.

### D08-08 — Cursor-crossing helpers and accepted layout alternative

Temporary helpers tried AppKit movement monitoring, a listen-only Quartz event tap, edge clamping, and density remapping. Real mouse trials exposed a display-boundary classification bug. Later physical crossings exercised bottom-strip exits successfully, but density remapping produced a visible post-crossing jump that the owner rejected. The helper was stopped and not adopted.

Synthetic pointer movement could bypass physical edge clamping, so it was rejected as a valid reproduction of crossing resistance.

| Layout trial | Outcome |
| --- | --- |
| Dell 945×1680 HiDPI, TV unchanged | Tried with visual alignment adjustments; not the final choice |
| Dell native 1080×1920 HiDPI; TV 3360×1890 HiDPI at 120 Hz; Dell origin (−1080, −15) | Owner accepted and requested persistence as an alternative preset |

The physical-height calculation gave approximately 27.4 points/cm on the Dell, 24.8 on the original TV mode, and 27.7 on the accepted alternative TV mode. The accepted geometry left 15-point non-overlap strips at the Dell's top and bottom.

That alternative was saved in a separate workstation-configuration repository on a local work branch; it was not pushed, merged, or deployed as the default. The ordinary apply script still selected the older preset. A requested logout returned success, but completed logout/login and post-login persistence were not observed. Crossing geometry improved by owner rating; portrait-animation lag was not proven fixed.

### D08-09 — Failed acquisition attempts and unperformed alternatives

- An Instruments recording timed out; export reported `Document Missing Template Error`. Another attempt ran out of disk space after temporary traces grew to approximately 12.6 GB. Cleanup followed. A narrower Display/Hitches recording stalled and was stopped. No usable comparative trace resulted.
- Both attempted display captures failed to produce images. That failure alone did not establish a specific permission cause.
- A fractional-second unified-log query was rejected; a whole-second query was used instead.
- Dell manual retrieval was blocked; unsupported-hardware explanations were not confirmed from a retrieved manual.
- Lowering the S85F to 60 Hz was declined during this phase. Virtual-display mirroring/rotated streaming, YCbCr alternatives, individual compositor-filter workarounds, new cables/ports/monitors, and external hardware rotation remained proposals here. Some were subsequently tried in the December 10–13 phase below.
- An OS upgrade was researched but not performed; the owner chose to remain on 27.0.1.

## December 10–13: topology, capture, and replacement controls

Dates follow the recovered session chronology. The final CLI cutover was on December 13 local evening, corresponding to early December 14 UTC. These earlier trials materially qualify the later summaries: tiny-capture cycling and quiet delivery were actually tried, and several initially promising visual results did not persist.

### D10-01 — Color-state check and historical resource branch

Live Dell DDC readings were Custom Color preset 12, gains 100/99/97, brightness 32, and contrast 75. BetterDisplay's GUI showed stale-looking 50% values for all three gains. Two generated ICC files were each 3,372 bytes and differed at six bytes, including five timestamp bytes and one tag byte. This did not establish full calibration equivalence; no color change was made during that check.

A separate historical resource branch stopped a VM, disabled associated startup services, changed Ferdium's `runInBackground` to `false`, and restarted Ferdium. The owner subsequently reported that the Dell remained laggy. This is recorded as an unsuccessful historical intervention, not a memory diagnosis. VM identities and operational details are intentionally omitted. Those actions must not be conflated with the later phases in which VM/Ferdium state was held fixed.

### D10-02 — Display topology and repeated mode comparisons

| Intervention actually tried | Owner-observed result / readback | Limitation or disposition |
| --- | --- | --- |
| BetterDisplay portrait virtual display, streaming then mirroring | Initial cursor/window-coordinate mismatch; subsequently rated the same | Physical Dell remained rotated 270°, so this did not remove physical-display rotation. Stream/mirror and virtual display were removed; a later saved association was inactive. |
| Dell 1080×1920 HiDPI → non-HiDPI | Same | HiDPI restored; differs from the earlier, more favorable rating |
| S85F 120 → 60 Hz | S85F Calendar remained smooth; Dell remained laggy at 60/60 Hz | BetterDisplay restart overlapped, so not a strictly single-variable comparison. S85F restored to 120 Hz. |
| Dell landscape, 1920×1080 HiDPI, rotation 0° | Animation still laggy in landscape | Retracted the earlier landscape-only improvement claim |
| Dell 10 → 8-bit RGB while landscape | Brief smoothness, then lag; described as seconds to approximately half a minute | No sustained benefit; restored portrait 270° and 10-bit |
| Activity observation across smooth-to-laggy transition | Approximately 40–50% WindowServer CPU during motion without a corresponding upward ramp | Activity counters did not measure missed presentation deadlines |
| Dell without S85F | Smooth | Subjective topology result, not proof of the responsible subsystem |
| Cable swaps/replugs | Still laggy; enumeration and negotiated modes changed | Did not rule out every physical port/controller/topology |
| Restore TV input settings | Owner restored Input Signal Plus; later signal readback was 4K120, 10-bit RGB | Logical S85F mode ended at 3008×1692, not the prior 3360×1890; Dell placement ended at (−1080, 0), not (−1080, −15). This was not an exact restoration of all initial settings. |

Scoped transport mapping corrected the earlier HBR3 attribution: Dell used HBR2; S85F used HBR3. A temporary S85F state negotiated two lanes and 8-bit YCbCr 4:2:0, but a later reading on the same enumerated USB-C port showed four lanes. This did not establish a permanently two-lane port. A registry `HDMI@1` label also did not override the owner's statement that native HDMI was not being used: there was no confirmed physical-native-HDMI A/B.

Linux/Windows smoothness was an owner report, not a matched cross-OS benchmark performed in these sessions.

### D11-01 — Effective Spaces and application-isolation trials

Unlike the un-applied December 8 preference change, separate Spaces was actually turned off and applied through logout/login. The owner still reported substantial lag. Restoring the preference to ON initially left the live session in shared Spaces until another logout applied it.

The owner also reported lag with BetterDisplay off. Sunshine was stopped and its launch agent temporarily unloaded, not permanently disabled; the subsequent comparison was unchanged. Sunshine was running again later, with no established record of who restarted it. Absence of network traffic/listeners did not prove absence of capture.

### D11-02 — Instruments acquisition and transient smoothing

| Attempt | Observed result | Qualification |
| --- | --- | --- |
| CLI Animation Hitches, 100 seconds | Finalization timeout and `Document Missing Template Error` | No usable timing result |
| GUI Animation Hitches / All Processes, both displays | Approximately 80 seconds and 22.5 GB raw data; save/export failed with missing instrument run data | No usable hitch attribution |
| Instruments open, not recording | Laggy | Opening the application alone was insufficient |
| Recording intended for 30 seconds, later reconstructed as approximately 43 seconds; Stop while leaving Instruments open | Improvement; still smooth approximately twelve minutes later; lag returned after Instruments closed | User-observed behavior, not a valid exported trace |
| Later recording with storage guard | Smooth for about ten seconds, then lag before Instruments closed | Guard closure did not explain that slowdown |
| Five-second baseline followed by intended twenty-second recording | Guard stopped the recording after approximately eight seconds; owner reported smooth | Too short to test the usual later deterioration |

Early recordings consumed approximately 48 GiB and left roughly 100 MiB free. Cleanup restored 48.46 GiB free. Later guard triggers measured total filesystem free-space loss, not proven trace growth: one abort saw 2.29 GiB loss but only 440 KiB visible trace-cache growth. The unexplained remainder was not assigned to Instruments as fact.

### D11-03 — Attempts to reproduce Instruments' beneficial side effect

| Substitute / control | Observed result |
| --- | --- |
| Three-minute keep-awake assertion after closing Instruments | Lag returned |
| Time Profiler, 30 seconds | Still laggy |
| Display-only instrument, 45 seconds | Still laggy, but recording ended with an error; not a clean exclusion |
| GPU buffer-fill heartbeat, 60 seconds, 4 MiB buffer | No improvement; increased GPU clocks were not verified |
| Trace-facility reservation, 30 seconds, no event storage | Unchanged; original ownership restored |
| Graphics-event tracing, 16 MiB circular RAM buffer, 30 seconds | Initial setup aborted because circular mode was unverified; corrected run unchanged; buffer and tracing ownership released/restored |
| Initial administrator signpost subscription | Apparent improvement was later downgraded because the active-window announcement arrived around expiry |
| Unprivileged/privileged signpost repeats, including original thirty-second and ninety-second variants | Repeatedly laggy, including a report of lag throughout |

The signpost subscriptions did receive events: 16,444 in the initially credited run, 9,082 WindowServer records in one ninety-second repeat, and 32,598 signposts in an original-command repeat. These counts established subscription activity, not a smoothing mechanism.

One before/during/after recording comparison showed 502 MHz / P1 throughout. Kernel tracing enabled during recording; Instruments retained ownership after Stop, and ownership returned to `tailspind` after exit. The owner missed that visual comparison, so it does not establish smoothness at unchanged clocks.

During the short approximately eight-second run, GPU clock briefly rose from 502 MHz to 563–802 MHz, then returned to 502–505 MHz while recording continued; that short run was rated smooth. This does not support a simple sustained-high-clock explanation. Owned recording caches, heartbeat and tracing helpers were removed, and Instruments was closed.

### D11-04 — Completed tiny-capture OFF → ON → OFF experiment

This was a real earlier local experiment, not merely a proposed future test.

- Temporary Dell-only ScreenCaptureKit app: **36×64**, one-second minimum frame interval, queue depth three, cursor excluded, no audio, image content discarded.
- Announced protocol: **10 seconds OFF → 90 seconds ON → 20 seconds OFF**.
- Execution recorded first complete frame at capture start and 95 complete frames before stopping; actual logged ON time was approximately **95 seconds**, not exactly ninety.
- No video was saved; temporary test files were removed.

The owner's direct response was:

> yes smooth during 90second window, laggy in 10 and 20s window

This supports a user-observed, reversible response to the helper's capture state and directly aligns with the repository's central workaround observation. It was not an optical frame-pacing measurement, a long-term reliability test, or proof that every other capture client was absent.

### D11-05 — DellSmooth installation, Spaces, and cursor inclusion

The custom DellSmooth app selected one Dell U3219Q and kept a 36×64 ScreenCaptureKit stream running at a one-second minimum interval, queue depth three, no audio, initially with the cursor excluded. It discarded image content and offered enable/pause, restart, and quit controls.

Installed-app capture authorization was separate from the temporary probe's authorization. Real frame delivery and menu OFF/ON control were verified. A later health check validated only the first complete frame, but **capture continued afterward**: that health check was not a first-frame-latch or zero-delivery implementation.

The original installation had no login startup. Display/session/wake restart handling was implemented, but sleep/wake/reconnect recovery was **not tested**.

During the missing-menu-bar episode, DellSmooth reported the Dell unavailable and was not capturing. SystemUIServer/Dock refresh attempts preceded identifying disagreement between saved and live Spaces state. Logout/login restored separate Spaces and the menu bar, and capture delivery was verified again. The owner reported less smoothness than when the Dell's menu bar/Dock were absent. Shared Spaces was tried again, then separate Spaces restored and verified; this changed desktop topology, not only menu-bar graphics.

The first cursor-inclusion trial was canceled. A later sixty-second cursor-included capture was run and cursor exclusion restored; the owner reported “better then worse.” DellSmooth 1.1 nevertheless installed with cursor inclusion enabled. Re-signing required capture permission renewal, after which real delivery was verified. Temporary comparison/build files were removed.

### D11-06 — Cursor-policy flag and quiet frame-delivery controls

An initial passive observation found 196 visible-pointer samples reporting framebuffer drawing. Its interpretation was corrected: the flag was a **global union across displays**, not proof about the Dell alone or a physical cursor plane.

The first controlled attempt did not start because its readiness dialog expired. A later experiment held Spaces fixed and toggled cursor inclusion twice on one stream. Hidden-pointer and transition samples were excluded:

| Settled visible-cursor condition | Reported global mode | Samples |
| --- | --- | --- |
| Capture off | Not framebuffer-drawn | 171 |
| Cursor excluded | Not framebuffer-drawn | 234 |
| Cursor included | Framebuffer-drawn | 243 |

This establishes a reversible reported cursor-policy change, not input latency, physical DCP-plane behavior, or the animation defect. DellSmooth was restored with verified delivery.

A subsequent same-stream quiet-delivery experiment held cursor inclusion and Spaces unchanged:

| Phase | Requested interval / approximate duration | Observed delivery |
| --- | --- | --- |
| NORMAL_A | One second / thirty seconds | 31 callbacks: 23 Complete, 8 Idle |
| QUIET | 3,600 seconds / sixty seconds | One transition Complete frame, then zero callbacks after settling |
| NORMAL_B | One second / thirty seconds | 32 callbacks: 1 Complete, 31 Idle |

The visible-cursor flag remained framebuffer-drawn during QUIET. **The owner's animation judgment was inconclusive.** A rare Calendar wrong-action complaint was clarified as predating the experiment.

Frame delivery could therefore pause while the reported cursor policy persisted. This does **not** demonstrate that animation smoothing latched after the first frame. DellSmooth was restored and the temporary test removed.

### D13-01 — Detachment-control investigation: blocked, not run

Static inspection suggested capture-related detachment controls; several earlier flag/dataflow interpretations were withdrawn. With DellSmooth paused, a proposed ninety-second experiment could not start: an initial read hit a reply-port guard, corrected ordinary/admin reads were rejected, and the original setting could not be saved. An alternative debug-setting route also rejected writes. Flags remained unchanged and temporary helpers were removed.

No detachment A/B occurred. Static code paths and rejected control requests do not establish the animation mechanism.

### D13-02 — Transparency and timing-only display-link comparisons

| Attempt | Owner-observed result / readback | Limitation or disposition |
| --- | --- | --- |
| Reduce Transparency, ninety-second retry | Animations smooth, cursor not; animations stayed smooth after restoration | Left OFF as requested; persistence prevented causal attribution |
| Enlarged pointer | Canceled | No size change applied |
| Refresh metadata query | Dell 16.668 ms; S85F 8.333 ms | Metadata, not measured on-screen FPS |
| Dell-only display link, no drawing/capture, sixty seconds | Animations improved; cursor did not; animation improvement persisted after stop | Later control lacked a fresh laggy-animation baseline |
| S85F timing control | Unchanged | Did not establish Dell specificity |
| Initialization only, thirty seconds | Cursor laggy; animations already smooth and unchanged | No fresh animation-lag baseline |
| Create link without starting, thirty seconds | Zero callbacks; owner reported both laggy | Did not prove creation caused deterioration |
| Start callbacks, thirty seconds | Animations smooth; cursor and scrolling still laggy; after stop/release, both reported smooth | Transient observations, not a durable replacement |

All temporary timing clients were stopped/deleted; DellSmooth remained paused. A subsequent marker-animation counter stayed near 23–25 updates/second with timing pulses, persistent callbacks, and capture. It was explicitly rejected as a proxy for perceived animation smoothness. DellSmooth was enabled during that later comparison.

### D13-03 — CLI replacement and last verified DellSmooth state

CLI development encountered failed socket/XPC attempts; early “working” statements were superseded by later failures. The eventual replacement used a per-user XPC LaunchAgent with `RunAtLoad=true`, so the original “no login startup” description no longer applied.

After the CLI rebuild/re-signing, resume/restart reported Screen Recording permission required; successful capture was not re-established. An initial quit allowed on-demand service reactivation; the final quit explicitly disabled the LaunchAgent. Disabled state was verified twice, with no helper process in the final listing.

The installed app, bundled Swift source, CLI, and LaunchAgent plist remained. Temporary CLI builds, isolated XPC probe service, analysis/disassembly files, and permission screenshots were removed. The documentation-time process query also found no running DellSmooth executable; it did not start or uninstall anything.

Recovered install commands show that the final CLI binary and app `Resources/main.swift` were updated, but the bundled `Contents/MacOS/DellSmooth` executable was not replaced by those commands. Retained source therefore does not prove the bundled executable matches it. The [new build packaging](experiments/dellsmooth/README.md) compiles one executable for both app and CLI; it does not reproduce or repair the historical installed state.

**The last verified DellSmooth state was stopped/disabled after a permission-blocked rebuild.** This was the custom helper, not evidence that the upstream or forked macos-animation-fix executable had been installed. Later observer-off trials still did not establish absence of every other capture client.

## December 14: native presentation, Calendar, and Safari

### D14-01 — Scoped display checks and valid Metal presentation probe

Scoped Dell link data showed four HBR2 lanes, lane lock/equalization/alignment, and zero symbol errors in the observation. An earlier unscoped HBR3 attribution was invalid. Mirroring, streaming, and PIP were off for the inspected Dell configuration; software brightness was unsupported. These observations do not establish that every independent capture client was inactive.

An early Metal test used a prohibited application activation policy and produced a black/non-presenting window with invalid presentation telemetry. Those measurements were rejected. A corrected accessory-policy window produced valid drawable-presentation data:

| Measurement | Result |
| --- | --- |
| Simple Metal presentation rate | Approximately 59.71 fps |
| Common presentation interval | Approximately 16.668 ms |
| Request-to-presentation median, three drawables | 55.4 ms |
| Request-to-presentation median, two drawables | 39.9 ms |

This demonstrates buffering/presentation behavior for that probe. It is neither an optical measurement nor a controlled artificial-GPU-load test of Calendar/Safari. Smooth simple rendering does not prove that native application animations are healthy.

An Animation Hitches trace reported an approximately 150 ms hitch for trace Display 1, but had a time-mapping problem and no useful adjacent call-stack coverage. It was retained only as limited evidence, not a causal attribution.

#### Source-level invalidations

Recovery of the [original source snapshots](experiments/archive/2026-12-10-14/README.md) identified additional interpretation limits:

- Final `dell-native-trace/cadence.swift` appends to `scales` but never to `samples`. Its callback count comes from `zip(samples, scales)`, so printed zero counts do **not** establish that CVDisplayLink callbacks were absent.
- The first rotation compile command printed “compiled” despite Swift errors because its pipeline lacked `pipefail`. A later rewrite compiled successfully; compilation alone does not establish a rotation change.
- Multiple AX/menu collectors failed compilation. AX tree depth is not compositor render-layer depth or GPU cost, even for a collector that runs.
- The dirty-rectangle SDK bridge attempts were invalid/unfinished. One generator assigned implementation text to `defs` but never appended it to the written source; missing implementations were not invented during recovery.

The archived Safari observer also retains the historical CPU-units defect corrected below. These source-level findings qualify the old measurements; no performance trial was repeated to publish them.

### D14-02 — Calendar popover observations

Checks found Reduce Motion off, no held modifiers relevant to slow animations, and no applicable animation-duration override in the inspected state.

Two instrumented Accessibility-triggered openings produced:

| Opening | Accessibility action duration | Action start to first detected image change |
| --- | --- | --- |
| First | 136 ms | 209 ms |
| Second | 315 ms | 391 ms |

The coordinated second opening then showed 14 consecutive approximately 60 Hz image updates. A delayed start and a choppy animation are different outcomes; these captures did not measure capture-off frame pacing on the panel.

Calendar emitted seven Auto Layout recoveries during the observed open/close sequence. The same child trailing edge was constrained both to its parent's trailing edge and to that edge minus eight points; each recovery broke the zero-margin constraint. Sampled paths included `NSPopover`, `EKEventViewController`, `EKUIGadgetContainer`, and Auto Layout.

This supports a real Calendar-specific layout defect. It does not establish that the defect causes every reported delay, or explain Safari by itself. Temporary Calendar diagnostic artifacts were removed.

### D14-03 — Manual Safari tear-out and reinsertion capture

A newly created Dell test window contained three uniquely marked blank tabs. The observer used:

- Dell-only ScreenCaptureKit capture at 128×228 BGRA, approximately 60 Hz, queue depth three; no cursor/audio recording and no saved image files;
- discarded pixel buffers after computing image-change counts/bounds;
- a listen-only mouse event tap recording event types, times, coordinates, and modifier flags, not keystrokes;
- approximately 30 Hz window-geometry queries, without window titles;
- 250 ms load samples, read-only GPU counters, and thermal state;
- a 22-second Safari stack sample at 10 ms requested interval, plus native `top` sampling.

The 20-second observer run recorded 103 mouse events, 857 frame records, 78 window changes, and 81 load samples, with no buffer overflow, missing frame timestamp, tap failure, or pixel-processing failure. Frame records included 522 Complete and 335 Idle statuses. Complete does not necessarily mean pixels changed; static/idle gaps were not counted as dropped animation frames.

Mouse-drag events were mostly about 16.7 ms apart, with an isolated approximately 47 ms gap. No Shift/Control/Option/Command modifier was recorded. Pauses before mouse-up can be the user holding still, not input stalls.

| Successful tear-out | Release to native window-registration event | Release to first observed visible normal-window geometry | Rendering-fence timeout after release |
| --- | --- | --- | --- |
| First | Approximately 480 ms | Approximately 636 ms | Approximately 294 ms |
| Second | Approximately 174 ms | Approximately 348 ms | Approximately 250 ms |

The geometry observer's 30 Hz cadence limits timestamp precision. The subsequent new-window growth lasted roughly 233 ms with mostly regular image updates. Large layer-999 drag-image windows were observed, but their dimensions alone do not establish rendering cost or a causal connection to the other display.

Safari stacks confirmed detachment/window-creation paths and later `_acceptTabDrop` / `_moveTabFromOtherWindow` reinsertion paths. `NSAnimation _runBlocking` mostly contained normal nested-run-loop waits, not proof of a hung UI thread. Some sampled paths waited for WindowServer/CoreAnimation transaction synchronization; aggregate samples are not a time-resolved attribution to either timeout.

WindowServer logged two rendering-fence timeouts corresponding to the successful tear-outs and a separate synchronization timeout around a focus transition. Safari also logged generic snapshot-generation failures. These are correlations from an instrumented run, not a confirmed cause of the owner's ordinary-use lag.

### D14-04 — Instrumentation overhead and CPU-unit correction

Window-query duration was approximately 2.633 ms median, 5.012 ms p95, and 45.454 ms maximum. Capture, window polling, and sampling therefore cannot be treated as free instrumentation.

The custom CPU helper incorrectly treated `proc_pid_rusage` user/system counters as nanoseconds. They are Mach absolute-time ticks. On this host the observed timebase was `numer=125`, `denom=3`:

`CPU percent of one core = delta_ticks * numer / denom / delta_wall_nanoseconds * 100`

The raw helper percentages were invalid. Applying that conversion in analysis gave:

| Corrected Safari CPU statistic | Result, percent of one core |
| --- | --- |
| Median | 7.04% |
| p95 | 44.96% |
| Maximum | 56.67% |
| Time-weighted mean across approximately 20 seconds | 13.95% |

Independent, coarser native `top` samples reached 39.3% for Safari and approximately 43.1–51.8% for WindowServer. These differently sampled values are not contradictory. Native `top`'s transient `stuck` state was not treated as proof of a hang.

During this capture, read-only GPU device-utilization samples had median 26%, p95 46%, and maximum 51%; thermal state stayed nominal. Those counters are not interchangeable with the hardware active-residency measurement below.

### D14-05 — Administrator-authorized WindowServer/GPU control

An unprivileged WindowServer sample was denied. With explicit owner approval and the native macOS authorization prompt, a separate 15-second WindowServer sample and GPU/thermal `powermetrics` capture completed successfully. This run did not use the temporary screen recorder, repeated window queries, or Safari sampler.

| Native GPU metric, 75 samples at 200 ms requested interval | Result |
| --- | --- |
| Hardware active residency, median / p95 / maximum | 10.30% / 16.82% / 22.75% |
| Hardware active frequency | 502 MHz throughout the sampled intervals |
| GPU power, median / p95 / maximum | 54 / 156 / 226 mW |
| Thermal pressure | Nominal throughout |

The WindowServer main thread was in its ordinary message-wait path for 409 of 478 samples. Normal framebuffer/kernel waits and worker-thread entry points were not counted as proof of a bottleneck. No rendering-fence timeout was found in the bounded native-log query.

**Critical limitation:** this interval was not verified to contain the same visibly laggy completed tab tear-out. It establishes neither that transient GPU/CPU stalls are impossible nor that the affected interaction was healthy.

### D14-06 — Controlled blank-tab drag without the temporary recorder/samplers

A separate three-tab blank test window was created on the Dell. Accessibility geometry identified the actual tab bounds; synthetic input stayed within the owned test interaction.

The first synthetic drag did not detach a tab and was not counted as a valid control. The revised attempt explicitly activated the test window, supplied mouse deltas, and confirmed event-posting access. Readback then verified one marked tab in a new window and the other two in the original window.

For that successful attempt:

- native window registration occurred approximately **159 ms after mouse-up**;
- no rendering-fence timeout or corresponding Safari snapshot error was found in the bounded query;
- there was **no physical-panel frame-pacing measurement** and no matched optical comparison against a capture-active run.

This was a successful functional tear-out with the temporary recorder/profilers absent. It does not prove that the animation was visually smooth, validate the repository's workaround, or establish globally inactive background capture. It was not a new capture-free reinsertion benchmark.

### D14-07 — Log-noise checks and cleanup

The `SILServer` indicator-not-found stream existed before and after the temporary capture:

| Interval | Errors / duration | Approximate rate |
| --- | --- | --- |
| Before | 7,236 / 30 seconds | 241/second |
| Capture | 6,068 / 21 seconds | 289/second |
| After | 4,888 / 20 seconds | 244/second |

Its volume alone did not identify a culprit. Periodic unresponsive-client pings, cursor-surface errors, invalid-window messages, and snapshot errors were likewise not treated as diagnoses. A log-analysis regex initially matched `Default` as if it contained an error severity; that classification was rejected and replaced by exact `Error`/`Fault` matching.

Cleanup closed only tabs whose URLs exactly matched the diagnostic markers. User-created or navigated tabs were not targeted. Final readback found zero marked tabs. The owned Safari/WindowServer observer sources, binaries, and capture directories were removed. Raw diagnostic buffers were released; no raw traces or screenshots are included in this repository.

## Forum research: external evidence, not local test results

| Source | Useful result | Applicability / limit |
| --- | --- | --- |
| [MacRumors: native animation stutter](https://forums.macrumors.com/threads/ui-lags-stuttering-animation.2485908/) | Reporter posted phone slow-motion comparisons of window/dialog/Quick Look animations with capture off/on. A posted Feedback Assistant screenshot says more than ten similar reports and a potential future fix. | Close symptom-family match, not proof on this M6. The Reddit repost and the original author's MacRumors follow-up are one report, not independent confirmations. An M4 Air participant could not reproduce. No shipped fix was established by that screenshot. |
| [BetterDisplay #5101](https://github.com/waydabber/BetterDisplay/issues/5101) | Mac mini M4 owner reported Stage Manager/HiDPI lag disappearing during recording and returning afterward. | Separate capture-sensitive report; no documented final fix or matched frame-time dataset. |
| [Karabiner #4498](https://github.com/pqrs-org/Karabiner-Elements/issues/4498), [official release notes](https://karabiner-elements.pqrs.org/docs/releasenotes/) | Multiple reporters linked accumulated disabled event taps to input/window lag. Release 16.2.0 explicitly fixed CGEventTap leaks. | The inspected local Core Service was 16.3.0. The specific old defect is lower priority; installation alone is not guilt or exoneration. |
| [MenuBarAgent state report](https://github.com/jizhi0v0/macos27-beta-issues/issues/22) | Repeatable responsiveness/WindowServer CPU improvement after restarting MenuBarAgent; reporter later marked it fixed in developer beta 6. | Historical regression, not proof of the same issue on 27.0.1. A healthy busy desktop can still consume substantial WindowServer CPU. |
| [MacUser: cross-monitor window stutter](https://www.macuser.de/threads/fenster-aller-art-ruckeln-beim-verschieben-auf-2-monitor.948055/) | Reporter resolved stutter by quitting Magnet. | Local utility was Rectangle 2.0.3, not Magnet. This supports an isolation candidate, not an attribution. |
| [BetterDisplay #5662](https://github.com/waydabber/BetterDisplay/issues/5662), [capture-path clarification](https://github.com/waydabber/BetterDisplay/issues/3531) | An old 4.3.5/macOS 27 beta case improved after quitting BetterDisplay. Maintainer distinguishes streaming/PIP capture from ordinary operation. | Local version was 5.4.1; earlier local BetterDisplay-off trial was rated the same. Do not blindly transfer the old result. |
| [Safari extension report](https://www.reddit.com/r/MacOS/comments/1okdrlr/safari_26_is_laggy/), [independent V2EX report](https://www.v2ex.com/t/1154889) | AdGuard and a userscript extension were implicated by their respective reporters; the V2EX user retained a smaller new-tab delay after disabling the extension. | Safari-specific evidence, not a shared Calendar explanation or a local extension A/B. |
| [Historical Safari ghost tabs](https://www.reddit.com/r/Safari/comments/xhqjgl/safari_16_dragging_out_tabs/), [V2EX corroboration](https://www.v2ex.com/t/894799) | Failed tear-out/reinsertion and duplicated/blank tabs on older Safari; some later 16.2 fix reports. | State corruption is not the same as modern animation cadence. A tab-layout workaround was withdrawn by the V2EX author. |
| [Rotated DisplayLink case](https://apple.stackexchange.com/questions/353736/full-screen-applications-on-90-degree-rotated-external-monitor-incredibly-laggy), [Firefox vsync issue](https://bugzilla.mozilla.org/show_bug.cgi?id=1759232) | Rotation trouble on a software-display dock; a maintainer-confirmed Firefox per-monitor timing problem. | Neither establishes a general native M6/Dell/Safari/Calendar bug. |
| [M5 Pro / XDR discussion](https://forums.macrumors.com/threads/studio-display-xdr-m5-pro-mbp-scrolling-stutter-at-120hz.2488232/) | Detailed author-reported high-refresh comparisons and mixed follow-up results. | Different hardware and refresh-rate population; not a demonstrated explanation for the 60 Hz Dell. |
| [OBS #8760](https://github.com/obsproject/obs-studio/issues/8760), [OBS #10636](https://github.com/obsproject/obs-studio/issues/10636) | Capture mode, scaling, and OS version can affect system/window responsiveness; some capture scenarios themselves cause lag. | Supports treating capture as a confounder, not assuming it always improves or always worsens performance. |
| [BetterDisplay cursor/log follow-up](https://github.com/waydabber/BetterDisplay/discussions/6068) | Indicator/cursor error messages persisted after the reporter's everyday lag resolved. | Exact-looking log messages can be non-diagnostic. That mirrored multi-user configuration is different from this one. |

Search coverage also included Apple Support/Developer forums, MacRumors, Reddit, Ask Different, V2EX, MacUser.de, MacGeneration, BetterTouchTool, WebKit, Mozilla, and other relevant issue trackers. Some Apple pages redirected or required verification; inaccessible originals and search snippets were not treated as verified fixes. The [Safari 27.2 release notes](https://developer.apple.com/documentation/safari-release-notes/safari-27_2-release-notes) did not document a specific fix for this native tear-out/popover combination.

Additional candidates reviewed, not locally reproduced:

- [Rectangle #963](https://github.com/rxhanson/Rectangle/issues/963): older Monterey/Rectangle 0.60 Accessibility move/resize delays, with improvement reported on 0.63 but uncertain attribution; not a current 2.0.3 diagnosis.
- BetterTouchTool's [hidden webview/snapping case](https://community.folivora.ai/t/window-snapping-moving-horrible-delay-problem/37344) had a maintainer-reproduced fix in 4.558. A [different periodic-stutter thread](https://community.folivora.ai/t/constant-ui-lag-stuttering-every-4-seconds-caused-by-btt-with-logs/46453) implicated Notch Bar for its original reporter; another participant's dock power-cycle result was a separate case.
- [AltTab #5861](https://github.com/lwouis/alt-tab-macos/issues/5861): preview-capture bursts and screenshot-service backlog led to capture-strategy changes. AltTab and BetterTouchTool were not found in the narrowly filtered local running-process inventory; this was not a complete installed-software audit.
- [Zed #66954](https://github.com/zed-industries/zed/issues/66954): an application-specific `CAMetalDisplayLink` target-time issue, not demonstrated in Safari or Calendar.
- [Older Safari 16 tab-drag discussion](https://forums.macrumors.com/threads/safari-16-breaks-tab-to-new-window-behavior.2359236/): ghost/duplicated-tab state failures, not interchangeable with frame-pacing reports.
- [Rotated-display fast-user-switching hang](https://forums.macrumors.com/threads/macos-27-2-1-multi-display-issues.2495087/#post-34977729): a different trigger and failure mode.
- [External-display/dock attribution](https://forums.macrumors.com/threads/ui-lag-stuttering-when-plugging-macbook-into-external-display.2433197/): the reporter later withdrew the dock-only explanation after seeing lag without it.

## Alignment with macos-animation-fix

The [upstream experimental table](README.md#experimental-observation) concerns capture changing native animation behavior. **The December 11 tiny-capture OFF → ON → OFF test directly aligns with that central observation.** Earlier statements that no tiny-capture comparison had been performed were incorrect. The full history supports a narrower conclusion than independently validating every row of the upstream table:

| Local experiment | Relation to the workaround | What it does not establish |
| --- | --- | --- |
| December 11 tiny Dell-only capture OFF → ON → OFF | Owner reported lag off, smooth on, lag off again | Optical frame pacing, long-term reliability, or the exact internal mechanism |
| December 11 same-stream quiet-delivery experiment | Delivery paused after settling while the reported cursor policy persisted | Smoothing persistence: the visual result was inconclusive, so no first-frame latch was demonstrated |
| December 11 buffer-fill GPU heartbeat | No observed improvement, directionally similar to the upstream artificial-load result | GPU clocks were not verified to rise; not a comprehensive rejection of power-management effects |
| Calendar/Safari observed using a Dell-only ScreenCaptureKit stream | A real capture-active native-UI observation | Whether an otherwise identical capture-off animation was worse |
| Corrected simple Metal probe and drawable-count comparison | Presentation cadence and buffering can be measured separately from application startup delay | A matched artificial-GPU-load-versus-capture comparison on the affected application |
| Controlled tear-out without the temporary observer/profilers | Confirms functional detachment; no corresponding render timeout in that bounded trial | Physical-panel smoothness, a matched off/on/off result, or absence of every background capture client |
| Low hardware GPU residency / nominal thermal control | No sustained GPU saturation in that particular interval | Correct power-state selection during an independently verified laggy interaction |

The earlier 36×64, one-second-interval, content-discarding helper closely resembled the repository's tiny 64×36, 1 FPS approach, but was independently implemented and explicitly targeted the Dell. The later 60 Hz, pixel-comparing observer was a different, heavier instrument. Main-display capture also differs from selecting the Dell: the S85F was the main display in this setup.

A live near-zero-delivery experiment was performed locally, but its visual outcome was inconclusive. The repository's zero-rate-at-start and created-but-not-started capture-stream controls were not established locally; the separate timing-only display-link creation test is not equivalent. The claimed first-frame latch remains unconfirmed here, and no particular WindowServer rendering mode was established.

## Interpretation and outstanding controls

**[INFERENCE]** A native-animation/frame-presentation problem, potentially affected by display configuration or capture state, remains a leading category. It is not a demonstrated particular WindowServer bug. Third-party window/input interaction and separate application-specific defects remain alternatives.

The initial landscape-only improvement claim was later retracted: lag also occurred in landscape. Matching both displays to 60 Hz did not resolve it either, weakening rotation-only and refresh-mismatch-only explanations. Conversely, the Dell-alone and tiny-capture OFF → ON → OFF observations support further investigation of display topology and capture-sensitive presentation behavior. Software activity counters did not identify where a deadline was missed.

The recent rendering-fence errors are not the leading causal proof: they were observed during an instrumented run, did not recur in the controlled tear-out, and were not mapped to the exact client or physical frame that missed a deadline.

Outstanding discriminating work is explicitly **not reported as completed**:

- Repeat the already-performed Dell-only capture OFF → ON → OFF comparison with the same Safari/Calendar action and independent phone/high-speed-camera observation, holding other variables fixed. The missing evidence is optical frame pacing and repeatability, not whether a subjective state-cycle test ever happened.
- Physical-panel frame pacing during the controlled recorder-absent Safari tear-out, and an equivalent reinsertion comparison.
- A verified inventory of active capture clients during a control; a running process or an open local listener is insufficient evidence either way.
- A read-only event-tap census and a narrowly scoped window-manager comparison before attributing an input-hook problem or restarting services.
- Matched optical orientation testing if needed; the earlier subjective landscape and 90°/270° tests must not be relabeled as unperformed.

The upstream application's code was not changed. Preparing this ledger and publishing the experimental sources did not install/enable the helper, change displays or VMs, terminate applications, or repeat performance experiments. Build-only and non-activating CLI verification are recorded separately in the experiment documentation. Earlier authorized interventions remain part of the history above.

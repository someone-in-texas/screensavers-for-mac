# Validation

## 1.1.0 local review — 2026-12-21

### Wallpaper

Run `make test-wallpaper` for the focused offline pass. All 167 checks
passed, including the four scene formats, source-frame reconstruction,
deterministic slowdown, invalid messages, stale sessions, desktop ownership
and cancellation on simulated sleep, Space, session and display changes.
The suite uses temporary preferences, a private notification channel and
a mock desktop. It never changes the real wallpaper. Inspect the start,
slowing, frozen and later PNGs in `build/smoke/wallpaper/`. Frozen and later
images must match byte for byte in wide, portrait and small views. The
collection smoke test captures all four panels with desktop actions disabled.

Additional local tests passed 320 comparisons across Diagonals presets,
long Dapple simulations, different Flourish ages and styles, and Paper Sky
camera blends. A two-display simulation passed 124 checks across 12 rounds,
including separate images, crossed and late replies, disconnection and
restoration after reconnection.

Manual testing on macOS 27.2.1 used one 3420 × 2214 Retina display with a
static HEIC desktop. Previewing all four savers and exporting a native-size
Paper Sky PNG left the desktop unchanged. The app’s controller applied
each wallpaper through AppKit and restored the original file, scaling,
clipping and fill color after each one. The test covered Freeze and both
slowdowns. The first trial exposed a delay before the new URL became
readable. The app now sends the full options and waits for readback before
reporting success.

A sandboxed test sender exercised the paired path on the same display
through a private channel. The controller ignored a session while off.
After opt-in it applied four successive scenes exactly once each, rotated
two files and restored the original desktop in one step. The test ended
with pairing off and no transition work pending.

The installed Paper Sky Options sheet showed 1.1.0 in System Settings.
A preview started a separate display-sized view with `isPreview == false`.
The fix checks for System Settings before granting or accepting a session.
Repeating Options and the full-screen preview with the app’s controller
and a mock desktop produced zero writes. Quit System Settings before
testing a real saver session.

### City Drift

The 196 focused vector and coverage checks include neighboring roads and
translucent water, nonintegral scales, capped resolution, partial rows,
out-of-order responses, a 20-second outage, resizing and HTTP 503 backoff.
They inspect edge pixels and layer positions through the first frame after
a replacement arrives. A delayed map must stay covered without a camera jump.

Six views drawn from isolated copies of existing London and San Francisco
cache entries covered 1×, 1.5× and 2× scales, portrait and 3840 × 2160 output.
All 7,200 frames stayed covered with distinct camera positions. A separate
28,800-frame simulation covered eight cities in both online styles, using
mock replies, delays and timeouts. No frame exposed a gap or exceeded the
camera speed limit. No map was downloaded. The offline coastal-water and
shipped harbor checks also passed.

### Release checks

`make release-check` passed with 2,598,179 offline checks, 27 public
installer fixtures, all thirteen native bundles, five aspect ratios, two
78-cycle Options passes, twelve collection previews, 455 AI helper checks
and the personal saver scaffold. `make test-soak` also passed 60 scene
switches and 60 Options ownership checks. `make security-check` passed
the local dependency, workflow and history scans.

Both packs passed DMG and ZIP checks, SHA-256 verification and disposable
install and update tests. The arm64 bundles are ad-hoc signed. The local
packages are unnotarized. Only the standard pack includes the wallpaper
guide. Both generated installer commands pin v1.1.0.

A separate local installation updated the five requested savers and the
collection app. All six matched the tested build and passed signature and
architecture checks. The other eight savers and the helper were unchanged.
The installed app opened the Paper Sky preview with pairing off.

### Before publication

- Quit System Settings, start a new supported session, and test ordinary
  dismissal and authenticated unlock. A slowdown can finish behind the lock
  screen. Check the panel status, the resulting still and Restore Previous.
- Test a display reconnect, sleep and wake, a Space change and user switching.
  Check cancellation, fresh opt-in and preservation of a newer desktop choice.
- Repeat on two physical monitors with different scales. Check that each
  wallpaper lands on the right display. Watch City Drift across boundaries,
  especially open water and the top corners, with a slow connection and on
  recovery.
- Run CI including CodeQL and the security jobs on the final revision.
  See [release checks](RELEASING.md) and the [wallpaper guide](WALLPAPER.md).

## 1.0.0 local review — 2026-10-23

`make build` and the complete `Scripts/test.sh` passed: 2,598,144 offline
checks with zero failures, all thirteen actual bundle configuration sheets,
five rendering aspect ratios, two 78-cycle Options lifecycle passes, all twelve
collection-app previews/Options sheets, 455 AI helper checks and the standalone
scaffold. All 27 installer fixtures and installation-document checks passed.
Diagonals ran the real Metal renderer locally; five independent visual-review
rounds are recorded under [art-reviews](art-reviews/diagonals-round-5.md).
`make security-check` passed dependency, workflow and committed-history secret
scans. CI/CodeQL and release artifact checks remain pending; no release/package
command, tag, push or publication was performed.

After those checks, the requested local installation updated the standard pack
and installed Commonplace/the helper for review. All thirteen installed savers
and both installed apps were verified as 1.0.0, arm64 and correctly signed;
every installed file matched its tested build product. Preferences and notebook
archives were retained. The installed collection app opened Diagonals Options
with the 1.0.0 footer. After restarting System Settings, the existing Years in
Bloom selection also opened and dismissed its 1.0.0 Options successfully.
No saver selection or appearance setting was changed during that verification.

Commonplace archive UI review used disposable notebook fixtures; the real helper
was not launched for account setup or generation. City Drift screenshots use
existing cached maps offline. The new single-surface vector rendering passes
fractional-motion tests at 1x, 1.5x and 2x, but the reported intermittent grid
artifact has not been reproduced on a physical mixed-Retina monitor setup.
Likewise, successful native Options checks do not establish that every macOS
remote-host failure is resolved. See [implementation and deferred scope](1.0_IMPLEMENTATION.md).

The follow-up review caught missing starter-map resources in Collection Shuffle.
The build now copies the same data and ODbL notices into that bundle; runtime
settings and scene behavior are unchanged. A new PreviewHost regression first
failed against the old bundle, then passed after rebuilding. It loads resources
from the built Shuffle bundle into the production City Drift/shuffle scenes,
using temporary preferences and disabled networking. All three cities render
nonempty street geometry in line mode and online fallback at 1x/2x; sampled PNGs
also show streets, city asterisks and attribution. Package verification now requires
these resources in Shuffle and the collection app as well as City Drift.
The full build/test suite passed again with the counts above, all 27 installer
fixtures and documentation checks passing. The corrected Shuffle bundle was then
reinstalled locally; its signature and every installed file match the tested build.
No release/package command, push or publication was run for this follow-up.

## 0.9.2 validation contract

Local `make release-check` passed end to end: 2,592,747 offline checks,
all eleven actual bundles, five rendering aspect ratios, both 66-cycle source-linked
Options passes, 440 helper checks and the standalone scaffold. All 26 installer
fixtures and installation-document consistency checks passed. Independent code review
found no remaining blockers after fixing field-editor routing and expanding recovery,
status and ownership coverage. Both packs passed exact-content, checksum, DMG/ZIP,
identity, version, architecture, signature and disposable installer/update checks.
No verification installed savers on the maintainer account. Pushed CI and CodeQL
must pass before tagging; the release workflow repeats security and package gates.

Run `make test-options` first. It compiles production sources without optimization,
uses isolated preferences and temporary archives, and exercises migration/recovery,
session actions, semantic control lookups, compact layouts, keyboard dismissal and
color panels. `build/focused/options-tests --broken-lookup` intentionally exits 1
with a saver/control diagnostic; CI checks that behavior before the full native job.
Suite progress is unbuffered, and crash reports are printed only on failed CI runs.

The final focused run passed 12,995 checks in 24.80 seconds locally, including
1,097 native Options behavioral checks. The initial smaller run took 18.73 seconds. For comparison, 0.9.1 CI run 39047045541 spent 26m53s in its full native
job. These are different hosts/workloads, not a compiler speed benchmark; the early
job provides settings feedback without waiting for eleven optimized saver builds.
The final release still rebuilds all bundles and verifies both packages without caches.

`Scripts/test.sh` includes a short deterministic resource soak. After building the
focused runner, `build/focused/options-tests --soak` runs 60 cycles (`make test-soak` builds it first). It records
per-variant warm envelopes for layers, painting bytes and queued work, checks reuse
and inactive-time behavior, and alternates scene ownership. Existing vector/loader
tests cover cancellation and callbacks after stop/new requests. Actual-bundle smoke
loads principal classes and checks start/stop and clipped/Retina geometry. The separate
source-linked PreviewHost exercises attached Options removal, Escape and both 66-cycle
host passes.
The 60-cycle run passed with 1,395 layers in each sampled Bloom variant,
5,743,872–8,028,160 cached painting bytes and zero queued jobs after preparation.
All 60 scene switches and 60 Options controllers/windows released their owners.
Preparation is drained at fixed simulated time before comparing envelopes because
its per-frame CPU time slice varies with machine load. Resource bounds are not GPU,
energy or whole-process-memory claims.

Compatibility and manual acceptance for this patch:

| Scenario | Environment / host | Evidence / status |
| --- | --- | --- |
| Options normal/compact, pending invalid seeds, Escape, Return, focus loops, color panel | Local AppKit tests, macOS 27.0.1 / Swift 6.4, Apple Silicon | Passed; automated, isolated preferences |
| Light City Drift and dark Bloom, longest map-style title, seed validation, native Escape/Return, Tab/Shift-Tab | Disposable native app using production panels and isolated preferences | Sampled visual/keyboard checks passed; OS keyboard-navigation policy retained |
| Visible-sheet resize while editing, retained control/editor identity | Synthetic usable heights in native AppKit | Automated; physical cross-display dragging remains untested |
| 1x/2x rendering and scale changes | Offline source-linked renderer tests | Passed locally; repeated in the release gate |
| Oversized/clipped viewports, bundle load and start/stop | PreviewHost actual bundles | Passed locally; repeated in the release gate |
| Sheet removal, attached Escape restoration, 66 cycles with native callbacks and fallback timer | Source-linked PreviewHost | Passed locally; repeated in the release gate |
| Full production build/package, CodeQL/security | macOS 15 runner; Xcode 16.4 was verified historically, current version comes from CI logs | Required before tagging; release repeats gates |
| VoiceOver speech, physical 1x/2x display move, System Settings keyboard behavior | Actual saver host | Untested; accepted patch limitation, no claim of hardware/VoiceOver certification |
| Minimum OS 14.6, clean-Mac install, account-dependent generation | Real hardware / account | Untested this patch; deployment target is not test evidence |
| Signing | Local and CI package verification | Ad-hoc signing; not notarized. Trusted distribution is out of scope; optional scaffolding retained |

Historical sections below describe their release's checks, not current bundle counts
or substitutes for the gates above.

## 0.9.1 release preparation

- `make release-check` passed. The follow-up test-harness correction passed
  **2,580,333 offline checks, zero failures**,
  including 657 native Options behavioral checks, all eleven actual bundles,
  five rendering aspect ratios, both 66-cycle Options lifecycle passes,
  440 helper checks, and standalone scaffold smoke.
- A CI test trap exposed a direct-child control lookup in the older fine-art
  tests after compact layouts moved controls into a scroll view. Recursive,
  guarded lookups now exercise both normal and forced compact geometry. Test
  startup initializes AppKit early and flushes suite progress for diagnostics.
- Options regressions exercise field-editor commits, invalid/overflow seeds,
  random fixed seeds, reset/revert/reopen baselines, explicit Bloom repeat opt-out,
  Commonplace's temporary preference bridge, support-report field limits, and
  compact-display scrolling with fixed action buttons. Tests use isolated
  preferences and archives; they do not change the user's clipboard.
- Bloom renderer tests compare actual classic and watercolor pixels across launch
  seeds, reseeding, cache invalidation, and restoration. Legacy settings retain
  fresh-launch behavior; repeatable compositions are explicitly enabled.
- Independent code review found no remaining blocking findings after improving
  compact-display layout and accessible seed feedback. Live native Options were
  visually checked for Bloom and compact Lattice, including the top/bottom scroll
  positions and fixed footer. Offscreen AppKit captures omitted native button
  glyphs, so they were not used for visual approval.
- All 24 installer integration tests and installation-document consistency checks
  passed. Mounted DMGs and extracted ZIPs passed exact pack-content, checksum,
  version, identity, architecture, signature, and disposable installer/update
  verification. No automated check installed savers on the maintainer account.
- Local dependency, workflow, and committed-history security checks passed.
  GitHub CI/CodeQL must pass on the pushed commit before tagging; the release
  workflow repeats security/build/package gates and verifies published routes.
- Local packages are ad-hoc signed, not notarized. Actual System Settings hosting,
  minimum-OS hardware, a clean-Mac install, and account-dependent AI generation
  remain separate manual acceptance checks.

## 0.9.0 release preparation

- `make release-check` passed after the botanical watercolor/weather and
  handwritten-desk refinements: **2,579,646 offline checks, zero failures**,
  all eleven actual bundles, five rendering aspect ratios, both 66-cycle native
  Options passes, 440 helper checks, and standalone scaffold smoke.
- All **24 installer integration tests** passed. Both documented curl pipelines
  retain `/dev/stdin` and version pinning. Coverage includes exact documented pack
  identities, rejection of mixed packs, updates preserving the other pack,
  checksum rejection, and rollback across both AI installation destinations.
- Mounted DMGs and extracted ZIPs contain exactly ten standard savers, or only
  Commonplace and Screensavers AI Helper in the AI pack. Both public installers
  installed and updated the actual signed bundles in shared disposable
  destinations. The bundled handwriting font and license were checked too.
  No installation test changed the maintainer's installed savers or applications.
- Local dependency, workflow and committed-history secret scans passed. GitHub
  CI and CodeQL remain mandatory before tagging, and the release workflow repeats
  the security/build/package gates before publishing. Published curl routes are
  verified afterward with `Scripts/check-installation.py --published-tag v0.9.0`.
- Local packages are ad-hoc signed, not notarized. Authentication, generated AI
  content, a clean-Mac install and minimum-OS hardware testing are separate manual
  checks. See [the final rendering review](WEATHER_AND_HANDWRITING.md) for actual
  images, critic scores, native timing measurements and remaining visual limits.

## 0.9 local development validation

- Full optimized arm64 build completed for all eleven saver bundles, PreviewHost
  and the separate helper. The offline logic suite passed **2,572,746 checks,
  zero failures**. Actual bundles loaded together, including native configuration
  sheets, and rendered at five aspect ratios. All 66 native Options open/Done/reopen
  cycles and 66 fallback-timer cycles passed, as did the standalone scaffold smoke.
  Both standard and AI packs passed DMG/ZIP validation: checksums, bundle identities,
  versions, arm64 architecture, signatures and each public installer's verification.
  Nothing was installed on the maintainer's account; these checks preceded the
  0.9 release preparation.
- Twenty standard/AI installer integration tests passed, including both real
  documented curl pipelines through `/dev/stdin`, checksum rejection, missing or
  unrelated helper bundles, and rollback across both user install locations.
  Tests use disposable fixtures, not the maintainer's installed savers.
- Helper mocks passed 440 checks; isolated signed-out protocol smoke passed 441
  checks with codex-cli 0.160.1. Temporary archives cover competing generation,
  five-day bootstrap, duplicate dates, clock rollback, 365 subsequent days,
  malformed content, preserved reset lineages, unavailable sources and licensing.
  Browser OAuth and authenticated content generation were not performed.
- Five genuine art-critic/revision cycles were completed for each new saver, with
  fresh renderer screenshots after changes. The fifth revisions repaired detached
  seed heads, renewal anchors, repeated plant forms, caption collisions, oversized
  notebook slips and ultrawide page proportions. See the detailed
  [review/change report](0.9_IMPLEMENTATION.md).
- Galleries cover all eighteen plant archetypes, seven botanical palettes,
  multiple seasons and cohorts, all six notebook themes, portrait, ultrawide,
  small previews and 2x cached notebook rasterization. Accelerated notebook runs
  sample archives of 5/30/180/365 days and more than two hours of logical playback.
  Fixtures reuse authored prose: this does not establish live AI writing quality.
- A native Years in Bloom preview rendered 1,403 frames: CPU update p50 0.120 ms,
  p95 0.461 ms, max 0.818 ms. These measurements cover one default composition,
  not every plant mix, GPU/energy cost or hours-long physical playback. Cached
  page construction and paper initialization have larger occasional costs.
- A native Commonplace preview rendered 1,401 frames: CPU update p50 0.054 ms,
  p95 0.099 ms, max 0.225 ms. Both new Options sheets were visually inspected and
  opened/closed manually. This short sample does not measure long-run page generation,
  GPU/energy use or authenticated AI content.
- Local security auditing passed dependencies, workflows and committed-history
  secret scanning. 0.9 CI/CodeQL has not run because this branch is not pushed.
  Future publication still requires CI/security and clean-Mac/account acceptance.

## 0.8.2 preparation

- `make release-check` passed: 2,549,288 offline checks, all nine actual bundles,
  54 native Options cycles plus 54 fallback-timer cycles, 48 helper checks and
  standalone-scaffold smoke. The mounted DMG and expanded ZIP passed checksums,
  version/identifier metadata, arm64 architecture and signature verification.
  Packages are ad-hoc signed, not notarized. Version-pinned release-page text was
  generated with `Scripts/release-notes.py`.
- `make security-check` passed dependency auditing, workflow analysis and the
  committed-history secret scan. Subsequently, authorized publication completed:
  CI 37549762905 and Release 37551044981 passed, including CodeQL/security and
  live post-publication installation verification. Tag v0.8.2 is published; the
  maintainer account was not used for automated installation.
- Three sequential `art_critic` rounds accepted City Drift and Voxel Cosmos
  without actionable visual findings. Actual renderer sequences cover all three
  bundled cities, Paper/Blueprint/Night, 1200×800, 800×1200, 280×180 and 2400×1000.
  City frames sample the opening at 0, 0.3, 0.6, 0.9, 1.2 and 2 seconds; attribution
  stays readable while complete geometry fades over the palette background.
- Cosmos reviews cover Earth, Jupiter, Saturn and inner/outer planets, all three
  fixed angles, pixel sizes 2/3/5, centered/upper-left framing, normal/maximum
  motion speed and hidden captions/orbit guides. Early 0.1-second samples and
  1/4/8/12-second frames show stable silhouettes and rings with rotating surfaces.
  The outer view remains distinct without its Sun. These are sampled-frame
  reviews, not continuous physical-display playback or an energy benchmark.
- Reproduce these offline galleries with PreviewHost `--opening-gallery`,
  `--variant 1` and `--variant 2`, each with its own `--output` directory. Use the
  built app executable so bundled maps are available. Temporary preference suites
  isolate the gallery from user settings; no map downloads occur.
- Regression coverage adds delayed cached-vector and cached-raster fades,
  same-instance restart, unchanged later city transitions, close-up buffer bounds,
  visible surface rotation with an invariant silhouette, pause/resume and the
  inner/outer central Sun distinction. Native Options cycling also removes each
  saver view with a sheet open, then reattaches and reopens it; stopping animation
  alone must leave the sheet attached. This exercises a stale-sheet failure path;
  the intermittent issue in System Settings itself remains a manual check.

## Public release installer

Run `python3 Tests/ReleaseInstallerTests.py` for offline installer integration checks
and `python3 Scripts/check-installation.py` for README/release-command consistency.
These run through `Scripts/test.sh` and `make release-check`. Tests use signed fixture
bundles, mock downloads and temporary installation directories; they never replace
the user's savers. Developer-tool access is disabled for installer subprocesses.
The documented curl pipeline is exercised through `/dev/stdin`, including release
version arguments. Package verification checks the actual ZIP using the installer
and asserts that no installer script is shipped inside the DMG or ZIP.

After authorized publication, run
`python3 Scripts/check-installation.py --published-tag v<VERSION>` from the matching
checkout to verify live URLs, README and release text, and run the curl command with
`--verify-only`. The release workflow performs this check on macOS after publication.
For the existing v0.8.1 release only, add `--installer-ref main` because its tag
predates the installer. Network checks are separate from the offline test suite.

The maintainer reported a successful installation on a second Mac using the
temporary gist's curl pipeline. This confirms that tested machine, not every
supported macOS version or managed-device policy. Future installer changes still
need a clean-Mac installation/update smoke test; keep signing status accurate.

## v0.7.2.1 preparation

- `Scripts/release-check.sh` passed end to end. Both 54-cycle native Options
  passes succeeded (native callbacks and fallback timer). The local arm64 DMG
  and ZIP passed checksums, metadata, thumbnails, architecture and signatures.
  Packages are ad-hoc signed and not notarized.
- Final offline tests passed: 2,549,250 checks, zero failures. All nine rebuilt
  bundles loaded and rendered. Fruit-border checks cover 75 cached subjects
  across five seeds and every composition; they caught and verified the fix for
  clipping of wider procedural fruit.
- The first GitHub build exposed a Swift 6.1 type-checking limit in the fruit
  image closure. Splitting its drawing stages into helpers preserved all 112
  local gallery PNGs byte for byte before restarting the unpublished release.

- Sequential `art_critic` rounds covered botanical silhouettes, connected growth,
  centering, vector chair edges, light/dark palettes, portrait framing and renewal.
  After user feedback exposed completed-root plateaus, the follow-up review used
  contiguous five-second frames across Research 60–115 seconds and Strawberry
  45–100 and 120–175 seconds. The critic approved ongoing growth and changing
  topology, including sparse handoffs. This was frame-sequence review, not live
  MP4 playback. Reproducible three-minute, 15 FPS exports are produced by
  `Scripts/render-print-motion.sh` without pre-roll or time compression.
- Reproduced the upper-right displacement in macOS System Settings. Temporary
  native-host tracing showed a 3420×2214 saver view clipped by a 1710×1107 parent.
  Fitting a local scene layer to the visible viewport corrected the preview; the
  vector chair appeared centered and sharp. Temporary tracing was then removed.
  The actual-bundle smoke test now reproduces oversized views under both ordinary
  and offset portrait parent bounds. Native development PreviewHost also covers
  windowed/full-screen transitions; the native System Settings check used its
  live preview, not a separately observed locked-screen session.
- Regression coverage includes preview-to-full-screen resizing, positive and
  negative host bounds origins, live rebuilds under an existing transform,
  reparenting, backing resolution, seeded silhouettes, visible eight-second
  growth on all three initially bare fruits, generation-specific geometry, paused
  scenes and bounded one-hour layers. Every five-second window through an hour
  must include growing ink: at least six Strawberry paths, and at least one
  Research path plus a second growing or fading path during deliberate handoffs.
  Research framing stays fixed while its geometry renews.
- The gallery covers seeds 42 and 91, 280×180 previews, 800×1400 portrait,
  3440×1440 ultrawide, light/dark palettes and states at 0, 8, 25, 55, 60, 300
  and 900 seconds. README/picker artwork is actual renderer output.
- Gallery CPU layer-update p95 was below 0.08 ms for both prints after
  initialization, including vector chair updates. These are local
  CPU measurements, not GPU, energy or display burn-in measurements.
- Wider slow foreground drift and renewed routes reduce stationary high-contrast
  content without changing palettes. These are not measured burn-in tests and do
  not guarantee protection; normal display sleep remains appropriate for long absences.
- These preparation checks were completed locally before tagging or publishing.


## v0.7.2 change validation

- `make release-check` passed: 1,320,324 offline checks, zero failures; all nine
  actual bundles loaded; 54 Options lifecycle cycles with native callbacks and
  another 54 with the fallback timer. The mounted DMG and expanded ZIP passed
  checksums, architecture, metadata, thumbnails, identifiers and signatures.
  Local packages are ad-hoc signed, not notarized.

- Five sequential `art_critic` review/implementation rounds were completed for
  **each** saver. Round one established the two print concepts. Round two removed
  overlapping maze boxes, repeated fruit contours and stair-step circuits. Round
  three varied architectural chambers and connected the root systems. Round four
  refined pigment, small-preview visibility, portrait scale and dark ink. Round
  five accepted the final light/dark prints, alternate seeds and sampled motion.
- The research chair was rebuilt against the supplied blue folding-chair reference:
  rounded tubular frame, inset bowed steel back, folded seat rim, splayed supports,
  hinges and braces. Original procedural geometry keeps its reduced matte treatment.
  The drawing consists of unequal open chambers and faint construction lines, with
  foot routes connecting the object to the plan. No room, text or camera tour.
- Strawberry uses exactly three unequal crimson pigment bodies, a shared root
  anatomy, staggered organic-to-angular transitions, occasional contacts and faint
  traveling signals. Pigment and paper are cached; curves and longer trace segments
  share one drawing rather than meeting at a horizontal boundary.
- Both original renderers remain intact behind a modifier-revealed checkbox.
  Live UI verification covered discovery, switching into the compact alternate
  panel, returning to the print, and re-hiding the checkbox on reopening Options.
  The main README and its gallery contain no mention or promotion of the alternate
  mode. Fine-art options, screenshots and picker thumbnails lead the release.
- Preference migration retains original palette, environment, text and seed keys.
  New fine-art preferences are namespaced. Missing mode keys select the new print,
  including on upgrade; existing custom legacy settings remain available if the
  alternate mode is enabled. Invalid individual legacy values fall back safely.
- Offline tests cover deterministic paths, all composition/blend/drawing bounds,
  exactly three forms, palette validity, day-long chair continuity, settings
  migration/persistence/reset, hidden-panel discovery and simplification, live
  renderer replacement, pause/resume and bounded one-hour layer trees. Existing
  cave/field tests continue to exercise the preserved renderers directly.
- Rendered galleries cover seeds 42, 91 and 807; ivory, charcoal, blueprint, sage and
  museum-night palettes; 280×180 previews, 800×1400 portrait and 3440×1440 ultrawide;
  and states at 0, 60, 300 and 900 seconds. Quarter-second samples from 57–62 seconds
  show quiet incremental motion without visible jumps. The six refreshed README
  images are actual renderer output; no synthetic marketing mockups are used.
- Final gallery CPU layer-update p95 was below 0.004 ms for Research and 0.012 ms
  for Strawberry after initialization; rare chair raster updates reached about
  0.56 ms. Native development previews measured Research p50/p95 0.077/0.141 ms
  over 2,512 frames and Strawberry 0.184/0.267 ms over 1,924 frames (the latter
  included live mode changes). Both retain the existing 30 FPS target.
- These are local CPU update measurements, not GPU/energy/scanout benchmarks.
  Geometry is deliberately bounded and curated, with slowly changing stroke
  reveals rather than unbounded maze growth. A physical hour-long soak, every
  supported Mac/macOS, and the actual System Settings saver host remain manual
  validation targets.


## v0.7.1 change validation

- `make release-check` passed: 192,830 offline checks, zero failures, all nine
  actual bundles loaded, 54 Options open/Done/reopen cycles with native callbacks
  and another 54 with the fallback timer. Expanded ZIP and mounted DMG passed
  checksum, architecture, metadata, thumbnail, unique-identifier and signature
  verification. Local packages are ad-hoc signed, not notarized.
- Five sequential art-critic review/response rounds and five lore-review rounds
  were completed for **each** new saver before release. Strawberry revisions
  refined field depth, organic leaf and fruit shapes, grounded foliage, restrained
  cable routes, instrument scale, and solid baskets beneath a warm pendant. Research
  revisions refined connected floors, chamber reveals, chair upholstery and contact
  shadows, archive depth, board mounting, and solitary-chair framing.
- Lore reviews kept references subordinate to the art: one seed-selected fruit
  triad, no deliberate triad or chair shrine in Pure Art, neutral experiment
  metadata, sparse original notices, and rare deep messages during visible panel
  visits. The longest field fragment exposed a four-pixel clipping issue; a
  measured font adjustment and exhaustive phrase-width checks cover it.
- Final renderer galleries cover seeds 42, 91 and 807, field and basement, all
  three research compositions, Pure Art and deep lore, alternative palettes,
  280×180 previews, 800×1400 portrait and 3440×1440 ultrawide frames. Thirty-second
  samples cover the eased transitions; deep-message samples extend to 2,590 seconds.
  README images are actual renderer output, not mockups.
- Procedural tests cover seeded worlds, connected cable and chamber graphs,
  perfect-maze generation and actual backtracking traversal, two-hour camera
  continuity at every pace, four-hour Pure Art filtering, text rarity/fit,
  contradictory notices, wind/weather bounds, paused time, settings migration,
  and bounded long-session layer trees.
- Both native Options sheets were visually inspected. Strawberry ran for 5,974
  native preview frames: CPU update p50 0.213 ms, p95 0.301 ms, maximum 3.720 ms.
  Research ran for 5,752 frames, including travel from the chair alcove toward the
  archive: p50 0.032 ms, p95 0.179 ms, maximum 0.326 ms. These are local CPU
  simulation/layer-publication measurements, not GPU, energy or physical scanout
  benchmarks. Hour-long physical playback and every supported Mac remain untested.
- The worlds intentionally use cached 2.5D illustration and continuous pan/zoom,
  with seeded variation inside authored compositions. They are not unbounded 3D
  environments. Source grounding and fiction boundaries are documented in
  [Art and lore](ART_AND_LORE.md).


## v0.7.0 change validation

- `make release-check` passed: 30,609 offline checks, zero failures, all seven
  actual bundles loaded, 42 Options open/Done/reopen cycles with native callbacks
  and another 42 with the fallback timer. Expanded ZIP and mounted DMG passed
  checksum, architecture, metadata, thumbnail, identifier, and signature checks.
  Local packages are ad-hoc signed, not notarized.

- Five sequential art-critic review/response rounds were completed for **each** new
  saver before release. Flourish revisions refined pacing, stem hierarchy, coherent
  leaf families, separated blossoms, fern and bell silhouettes, tightening tendrils,
  and ornament spacing. Lattice revisions refined glyph rarity, age/light hierarchy,
  distinct Drift headings and sustained vitality, and edge-to-edge integer scaling.
- Final galleries cover seeds 42, 91, and 807, mature and renewal states through
  340 seconds, small previews, portrait layouts, dense/sparse drawing styles, and
  matched zero/default/high glow. The four README images are actual native renderer
  output from seed 91: Midnight/Spiral and Porcelain/Ornamental for Flourish;
  Bioluminescent/Reef and Amber/Signal for Lattice.

- Flourish tests cover seeded growth, tapered geometry and polygon closure, bounded
  dense portrait growth in all styles, 30/60 Hz equivalence, spatial occupancy,
  palette roles, settings migration/round trips, and suspended-time exclusion.
- Lattice tests cover four deterministic long-running rules, cell/resource bounds,
  local recovery, event expiry, wrapped boundaries, prolonged Drift vitality,
  settings migration, and integer nearest-neighbor single-image presentation.
- Native Options for both new savers were visually inspected. Flourish ran for
  8,149 native preview frames; the first 6,000 CPU samples measured p50 0.311 ms,
  p95 0.595 ms, maximum 0.894 ms on the development Mac. These measurements cover
  simulation and layer publication, not GPU cost, power use, or physical scanout.
  Lattice's 5,789-frame native run measured p50 0.040 ms, p95 7.966 ms, maximum
  11.056 ms, including its independently timed cellular bitmap updates.


## v0.6.0 change validation

- `make release-check` passed: 18,366 offline checks, zero failures, all five actual
  bundles loaded, 30 Options open/Done/reopen cycles with native callbacks and
  another 30 with the fallback timer. The mounted DMG and expanded ZIP passed
  checksum, architecture, metadata, thumbnail, unique-identifier, and signature
  verification. Builds are ad-hoc signed, not notarized.

- Dapple deterministic coverage includes seeded generation and pixels, palette roles,
  settings migration/bounds/round-trip, daily restart behavior, 30/60 Hz equivalence,
  ten-minute dense portrait runs in every motion mode, unequal-mass contact separation
  and energy, terrain continuity/derivatives, material differences, cached textures,
  bounded layers, toggles, and suspended-time exclusion.
- Five sequential art-critic rounds refined long queues into temporary neighborhoods,
  separated rotating grain from stationary light/shadows, fixed texture scale,
  decoupled colors from lanes, and softened ceramic edges. Final evidence covers
  two- and five-minute poses across seeds 17, 42, 91, and 807, small (280×180), portrait,
  sparse/full populations, and four materials at an identical pose. Hero screenshots
  come from the actual renderer, with Meadow/Paper/Hills and Night Garden/Ink/Zen.
- A 200-second native Retina preview produced 5,983 frames: CPU update p50 0.244 ms,
  p95 0.465 ms, maximum 0.692 ms. The native Dapple options sheet was visually checked.
  Final paired-renderer measurements at 1920×1080, 2560×1440, and 5120×2880 stayed
  below 0.083 ms CPU p95 per pair after initialization; portrait was below 0.046 ms.
  These timings measure CPU simulation/layer publication, not GPU cost, energy,
  physical scanout, or performance on every supported Mac/macOS release.
- City Drift’s featured image is a native capture of online San Francisco vector
  data, with water, parks, street labels, points of interest, and OSM attribution.
  No downloaded tile archive is included in the repository or release.


## v0.5.0 change validation

- `Scripts/release-check.sh` passed locally: 15,449 checks, zero failures, both
  native preview lifecycle runs, and verified arm64 DMG/ZIP packages with all four
  savers. Packages are ad-hoc signed, not notarized.

- Offline regressions cover v0.4 preference migration, all five Cosmos placement
  anchors, stable fixed-subject pixels over successive frames, and immutability
  of retained images while an orbiting moon advances.
- Paper Sky checks seeded reproducibility, launch variation, three distinct camera
  projections, continuous camera blending, paused flight, stop/restart behavior,
  arriving/departing companions, a bounded layer tree, live switches and resizing.
  The polish pass also samples 1,500 animation ticks across camera changes to check
  fixed cloud silhouettes and continuous visible positions, plus slow solar motion
  and its pause behavior. Three art-critic iterations covered full-size, portrait,
  small previews and sampled transition poses.
- Smoke images cover all four savers at five aspect ratios, every Paper Sky
  camera/palette combination, both Paper Sky camera transition midpoints, every
  Cosmos composition, and existing map/planet
  variants. All four actual bundles load and expose native options sheets.
- The options lifecycle exercises 24 open/Done/reopen cycles, both with native
  callbacks and with the forced standalone preview timer. Paper Sky's native
  options sheet and Retina live preview were also visually inspected.
- A 53-second local polished Paper Sky run crossed all three camera styles: 3,338
  frames, CPU render p50 0.93 ms, p95 1.94 ms, maximum 2.27 ms. Its live Retina
  preview was also visually inspected. A 22-second Cosmos run
  crossed a system view and off-center Earth closeup: 694 frames, p50 1.33 ms,
  p95 2.25 ms, maximum 14.40 ms. These are local CPU observations, not GPU,
  energy or physical display scanout measurements. Actual ScreenSaver-host
  behavior and older macOS versions remain release-test targets.
- README images and picker thumbnails come from the native procedural renderer.
  The release gate rebuilds, runs offline and native-preview checks, and verifies the
  four bundles, signatures, metadata and checksums in expanded ZIP and mounted DMG.

## v0.4.0 change validation

- 15,418 deterministic offline checks cover the existing renderers plus Cosmos
  settings/migration, all-planet tour coverage, bounded aspect-preserving buffers,
  stopped/paused/restarted motion, fixed subjects, captions and transition cleanup.
- Vector regressions check background publication of complete paths/details/labels,
  backing-scale correctness, speed-only changes, rejection of stopped/replaced work,
  preserved complete geometry during incomplete downloads, and fresh city selection
  even when a recently viewed city is the only complete cached destination.
- Offline smoke frames cover all three savers at five aspect ratios, every Cosmos
  subject, all four camera/background options and pixel/glow extremes. Native bundles
  load independently. Eighteen real options open/Done/reopen cycles pass, including
  a bounded wait for animation frames. Both native callbacks and a forced
  standalone preview timer are exercised to cover older macOS preview hosts.
- Visually inspected full system, individual planets, portrait backgrounds, camera
  angles and small previews. The native Cosmos options sheet was also inspected.
  Small previews reserve space for captions; high-angle system views fit their
  wider vertical footprint. README images are actual renderer output.
- A 22-second native Cosmos review traversed a system view, dissolve and Earth
  closeup: 692 frames, render p50 1.89 ms / p95 2.21 ms / maximum 16.13 ms. A cached
  London review with all map details enabled produced 745 frames in approximately
  12 seconds: p50 0.021 ms / p95 0.027 ms, with an 86 ms startup/update maximum.
  These are short local M5 CPU-side observations, not GPU/energy benchmarks or a
  guarantee of every display's frame pacing. No live map downloads were needed.
- All three arm64 saver bundles are included in the DMG and ZIP, with verified
  checksums, metadata, thumbnails and ad-hoc signatures. System Settings' actual
  saver host and older macOS versions still require manual release testing.


## v0.3.0 change validation

- 15,387 deterministic offline checks pass. New MVT coverage includes feature
  categories, extent scaling, signed buffered coordinates, closed rings, malformed
  commands, overflowing/truncated protobufs, unsupported versions and byte limits.
- All 16 combinations of online detail switches are checked using synthetic MVTs.
  Mocked HTTP verifies MVT URLs/User-Agent, fresh-cache zero-request reopening, ETag
  revalidation/304 reuse, cancellation and late-response rejection. The shared loader
  retains the existing concurrency, failure, backoff and request-budget tests.
- Vector cache selection accepts complete cities, rejects corrupt/mandatory-stale
  records and discards cancelled scans. Defaults migrate to online while preserving
  appearance; explicitly selecting offline remains persistent.
- Scene tests verify the bundled first frame, bounded Retina viewport, native-resolution
  overlays, stable initial network coverage, continued fallback motion during loading,
  city changes and switching back to offline without further requests.
- A visible live London preview loaded and rendered OSM Shortbread vectors. Only its
  displayed viewport was requested. A follow-up details review used the same location;
  water, parks, street labels and POIs were visually inspected in the native layer capture.
- The resulting London map also reopened successfully in a visible preview with
  networking disabled, using its on-disk vector cache.
- The live review caught incomplete reusable startup coverage caused by early camera
  movement. Initial online coverage now stays fixed until complete while the fallback
  keeps moving; the complete online view then crossfades into place.
- With all detail switches enabled, the local M5 preview sampled approximately **0.4%
  CPU and 222 MiB RSS** at 1200×742 logical points after loading. This is a short spot
  sample, not a multi-hour energy benchmark. CI/smoke tests never contact public tiles.

## v0.2.0 change validation

- 15,247 offline checks pass, including older-settings decoding and all 16 combinations
  of street-label/water/park/point-of-interest toggles for each bundled city.
- Empty-cache default startup is checked after pre-start layout, at small preview,
  Retina fullscreen and portrait sizes, plus same-instance stop/restart. Every first
  frame has five solid vector road layers; mocked transport confirms zero requests
  across startup and multiple city transitions.
- A deliberately slow mocked transport proves individual initial tiles stay hidden
  until the viewport is complete. Expanding the preview to 2560×1440 logical points
  at 2× retains a whole outgoing cover while the larger map is incomplete.
- Native PreviewHost completes 12 open/Done/reopen configuration cycles across both
  savers, asserting stable window identity during repeated property reads and full
  sheet detachment/hiding on Done. This exercises the real AppKit modal lifecycle.
- Actual offline layer PNGs for all three cities, minimal Paper/Blueprint maps and
  optional details were inspected. README map screenshots were updated from those
  renders. Detail geometry is batched into three layers; labels are bounded at 350.
- Native UI automation could not connect to System Settings on this machine.
  These checks do not prove the intermittent host-specific Options failure is gone.
- Legacy PNG/TIFF thumbnails are generated and verified in both release bundles.
  Apple confirms current System Settings has no supported custom-thumbnail API;
  the blue swirl may remain despite valid resources (README links Apple’s response).

## v0.1.2 change validation

- Uniform map fixtures exposed a persistent grid in the actual layer renderer.
  Opaque, non-antialiased tile edges pass pixel-uniformity checks in all six palettes
  at 1×, 1.5× and 2× display scales during fractional-pixel camera movement.
- Filled-glyph tests cover Blueprint, Night and Terminal. A gradient with an
  antialiased diagonal is pixel-identical when tinted whole or as four separate tiles.
- Startup cache selection rejects missing, corrupt and must-revalidate stale data;
  complete cached cities appear without network requests. Crossfade tests verify
  outgoing-scene retention/release and fallback when a destination stays unavailable.
- All three bundled street datasets decode and render offline in PreviewHost;
  packaging verifies that the editable data, attribution and ODbL license are present.
- Real cached Dhaka tiles were used for local before/after palette review without
  requesting additional raster tiles. Automated tests use synthetic tiles only.

## v0.1.1 change validation

- Offline regression coverage includes one-time preference migration, zero-speed
  preservation, continuous movement through turns, all travel directions, twelve
  simulated minutes of city changes, delayed animation callbacks, and fixed-city previews.
- The actual layer renderer is exercised at 2× backing scale with a 2560 × 1440
  logical viewport, verifying native 256-pixel tiles, a 3840-pixel overlay, bounded
  layer counts, completed tile fades and backing-scale changes.
- Mocked networking checks that city changes cancel old tasks, reject late responses,
  renew the request budget, retain server backoff and retrieve revisited tiles from cache.
- Manual native PreviewHost review confirms crisp map details and attribution in a
  full-screen Retina preview. This is separate from macOS's own screen saver host;
  the System Settings activation limitation below remains applicable.

## Local release candidate

Validated on an Apple M5 Mac running macOS 27.0, using Apple's Swift 6.4 Command
Line Tools and macOS SDK. The deployment target is macOS 14.6. Full Xcode is not
installed locally; GitHub Actions passed the full build, tests and package checks
with Xcode 16.4 on its macOS 15 Apple Silicon runner. A deployment target is not a claim of hands-on testing on
every intervening OS release.

- Both optimized arm64 executables are Mach-O bundles with valid, distinct Info.plist
  metadata and ad-hoc signatures. The preview is a native macOS executable.
- Deterministic tests cover settings persistence/isolation/corruption; clock IANA zones,
  spring and autumn DST, fractional hand angles; projection; monotonic motion; Mercator
  wrapping and viewport bounds; recent-city avoidance; HTTP freshness/validators,
  corrupt cache records, offline fallback, two-request concurrency, cancellation,
  rate limiting, and the 256-request city-visit cap. No test requests reach OSM.
- Smoke rendering covers 16:10, 16:9, ultrawide and small 280 × 180 preview sizes,
  both reference drawing and live layer rendering, plus all six map palettes.
- The actual saver principal classes load dynamically and provide configuration sheets.
  PreviewHost launches, switches scenes, opens a configuration sheet and terminates.
- Manual PreviewHost review includes the clock floor, live Paris tiles, Paper and
  Blueprint, permanent attribution, native color panel changes and Reset to Defaults.
  README screenshots were saved from the live preview, not fabricated mockups.
- Install, uninstall and reinstall scripts were exercised for the current user.
  Both bundles install for the current user and appear under System Settings → Wallpaper
  → Screen Saver → Other → Show All. System Settings selection/full-screen activation
  on this OS preview could not be confirmed through automation; the standalone preview
  and actual-bundle loading checks pass. No system security setting was relaxed.
- A clean local git checkout also passed the complete build/test/package verification.
- Package verification checks SHA-256 hashes, mounts the DMG read-only, extracts the ZIP,
  and validates both bundles' metadata, architecture, Mach-O type and code signatures.

## Performance observations

The v0.1.2 offline Boston starter-map preview showed about **0.3% CPU** and
**174 MiB RSS** at 1200 × 742 logical points on the local M5. This is a spot sample.
The native UI inspection connection was unavailable for this update; palette and
starter-map visual review used the actual offline layer-rendered PNGs.


The v0.1.0 1200 × 742 live preview on the local M5 showed approximately **0.3% CPU for City
Drift** after loading and **1.6% for World Clock Room**, using `ps` samples. These are
spot observations, not a standardized benchmark or a guarantee for all monitors.
The initial CPU-redrawn map used around 28%; both released renderers move cached layers.
Resident memory in these preview samples was roughly 150–200 MiB. Tile image payloads,
in-memory tiles, viewport dimensions, concurrent requests and per-city requests are
bounded. Disk cache pruning preserves fresh/seven-day records, so its 192 MiB target
is intentionally soft. GPU energy and multi-hour thermal behavior are not benchmarked.

## Release limitations

- Apple Silicon only in the distributed artifacts; Intel/universal builds are not validated.
- Ad-hoc signed, not notarized. No valid Developer ID identity or repository signing
  secrets were available. The optional credentialed workflow is prepared but cannot
  be end-to-end notarization-tested without those credentials.
- Traditional map mode uses OpenStreetMap, a best-effort public service. Empty tile
  caches need connectivity for detailed imagery; the optional three-city line mode is offline; the default online vector mode uses bundled fallback;
  failures remain quiet and retry on a later city visit rather than repeatedly nagging
  or polling. Each saver instance chooses its own city on multi-display systems.
- The minimum supported OS has not been manually exercised on local hardware.
  CI and downloadable artifacts should be reviewed alongside these notes.

## 0.8 agent and helper checks

`Scripts/test.sh` also runs the offline AI helper tests and compiles/smoke-tests a
personal scaffold in a temporary directory. `Scripts/test-ai-helper.sh --protocol-smoke`
checks a separately installed Codex CLI without credentials or model requests.
See [AI helper](AI_HELPER.md) for the account-dependent manual acceptance checklist.
City Drift regressions cover the hidden cache-selection/composition interval,
recent warm-cache startup, actual source-based asterisks and persisted Water choices.

Local 0.8 preparation also exercised the real helper with Codex CLI 0.160.0:
browser ChatGPT sign-in, one authenticated sample generation, and signed-in
persistence after quitting/reopening, sign-out, and signed-out persistence. These checks use the helper's isolated
profile; the regular developer Codex profile is not used. Offline/expired-account
and quota outcomes remain deterministic mock coverage rather than claims of live
account-limit testing.

The maintainer-only coastal-water extractor has a separate offline check:
`uv run --python 3.12 --no-project --with-requirements Scripts/security/requirements.txt python Tests/CoastalWaterTests.py`. It tests shore
direction, island holes, incomplete-source rejection, and shipped Boston/Tokyo
water-versus-land sample locations. Shapely is not required to build or run savers.

# Changelog

## 1.1.0

- Add optional wallpaper support for **Diagonals, Dapple, Flourish and Paper Sky** in the standard pack. Other screen savers may gain support in a future release.
- Open **Screensavers for Mac → Wallpaper…** to preview a transition, save a PNG or set the artwork on one display. Choose an instant freeze or a short slowdown to a static wallpaper.
- Automatic pairing is **off by default**. Quit System Settings and turn on pairing in the app to follow new sessions on each display. Choose **Restore Previous** before quitting the app to recover earlier desktop images and their display options. Quitting ends pairing.
- Reduce faint grid lines where City Drift’s online vector tiles meet, including on scaled external displays. Keep map edges filled as new rows and columns arrive in both online map styles.

## 1.0.1

- Avoid duplicate preview rendering when macOS supplies animation frames. Resume smoothly when host callbacks stop and ignore late redraws after stopping.
- Reduce repeated work in single-saver Shuffle sessions and release the previous drawing buffer when removing a selection.
- Update the optional map tools and CI dependencies, including uv 0.13.14 for CVE-2026-119327 and GHSA-vjvj-3m3f-fgmm. These tools ship separately from the native apps and savers.

## 1.0.0

- Add Diagonals: procedural Metal artwork, curated compositions, native live Options, custom palettes and portable presets.
- Add Collection Shuffle with a multi-select saver list and independent saved options.
- Bundle City Drift starter maps and licensing notices in Collection Shuffle for offline streets and online fallback.
- Add Screensavers for Mac.app for native browsing, full-screen previews and dependable direct access to Options.
- Flatten complete online City Drift geometry into bounded surfaces to avoid implicit raster-cache tile seams; retain native labels and viewport-only requests.
- Recover native preview animation when hosts stop requesting frames; cancel scene work and detach Options when removed.
- Add Commonplace notebook inventory, additive text-backup import, complete text export and reversible atomic restore. Damaged notebooks block new generation until addressed.
- Include the collection app in transactional installation, with rollback across saver and application destinations.
- Refresh City Drift and new-saver screenshots; add five independent Diagonals art reviews.

## 0.9.2

- Recover damaged settings field by field, retaining unrelated choices and existing migration behavior.
- Make Escape restore opening settings and close Options; disable Revert Changes when no saved setting has changed.
- Preserve pending edits during Options display resizing and keep validation focus reachable in compact sheets.
- Share session rules and seed validation, with typed bindings in Bloom and Commonplace.
- Clarify City Drift bundled fallback and Commonplace starter versus saved notebook status.
- Report installed, upgraded, reinstalled, or replaced bundle versions after successful standard and AI installer transactions.
- Add an early settings/Options CI gate and deterministic resource soak coverage; refresh architecture and compatibility evidence.

## 0.9.1

- Show readable values for every Options slider and explain less familiar controls.
- Add Revert Changes to restore the settings from when Options opened, including after restoring defaults.
- Add optional repeatable compositions to Years in Bloom and new-seed controls with visible validation across seeded savers.
- Keep Options actions visible on smaller displays by scrolling the settings when needed.
- Show the loaded version and add Copy Support Info with only saver, version, macOS and display details.
- Clarify Bloom pace, settings behavior, and the collection's privacy and power documentation.

## 0.9.0

- Add Years in Bloom, an offline illustrated garden with eighteen plant archetypes, seasons and weather.
- Add Commonplace, a local notebook of original fictional writing and credited archival material, in a separate AI pack.
- Add explicit ChatGPT helper setup for Commonplace, validated five-day bootstrap and daily notebook generation.
- Separate the ten-saver standard collection from Commonplace and its helper, with independent verified curl installers and explicit pack contents.
- Render plants with seeded watercolor pigment, paper interaction, broken pencil details, tapered branches, and less regular groupings. Add broad moving seasonal washes and rain that follows its stroke direction.
- Give Commonplace a slowly panning desk, independent opaque page transitions, and bundled OFL Kalam handwriting with stable spacing and fitted note cards.
- Add preview build/run shortcuts and reproducible art-review galleries. Preserve existing preferences, procedural growth, and pause/resume behavior.

## 0.8.2

- Fade City Drift's first complete map gently over its palette background at
  startup, with readable attribution and unchanged later city transitions.
- Refine Voxel Cosmos close-up planets with slightly finer voxels and slow surface
  rotation. Keep the outer-planets center sun-free, with cool dashed orbit guides
  and a distant dust belt; retain the Sun in inner-planets and solar-system views.
- Dismiss an old saver's Options sheet when its view leaves the host window, so
  switching savers cannot leave that sheet attached to the host.
- Recommend a curl installer that verifies published release ZIPs and installs or
  updates savers for the current user without developer tools. Preserve settings
  and cached maps, and restore previous bundles if replacement fails.
- Keep README and release-page commands synchronized with shared generation,
  offline installer tests, package checks and live post-publication verification.

## 0.8.1

- Add a security policy and private vulnerability reporting, plus required
  pre-release Swift/Python CodeQL analysis, dependency auditing, secret scanning
  and GitHub Actions security checks. Findings or scanner failures block release
  publication; no Dependabot automation is enabled.
- Pin workflow Actions to commit hashes, keep release-write permissions out of
  build jobs, and publish only after security checks and package verification.
  Create temporary signing credentials with private permissions from the outset
  and clean up certificate files on failure.
- Lock and audit the optional map-maintenance Python dependencies. Keep all nine
  screen savers, map assets, settings and the optional AI helper behavior unchanged.

## 0.8.0

- Start City Drift directly on a complete cached viewport when available, including
  recently visited cities, without briefly showing an offline city. Hold the palette
  background while disk reads and vector composition finish; cold caches still fall
  back to bundled maps. Later visits continue exploring the full city catalog.
- Enable Water by default while preserving saved choices. Refresh Paris, Boston and
  Tokyo with minor roads matching the online renderer's classes and filled coastal
  water that preserves islands and land. Mark only bundled
  offline-map city labels with an asterisk; online/cached versions remain unmarked.
- Add repository agent instructions, portable creation/validation skills and a tested
  standalone personal-saver scaffold with its own native preview and build script.
  Personal projects do not need to join the collection or be contributed upstream.
- Add an optional, isolated AI helper using Codex's managed Continue with ChatGPT
  flow, cancellation/sign-out and explicit sample-content testing. Ship it separately
  under Optional; no existing saver launches it or requires an account or Codex.
- Keep all nine existing savers; no new saver in this release. Expand offline startup,
  helper protocol and generated-project coverage.

## 0.7.2.1

- Keep Strawberry Fields Forever and Good Research Takes Time centered across
  startup, preview resizing, display changes and live settings rebuilds.
- Fit the visible macOS host viewport when it supplies an oversized Retina view,
  preventing the drawing from moving into the upper-right corner or enlarging.
- Center Research on the complete drawing and render its chair as native vectors.
  Keep fine ink and strawberry subjects at display resolution, with breathing room
  and gentle drift without animated zoom.
- Generate distinct strawberry silhouettes, leafy crowns and scattered dark seeds
  for each edition, inspired by botanical block prints. Grow longer roots into
  circuit traces, small terminals and traveling signals. All three fruits start
  with bare roots; connected branches independently fade and grow new geometry
  throughout long sessions.
- Grow the chair’s maze through connected chambers, branching turns and returning
  routes. Renew its architecture in staggered cycles, keeping growth and fading
  active beyond the opening minute while retaining a quiet composition.

## 0.7.2

- Recast **Good Research Takes Time** as a sparse moving drawing: a matte blue
  folding chair, unfinished architectural routes, five quiet palettes, and patient
  changes of orientation.
- Recast **Strawberry Fields Forever** as three crimson pigment forms with fine
  roots that gradually acquire circuit geometry, subtle print textures, six
  palettes, and restrained growth, breathing and signals.
- Add focused fine-art options, seeded compositions, updated gallery images and
  picker thumbnails. Preserve the original scenes and saved preferences in an
  optional hidden Lore Mode; new and upgraded installations begin with fine art.
- Cache paper and pigment, keep animation geometry bounded, and expand offline
  coverage for migration, live mode changes, aspect ratios and long sessions.

## 0.7.1

- Add **Strawberry Fields Forever**, an offline moonlit field above a fictional
  laboratory, with organic roots becoming cables, soft wind and hype weather,
  slow continuous descents, seven palettes, and seeded procedural worlds.
- Add **Good Research Takes Time**, an offline research cave with connected
  chambers, lamplit desks, dignified chairs, original mazes and a deliberately
  patient, backtracking agent. Six palettes and repeatable seeds.
- Provide Pure Art and optional deeper lore modes for both, with rare local
  fictional messages and no live social-media or AI dependency.
- Integrate both into native Options, PreviewHost, install/uninstall, screenshots,
  and nine-bundle DMG/ZIP packaging. Preserve existing saver preferences.

## 0.7.0

- Add **Flourish**, progressive procedural botanical ink with tapered stems,
  space-aware branching, distinct leaf and blossom families, and gentle renewal.
  Five growth styles, eight palettes, three pen characters, paper backgrounds,
  wash, breeze, and fresh/daily/fixed seeds.
- Add **Lattice**, a luminous pixel ecosystem with four cellular rule families,
  resource and age dynamics, localized events and recovery, eight palettes,
  integer-scaled pixel cores, adjustable glow, trails, and deterministic seeds.
- Integrate both savers into native options, previews, installation, and verified
  seven-bundle DMG/ZIP releases. Existing preferences remain compatible.
- Arrange the README gallery from City Drift and World Clock Room through the
  newer additions, keeping new savers at the bottom.

## 0.6.0

- Add **Dapple**, an entirely offline piece of generative kinetic art: tactile circles,
  invisible rolling hills, soft contacts, occasional hops, and slow moments of stillness.
- Four motion modes (Hills, Float, Playground, Zen), eight palettes, and Paper, Ink,
  Ceramic, and Soft materials; native controls for population, size, speed, textures,
  shadows, events, and fresh/daily/fixed seeds.
- Integrate Dapple into PreviewHost, bundle loading, install/uninstall, DMG/ZIP packaging,
  and verification. Cache procedural textures; advance a separate seeded simulation
  at fixed timesteps and publish complete 30 FPS Core Animation updates.
- Replace City Drift’s featured offline Paris image with an actual online San Francisco
  capture. Streamline the README and move picker/Options details into troubleshooting.


## 0.5.0

- Add **Paper Sky**, an offline procedural paper-airplane flight through synthwave sunsets, with isometric, follow and side-on cameras, evolving palettes, layered clouds and arriving/departing companion planes.
- Polish Paper Sky with coherent cloud parallax during camera rotations, atmospheric cloud edges, a slowly drifting sun and soft halo, individually shaped and shaded aircraft, fine fold lines, and spatial companion arrivals/departures.
- Add native Paper Sky controls for viewpoint, palette, duration, speed, cloud cover, companions, trails, sun and glow. Include the fourth saver in builds, installation, packaging and bundle-load checks.
- Give Voxel Cosmos centered and four-quadrant compositions, with a varied tour or a fixed preferred position. Keep the full subject within the viewport in portrait and wide layouts.
- Remove the slow fractional zoom that made voxel edges update in sweeping waves. Snap sprite movement to pixels and publish complete frames in a single disabled-animation transaction; retain soft dissolves between shots.
- Preserve existing preferences while adding the new settings. Broaden the repository description to cover the growing collection.

## 0.4.0

- Add Voxel Cosmos: an entirely offline voxel solar system with all eight planet
  closeups, isometric system views, an asteroid belt and deep space. Choose a grand
  tour or fixed subject, changing camera angles, four backgrounds, pixel size, glow,
  star density, orbit guides, asteroids and captions. Include native options and artwork.
- Smooth City Drift with a 60 Hz cadence, cached vector layer rasterization, tighter
  recovery after delayed frames, and background vector composition/path preparation.
- Reduce city visits to two minutes. Start online sessions from the full city catalog
  behind a labeled bundled fallback; favor less-recent complete cached cities. Keep
  future-city preparation disk-only because public OSM services prohibit prefetching.
- Extend build, install, uninstall, preview, smoke tests and verified DMG/ZIP packaging
  to all three savers.

## 0.3.0

- Make online vector maps the default across all 64 cities, with no API key. Preserve
  independent street-label, water, park and POI controls, and add local road detail.
- Retain the three-city offline mode, bundled startup maps and cached-city fallback.
  Load only the displayed vector viewport; never prefetch future cities over the network.
- Add a bounded native MVT decoder and reuse HTTP cache, concurrency, cancellation,
  conditional requests and backoff logic across vector and raster formats.
- Keep vector geometry crisp at Retina resolution without multiplying tile requests.
- Migrate the previous default to online while preserving appearance; explicit new
  offline selections persist. Traditional raster mode remains available.

## 0.2.0

- Default City Drift to solid, fully offline vector roads in Paris, Boston and Tokyo.
  Add independent street-label, water, park and point-of-interest controls. Keep the
  64-city traditional map as an explicit option; preserve older appearance preferences.
- Retain configuration-window identity across host queries and explicitly hide sheets
  on Done. Exercise 12 real open/close/reopen cycles across both savers.
- Hold startup motion until cached-city selection completes. Hide incomplete raster
  viewports and preserve the outgoing scene during preview-to-fullscreen resizing.
- Include correctly sized legacy preview PNGs and multi-resolution TIFF artwork.
  Document the current macOS limitation that may leave the default picker swirl.
- Add cold-start, resize, restart, slow-network, zero-network vector-mode, settings
  migration and all 16 detail-toggle combination tests for every bundled city.


## 0.1.2

- City Drift: fix persistent tile-grid seams during fractional-pixel movement, most visible in dark palettes.
- Blueprint, Night and Terminal now preserve filled, antialiased lettering with a pointwise color treatment instead of noisy edge detection.
- Start from any complete, eligible cached city; otherwise immediately show a bundled vector street map of Paris, Boston or Tokyo.
- Preload the next city's existing cache records off the animation thread. Keep the outgoing scene visible until its replacement is ready; use a moving bundled map if a destination remains unavailable.
- Include attributed ODbL starter data and its source/refresh instructions. No speculative network tile prefetching.
- Add pixel-level palette/seam checks, cache-readiness and crossfade tests, and bundled-map smoke renders.

## 0.1.1

- Both savers: camera speed now spans 0–16, with a default of 6. Existing speed preferences migrate to the faster range; paused cameras stay paused.
- City Drift: smoothly changing horizontal, vertical and diagonal travel without stationary turns, plus a new city every four minutes while running.
- Retina-aware map rendering uses individual native tiles and sharp overlays, capped at 3840 × 2560 pixels (orientation independent), instead of enlarging a 1792 × 1120 map image.
- Per-city tile budgets, cancellation, cache revisits and server backoff remain bounded across transitions. No city preloading.
- Added long-session, direction, migration, Retina and transition/network regression checks.

## 0.1.0

- World Clock Room: isometric clock floor, 20 IANA time zones, smooth hands, configurable colors and motion.
- City Drift: 64 curated cities, six palettes, bounded drift, HTTP-aware persistent tile cache and permanent OSM attribution.
- Native configuration sheets, shared renderer infrastructure and a standalone PreviewHost.
- Offline math/cache/lifecycle tests, aspect-ratio smoke renders and verified DMG/ZIP release automation.
- Apple Silicon, macOS 14.6+. Initial release is ad-hoc signed and not notarized.

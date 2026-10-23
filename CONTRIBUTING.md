# Contributing

Use an Apple Silicon Mac with macOS 14.6+ and current Xcode or Command Line Tools.
No package manager or external library is needed.

```sh
make build
make test
make preview
```

Edit Swift files directly, then rebuild. The preview app uses the same scenes,
settings and ScreenSaverView wrapper as the installed modules. Its controls switch
scenes, open native configuration sheets and enter full screen. Quit the old preview
before rebuilding. `make install` installs only for your user; `make uninstall`
removes the twelve standard savers and the collection app, preserving preferences/cache.
Commonplace and its helper are installed separately and are not removed by that command.

The root `install.sh` instead downloads published releases for end users. For
installer or installation-documentation changes, run
`python3 Tests/ReleaseInstallerTests.py` and `python3 Scripts/check-installation.py`.
Keep the README and generated release-page instructions synchronized through
`Scripts/release_installation.py`; see [releasing](docs/RELEASING.md).

Keep PRs focused. Describe visible behavior and validation. Include screenshots for
visual changes, test boundary cases for time/map/cache changes, and keep automated
tests offline. Check small previews, portrait and wide screens. Preserve low motion,
readable OSM attribution, limited requests and cancellation when stopped. Do not
add tile prefetch or introduce dependencies without a clear need.

See [architecture](docs/ARCHITECTURE.md),
[adding a saver](docs/ADDING_A_SCREENSAVER.md) and [releasing](docs/RELEASING.md).

For agent-assisted contributions or a private standalone saver, see
[agent development](docs/AGENT_DEVELOPMENT.md) and [skills](SKILLS.md).

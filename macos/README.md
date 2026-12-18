# PaperDash Color for macOS

A native AppKit dashboard with Taipei, Austin and Hopkinton clocks and date offsets, current weather, and an optional read-only view of Agent Nook. It does not modify or depend on the Raspberry Pi deployment. The weather provider is Open-Meteo, using a public central Taipei location.

## Build and run

Install the Apple Swift command-line toolchain on macOS. From this directory:

```sh
./build.sh
open ".work/PaperDash Color.app"
```

The app starts in native full screen with a fixed 70:30 split. Use Control–Command–F to switch to a resizable window. To start in a window or try the dashboard with synthetic data:

```sh
open ".work/PaperDash Color.app" --args --windowed
open ".work/PaperDash Color.app" --args --fixture
```

Close an existing instance before switching modes. The local app is ad-hoc signed, not distributed or notarized.

## Nook and artwork

The optional console reads the current computer's `~/Tools/AgentNook/nook list` output. Missing or incompatible Nook does not block the weather or clocks. Nook is a separate project; no launcher, logs, or monitor data are bundled.

A clean checkout uses macOS system weather symbols. To use artwork you own or have permission to use, place PNGs in `assets/color_weather_icons/` or BMPs in `assets/weather_icons/` **inside this macos directory**. Filenames are the twelve weather keys listed in `build.sh`. PNG takes precedence over BMP, then the system symbol. Local artwork, screenshots and build products are ignored by Git; personal character artwork is not included in this repository.

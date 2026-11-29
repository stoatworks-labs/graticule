# Graticule

> **AI-assisted project.** This codebase was created with [Claude](https://claude.com/claude-code)
> (Anthropic), directed and reviewed by a human author. The claims are *measured* rather
> than taken on trust. The SMPTE bars are checked against a run-length analysis of ffmpeg's
> `smptehdbars` at four rasters (`gttest --bars`), and their fifteen colours are computed
> through Rec. 709 and land on the measured code values (`gttest --colours`). Every other
> pattern is rendered by the real plugin class in a real GL context and specific pixels are
> checked (`gttest --pixels`), all 69 controls are proven to change the picture
> (`tools/sweep.py`), and the bundle registers, instantiates and lights pixels in the
> fleet's oxbow host. On Windows v0.1.0 loads, registers and draws in Resolume Arena 7.27.1 on
> software rendering, and 68 of the 69 controls are seen changing the picture through Arena's
> own API. v0.1.1 has been loaded into a clip in **Arena 7.29 on macOS** through Arena's REST
> API: every preset in Resolume's own menu is listed and applies exactly the values it should,
> and a contact sheet of them looked right. v0.1.1 on Windows: in Arena 7.27.1 in a virtual machine with no graphics card, the CI build loads with all 75 controls as they should be, draws, and lists all sixteen presets, each recalling exactly. Nobody has read
> its output pixel by pixel in Resolume yet.

Test patterns and LED grids for Resolume, generated live at the output's own raster.

The static-image version of this is [Test Card](https://github.com/stoatworks-labs/test-card),
which renders a PNG per output from an imported output map. Graticule is the same patterns
as a Resolume source: drop it on a layer and it draws at whatever size Resolume hands it,
with a text burn-in, a moving marker and a frame counter, none of which a PNG can manage.

It's an FFGL source plugin for Resolume Arena and Avenue.

The [project page](https://stoatworks-labs.com/software/graticule/) has the downloads, the [user guide](https://stoatworks-labs.com/software/graticule/guide/) and the video.

<!-- downloads:start -->

## Download

**[v0.1.0](https://github.com/stoatworks-labs/graticule/releases/tag/v0.1.0)** — prebuilt for macOS and Windows. Pick your platform:

<details>
<summary><b>macOS</b> — Universal (Apple Silicon + Intel)</summary>

| Build | Download | Size |
| --- | --- | --- |
| Universal (Apple Silicon + Intel) · .dmg disk image | [`graticule-0.1.0-macos-universal.dmg`](https://github.com/stoatworks-labs/graticule/releases/download/v0.1.0/graticule-0.1.0-macos-universal.dmg) | 244 KB |
| Universal (Apple Silicon + Intel) · .zip archive | [`graticule-macos-universal.zip`](https://github.com/stoatworks-labs/graticule/releases/latest/download/graticule-macos-universal.zip) | 206 KB |

</details>

<details>
<summary><b>Windows</b> — x64</summary>

| Build | Download | Size |
| --- | --- | --- |
| x64 · .exe installer | [`graticule-0.1.0-windows-x86_64-setup.exe`](https://github.com/stoatworks-labs/graticule/releases/download/v0.1.0/graticule-0.1.0-windows-x86_64-setup.exe) | 229 KB |
| x64 · .zip archive | [`graticule-windows-x86_64.zip`](https://github.com/stoatworks-labs/graticule/releases/latest/download/graticule-windows-x86_64.zip) | 126 KB |

</details>

All builds, checksums and release notes: [github.com/stoatworks-labs/graticule/releases](https://github.com/stoatworks-labs/graticule/releases).

macOS builds are signed and notarised and open normally. The Windows builds are unsigned, so SmartScreen warns once.

<!-- downloads:end -->

[![Graticule — test patterns and LED cabinet grids, for Resolume](docs/video-thumb.png)](https://www.youtube.com/watch?v=HAlnt-y3Ld4)

*[Watch it](https://www.youtube.com/watch?v=HAlnt-y3Ld4) — 59 seconds, silent: RP 219 at full
and legal range with the pluge brightened, the grids, the alignment chart's corner, LED cabinets
at P2.6, P2.9 and P3.9, the pixel check beside the same pixels through a 95% scale, and the
latency sweep. Rendered by `gttest --pipe`, not captured from Resolume; where a beat is about
single pixels it shows them enlarged, because the player is scaling the video.*

## Patterns

| Pattern | What it is for |
|---|---|
| **SMPTE RP 219** | Standard bars, +I/+Q, luma ramp and pluge. Geometry and colours measured from a real generator — see [Bars.h](source/Bars.h) |
| **75% / 100% bars** | Eight equal full-height bars. Survives being squeezed onto a narrow LED strip where RP 219's four rows would be unreadable |
| **Grid** | Your own pitch in pixels or a division count, heavy lines every N, cell labels, diagonals, centre target, origin at the corner or the centre |
| **Alignment** | 1px edge border, corner brackets with the pixel count, safe areas, centre target and circles, 1px checker patches |
| **LED Tiles** | One lettered cell per cabinet, with module lines inside each cabinet. Tile size, module size and origin are free integers, so a real wall's numbers go straight in |
| **Solid** | Flat colour at a chosen level, for dead pixels and uniformity |
| **Greyscale** | Continuous ramp or stepped wedge, optionally split into R, G, B and neutral |
| **Pixel Check** | 1px checkerboard beside 1px line bursts. If any of the three renders as flat grey on the real output, something in the chain is scaling |

Every line is a whole number of pixels and nothing is anti-aliased, on purpose: a soft edge
on the wall means a scaler in the chain, never the pattern.

## Beyond the PNG

- **Levels**: full range 0–255 (media server, GPU, HDMI full) or legal 16–235 (an SDI
  chain). At full range the −2% pluge patch clips to black and can't be judged; that's
  what full range means, and it's why the pluge is only meaningful on legal.
- **Motion**: a bar sweeping across or down, or a bouncing box, inverting whatever is under
  it so it's visible on every pattern. The default speed is exactly one crossing a second.
- **Frame Counter**: frame number and seconds in the burn-in. Film the wall and the monitor
  together and the offset between the two counters is the latency, to the frame. From
  v0.1.1 it counts the composition's frames, not Resolume's draws of them (see *Fixed in
  v0.1.1*).
- **Burn-in**: resolution, pattern name and your own text, in a 5×7 bitmap font drawn by
  the shader at an integer scale, so the text is as pixel-exact as the pattern under it.
  Position, size and a contrasting plate are controls.
- **Presets**: thirteen whole jobs in one dropdown: the bars at each range, grids by pitch
  and by division, the alignment chart, 500 mm cabinets at P2.6 / P2.9 / P3.9 and a
  500×1000 at P2.6, the wedge, the pixel check, and a latency sweep. Presets are an
  override: while one is selected the inspector's numbers for the columns it sets aren't
  the truth, because Resolume doesn't reliably accept value events from a plugin (Arena
  7.29 takes them, but only on a layer that is rendering). Picked from Resolume's own
  preset menu instead, they set the inspector too (below).

## Presets in Resolume's own menu

From v0.1.1 Graticule also puts sixteen presets in **Resolume's own preset menu** (the
dropdown at the top of the source's panel): the thirteen above, which also set the Preset
control so the two agree, and three that are Arena-only:

- **Grey ramp**: the continuous greyscale ramp (Steps 0), for banding.
- **Grey legal 11-step**: the eleven-step wedge at legal range, 16-235.
- **LED 500 mm P1-9**: 256-pixel cabinets with 128-pixel (250 mm) modules.

Arena drops full stops and commas from a preset's file name, so a pitch's decimal point is
written as a hyphen in that menu: **LED 500 mm P2-6**, **P2-9**, **P3-9**, **LED 1000 mm
P2-6** and **P1-9**. The plugin's own Preset control still says P2.6.

There's nothing to install. The first time Arena or Avenue loads Graticule, it writes them
into `Documents/Resolume Arena/Presets/Sources/SW Graticule/` (Avenue's own folder in
Avenue) before Resolume reads that folder. Loaded anywhere else, it writes nothing. Each one
sets the pattern and the seventeen controls the Preset control covers, and leaves Origin X
and Y, the colours, the line widths, each pattern's decorations, the Solid field and the
burn-in to you. Graticule only replaces a preset it wrote and you haven't changed: edit one
and yours stays, delete one and it stays gone. Delete the folder to get them all back, or
set the environment variable `STOATWORKS_ARENA_PRESETS=off` to stop it writing anything.

## Fixed in v0.1.1

- **The Frame Counter counted draws, not frames.** Resolume draws each instant two or three
  times (its preview, its output, its thumbnails; more with monitors open), and v0.1.0
  counted every one. So in Resolume the counter ran two or three times fast, and a latency
  measured in frames came out that many times too long. The seconds were always right. A
  repeated draw now shows the same frame number and moves nothing.
- **The host's OpenGL state is handed back as it was found.** v0.1.0 left blending and depth
  testing off, texture unit 0 active with nothing bound, and the program, the vertex array
  and the viewport changed; setting up, it unbound the host's texture and forced the unpack
  alignment to 4.

## Browser demo

**<https://graticule-demo.stoatworks-labs.com/>** runs the plugin itself, not a port of it:
`source/Graticule.cpp` and everything it calls (the parameter table, the preset override,
the conversion of every control into whole pixels, the RP 219 layout and the 5×7 font),
with the FFGL SDK classes it uses, compiled unmodified to WebAssembly by
`demo/tools/build-wasm.sh` (emscripten) and drawing with its own GLSL in WebGL2. The one
thing it calls that the page leaves out is the installer that writes presets into
Resolume's own menu: a browser has no Resolume preset folder, so `demo/wasm/arena_presets_stub.cpp`
stands in for it. The panel
is read back from the plugin's own declarations. Since the whole point is pixels, the page
draws at your screen's own device pixels by default, one plugin pixel to one screen pixel,
and says under the picture whether the browser kept it that way; there's a "Scaled to fit"
setting for watching what a scaler does to the pixel check. The page is the host, and a
thin one: no input (it's a source), the browser's clock, and one GL entry point translated
for WebGL2 (`demo/wasm/gl_shim.cpp`). Twenty settings drawn by the page came out identical
to `gttest --out`, pixel for pixel, in Chrome on Apple's Metal; on Chrome's software
renderer two of them were one code value out where a level lands exactly half-way between
two. `tools/verify.sh` fails if `demo/shaders.js` or any input of the `.wasm` has drifted
from `source/`. It's a demo, not the plugin; the page lists everything it doesn't
reproduce.

## Installing

Copy `Graticule.bundle` (macOS) or `Graticule.dll` (Windows) into

    ~/Documents/Resolume Arena/Extra Effects        (or "Resolume Avenue")
    Documents\Resolume Arena\Extra Effects           (Windows)

then restart Resolume. It shows up under **Sources**.

## Building

    git submodule update --init --recursive
    cmake -B build -DCMAKE_BUILD_TYPE=Release
    cmake --build build
    ctest --test-dir build --output-on-failure
    cmake --install build          # into Arena's Extra Effects, macOS

The macOS build is universal (arm64 + x86_64) by default; add
`-DCMAKE_OSX_ARCHITECTURES=arm64` for a quicker development build. Windows needs GLEW from
vcpkg, and `.github/workflows/release.yml` has the full configure line.

`tools/verify.sh` runs everything the release job checks, locally: 25 checks on this Mac,
among them a frame drawn three times against the same frame drawn once (`gttest --pipe
--repeat 3`), `gttest --glstate`, and Resolume's preset menu against the Preset control.
The second half of that last one needs the stoatworks-backend checkout and skips, saying
so, without it; the oxbow step needs a built oxbow. `ctest` runs seven of the suites,
`glstate` among them.

## Diagnostics

Graticule writes a plain-text log every time it runs:

    ~/Library/Logs/graticule/graticule.YYYY-MM-DD.log                     (macOS)
    %LOCALAPPDATA%\graticule\logs\graticule.YYYY-MM-DD.log                (Windows)
    ${XDG_STATE_HOME:-~/.local/state}/graticule/logs/graticule.YYYY-MM-DD.log

It records the build, the GL driver, what unit the host's clock turned out to be, which
pattern is drawing at what size, and any shader or texture failure, and in Arena or Avenue a
line saying which presets it wrote into Resolume's menu and which it left alone. If you're
filing a bug, it's the single most useful thing to attach.

## Status

- Every pattern verified pixel by pixel through the real plugin class on macOS
  (`gttest --pixels`); the bars verified against ffmpeg's measured geometry at 1920×1080,
  3840×2160, 1280×720 and 2048×1080.
- The bundle registers, instantiates and renders 120 frames under oxbow.
- Drawn three times a frame, as Resolume draws it, the marker and the Frame Counter are
  byte-identical to the same frames drawn once (`gttest --repeat 3`), and the host's GL
  state is handed back as it was found (`gttest --glstate`).
- **Windows, in Resolume Arena 7.27.1** (win-lab: Mesa llvmpipe, no GPU): v0.1.0, CI's MSVC
  build, loads, registers as a source and draws at the composition's 1280×720, with all 75
  parameters as declared and a clean log. The fleet's Arena gate (plugin-bench
  `arena/expect/graticule.json`) passes, with 68 of the 69 controls changing the picture
  and none dead. Edge Border is the one it can't see: a 1 px line on the outermost pixels,
  which Arena's 320×240 thumbnail never samples. v0.1.1 on Windows: in Arena 7.27.1 in a virtual machine with no graphics card, the CI build loads with all 75 controls as they should be, draws, and lists all sixteen presets, each recalling exactly.
- **macOS, in Resolume Arena 7.29**: v0.1.1, a local build, loaded into a clip and driven
  through Arena's REST API. All sixteen presets in Resolume's own menu are listed and apply
  exactly the values `presets/arena.json` asks for (`arena_presets.py check`, from
  stoatworks-backend/resolume-presets), and a contact sheet of them looked right. That
  check sets values and reads them back; the Frame Counter and GL-state fixes are proved
  in `gttest`, not by measuring Arena, and nobody has read the output pixel by pixel there.
- No real wall, projector or SDI chain has looked at it yet.
- The browser demo runs the plugin's own C++ and shaders as WebAssembly; see *Browser demo*.

<!-- attributions:start -->
This project is built on other people's work — see [ATTRIBUTIONS.md](ATTRIBUTIONS.md).
<!-- attributions:end -->

## Licence

MIT. See [LICENSE](LICENSE) and [ATTRIBUTIONS.md](ATTRIBUTIONS.md).

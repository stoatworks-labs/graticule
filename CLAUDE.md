# graticule

Test patterns and LED cabinet grids as an FFGL **source** for Resolume Arena/Avenue.
C++/GLSL, CMake MODULE → universal `.bundle` (macOS) + Windows `.dll`. Public MIT repo.

Read `AGENTS.md` before changing a pattern, the presets or the parameter list.

## Commands (CMake)
- Configure: `cmake -B build -DCMAKE_BUILD_TYPE=Release`
- Fast dev build: add `-DCMAKE_OSX_ARCHITECTURES=arm64`
- Build: `cmake --build build`
- Install into Arena: `cmake --install build`
- Render a frame offline: `./build/gttest --out /tmp/f.png --size 1920x1080 --set "Preset=7"`
- Set anything by name: `--set "Pattern=3" --set "Pitch=120" --set "Text=HELLO"`
- List parameters: `./build/gttest --list`
- Raw RGBA frames for the video: `./build/gttest --pipe --size 1920x1080 --fps 30 --frames 900 --script cues.txt | ffmpeg -f rawvideo -pix_fmt rgba -s 1920x1080 -r 30 -i - out.mov`
  (cues are `frame  Parameter Name  value`, interpolated; key an option on adjacent frames to cut)

## Verify
- Everything: `tools/verify.sh` (fresh universal build + every check, 25 of them with
  oxbow, ~30 s; the Arena preset XML half is skipped without the stoatworks-backend checkout)
- `ctest --test-dir build` runs seven suites: font, colours, bars, defaults, names, pixels,
  glstate
- The glyphs, printed: `./build/gttest --font`
- The RP 219 colours land on the measured code values: `./build/gttest --colours`
- The RP 219 layout matches ffmpeg at four rasters: `./build/gttest --bars tools/fixtures/rp219-ffmpeg.json`
- Preset 1 IS the constructor's defaults: `./build/gttest --defaults`
- No name over 16 characters: `./build/gttest --names`
- Specific pixels of every pattern: `./build/gttest --pixels`
- The host's GL state handed back as found, InitGL and a draw: `./build/gttest --glstate`
- Drawn as Resolume draws it: `--repeat N` (with `--out` or `--pipe`) draws every frame N
  times at the same SetTime. verify.sh's `host` step pipes 12 frames of the marker and the
  Frame Counter at `--repeat 1` and `--repeat 3` and requires the same bytes.
- No dead controls: `python3 tools/sweep.py` (`--size WxH`, `--jobs N` batches, `--timeout S`)
- CI's renderer on a Mac with a GPU: prefix any of these with `GTTEST_SOFTWARE=1`
- Preset rows the right width and kind: `python3 tools/check_presets.py`
- Resolume's preset menu is current: `python3 tools/arena_presets_table.py --check`,
  then the kit's `build . --check` (verify.sh runs both)

## Presets in Resolume's own menu
From 0.1.1 the plugin writes sixteen presets into
`Documents/Resolume Arena/Presets/Sources/SW Graticule/` on first load in Arena or Avenue:
the thirteen rows of `source/Presets.h`, plus Grey ramp, Grey legal 11-step and
LED 500 mm P1-9 from `presets/arena-extra.json`.
- Change a row in `Presets.h` or an extra, then:
  1. `python3 tools/arena_presets_table.py` regenerates `presets/arena.json`.
  2. `python3 ~/Projects/infrastructure/stoatworks-backend/resolume-presets/arena_presets.py build .`
     writes `presets/arena/**.xml`, which CMake compiles in
     (`arena_presets_embed(graticule_core … GT01)`).
  3. Rebuild, install, restart Arena, then `arena_presets.py check .`.
  4. `tools/verify.sh` checks both generated files are current.
- A factory row sets Preset AND its 17 columns (the override means a covered control
  never drops it to Custom, so writing them is safe and makes the inspector tell the
  truth). The extras set Preset to Custom and the 17 columns. `keep` is everything
  outside the table: Origin X/Y, colours, widths, decorations, Solid, burn-in.
- ☠️ **Arena drops full stops and commas from preset FILE names**, so the table tool
  writes a decimal point as a hyphen: the menu says "LED 500 mm P2-6" (not "P26"), the
  Preset choice it sets keeps "LED 500 mm P2.6". "75% bars" is fine as it is.
- Arena keeps a control by NAME, and FFGL cuts names at 16 characters: a rename resets
  saved compositions, presets and OSC/REST/Companion bindings.
- `source/ArenaPresets.{h,cpp}` and `cmake/ArenaPresets.cmake` are vendored from the kit:
  fix the master and re-run `resolume-presets/sync.sh`, never the copy. `installBundled`
  runs in the constructor, once per process, only in Arena/Avenue; it never deletes, never
  overwrites a file it didn't write, keeps its ledger in Application Support / %APPDATA%.
  `STOATWORKS_ARENA_PRESETS=off` stops it. Its log callback calls `diag::init()`, so in
  Arena the log can open from the first constructor (hence mkdir(2), below).
- The wasm demo links `demo/wasm/arena_presets_stub.cpp` in place of `ArenaPresets.cpp`
  (no preset folder in a browser), and `demo/tools/check_shaders.py` exempts
  `source/ArenaPresets.cpp` from its manifest check.
- In Arena 7.29 on macOS every one is listed and applies exactly what arena.json asks for
  (`arena_presets.py check`), and the contact sheet looked right. On Windows:
  in Arena 7.27.1 in a virtual machine with no graphics card, the CI build loads with all 75 controls as they should be, draws, and lists all sixteen presets, each recalling exactly.

## Browser demo
- `demo/` is https://graticule-demo.stoatworks-labs.com (Cloudflare Worker
  `graticule-demo`, a ROUTE in `wrangler.toml`, which needs a proxied AAAA 100:: record
  made through the API before the first deploy -- the zone's custom domains are full,
  and without the record the page is dark with a green deploy). By hand:
  `cf-run npx wrangler deploy`. `.github/workflows/deploy.yml` redeploys on push to main
  once the repo has `CLOUDFLARE_API_TOKEN` (secret) and `CLOUDFLARE_ACCOUNT_ID` (variable).
- It runs the plugin's C++ as WebAssembly, COMMITTED (`demo/graticule-core.{js,wasm}`):
  after changing anything in `source/`, rerun `demo/tools/build-wasm.sh` (needs
  emscripten, `em++`); verify.sh fails until you do (`demo/wasm/inputs.sha256`).
  Rebuilt for 0.1.1, so the page's counter now counts frames, not draws (a paused
  redraw counts from the ninth in a row), and `plugin.js`'s notes say so: the page
  changes when that reaches main.
- `demo/shaders.js` is GENERATED, pieces and `ASSEMBLY` order both: after changing
  `source/Shaders.cpp` run `python3 demo/tools/check_shaders.py --write`.
- `demo/wasm/glue.cpp` is the host; `demo/wasm/gl_shim.cpp` is the one GL entry point
  WebGL2 needs translated. `demo/plugin.js` owns the raster: "This screen, 1:1" sizes the
  composition to the canvas's device-pixel box; never let the canvas be CSS-scaled
  silently (see AGENTS.md).
- Test the pixels with a REAL device scale factor (`--force-device-scale-factor=2`):
  DevTools device emulation reports CSS pixels as device pixels.
- `demo/vendor/` is the shared kit: never edit it, re-vendor with
  `stoatworks-backend/resolume-demo/sync.sh graticule` (from a worktree, point
  `STOATWORKS_ROOTS` at a directory holding `resolume/graticule` as a symlink to it).

## Notes
- **The shader decides every pixel**; `Graticule.cpp` only converts parameters into the
  shader's units (integer pixels, y = 0 at the TOP). A wrong pattern is a GLSL fix.
- **Nothing is anti-aliased**, on purpose. A 1px line is one column of pixels.
- **GLSL `%` and `/` are undefined on negative operands.** Use `imod`/`idiv` for anything
  that can go negative (centre-origin grids, offset tile origins).
- **`patch` is a GLSL reserved word.** So are `sample`, `input`, `output`, `filter`,
  `common`, `active`, `half`. A shader that will not compile is `InitGL FAILED` in
  `gttest --pixels` and a black clip in the host.
- **Parameter names must be unique** — `--set` and the sweep find them by name.
- **Bars are laid out on the CPU** (`Bars.cpp`, ported from Test Card) and handed to the
  shader as up to 48 rectangles; the ramp is a flag on its band.
- **Colour bars, fields, wedges and the checker go through `toOut()`** for the level
  range; grid, tile and alignment colours are the operator's RGB and do not.
- **The burn-in plate sits top-left by default**, so pixel checks set `Burn-in=0`
  (`Instance::quiet()`) before probing the top-left corner.
- **Presets are an OVERRIDE, not a write** — Resolume does not reliably consume value
  events (Arena 7.29 does, but only on a layer that is rendering). `Effective()` is the
  one place that reads them.
- ☠️ **Resolume draws each instant several times** (preview, output, thumbnails, more
  with monitors open) with the same SetTime. `Clock::Tick` returns false for a repeat: a
  host time that moved less than `kRepeatSeconds` (0.5 ms), at most `kMaxRepeats` (8) in
  a row; past that the clock has stopped and every draw counts. On a repeat nothing moves
  (not `Seconds()`, not the last host time, not the unit vote), and `ProcessOpenGL` draws
  `mShown` again instead of `mFrame++`. v0.1.0 counted draws: the Frame Counter ran 2-3×
  fast in Resolume and a latency in frames came out that many times too long.
- ☠️ **Hand the host's GL state back as found.** `HostState` in `Render.cpp` saves and
  restores both framebuffers, the program, the VAO, the active unit and unit 0's texture,
  the viewport, blending and depth testing; `InitGL` puts back the texture binding and
  unpack alignment it touches uploading the font. v0.1.0 cleared them to 0 and left
  blending off. `gttest --glstate` is the check.
- ☠️ **No shells in anything a constructor can reach.** Diag's log folder is made with
  mkdir(2), a component at a time, never `std::system( "mkdir -p" )`: the preset
  installer logs from the first constructor, and Arena 7.29 tears the old instance down
  on another thread while it builds the next.
- `SetParamInfo` clamps a STANDARD default into 0..1; `FF_TYPE_INTEGER` is exempt, which
  is why pixel counts are declared as real integers with real ranges.
- Override `SetTextParameter` to return FF_SUCCESS for the About block, or no host can
  instantiate the plugin at all.
- `graticule_core` is an OBJECT library, not STATIC — the plugin registers itself from a
  file-scope constructor nothing references by name.
- macOS build must be universal. Verify with `lipo`, never the build log.
- FFGL id is `GT01`.
- Public repo. "Commit" = commit **and** push.

## Not done yet
- macOS: v0.1.1 has been loaded into a clip in Arena 7.29 through its REST API, and its
  presets checked there (`arena_presets.py check`, contact sheet by eye); nobody has read
  its output pixel by pixel in Arena, and the Frame Counter fix is proved in gttest, not
  in Arena. Windows: v0.1.0 passed the Arena gate on win-lab (llvmpipe, no GPU) on
  2026-10-20; v0.1.1 on Windows: in Arena 7.27.1 in a virtual machine with no graphics card, the CI build loads with all 75 controls as they should be, draws, and lists all sixteen presets, each recalling exactly. Nothing has run it on a GPU under Windows.
- No OpenFX port.

## Diagnostics

`source/Diag.{h,cpp}` — log file only, no crash handler (this runs inside Resolume).

    ~/Library/Logs/graticule/graticule.YYYY-MM-DD.log

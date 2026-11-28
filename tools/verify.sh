#!/usr/bin/env bash
#
# Everything, in the order that fails fastest.
#
# Each check answers a question none of the others can:
#
#   shaders       does every shader compile, through a real GLSL compiler,
#                 before a host has to find out
#   demo          is the browser demo still the plugin: its copy of the GLSL
#                 and the sources its committed WebAssembly was built from
#   suites        the font, the colours, the RP 219 geometry against ffmpeg's
#                 measurement, the defaults, the names, and the pixels
#   pipe          the raw frame format the video is rendered through
#   host          an instant drawn several times is one frame, and the host's
#                 GL state is handed back as it was found
#   presets       is every preset row the right width and kind
#   sweep         does every control change the picture
#   registration  does the bundle contain a plugin at all -- a file-scope
#                 CFFGLPluginInfo nothing names, which a linker may drop while
#                 still producing a bundle that loads and exports plugMain
#   lipo          is the macOS build really universal, or did CMake latch the
#                 architecture list before -DCMAKE_OSX_ARCHITECTURES arrived
#                 and report success anyway
#   plist         does CFBundleExecutable name the binary that is actually on
#                 disk -- if it does not, codesign reports "code object is not
#                 signed at all" about a *nested* object and mentions neither
#                 the plist nor the cause
#   codesign      the exact command the release job runs, against a copy
#   oxbow         instantiation and 120 frames in a host, which nothing else
#                 here reaches
#
# The last four are release-job work done locally on purpose. A check that only
# runs in CI, after a tag, is a check that will catch you after the tag -- and
# the fix for a bad tag is to re-point it, which strands the release unsigned
# for ever unless the autosign state file is edited by hand.
#
set -uo pipefail

cd "$(dirname "$0")/.."

# oxbow, the FFGL test host. It sits beside this repo's checkout -- and from
# a git worktree `..` is the worktrees folder, not Projects/resolume, so the
# main checkout is found through git's common dir as well. OXBOW names the
# binary outright.
OXBOW_REPO=""
for candidate in "../oxbow" \
                 "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")/../oxbow"; do
	if [ -d "$candidate/build" ]; then
		OXBOW_REPO="$candidate"
		break
	fi
done
OXBOW_REPO="${OXBOW_REPO:-../oxbow}"

BUILD="${BUILD:-build}"
failures=0

step() { printf '\n\033[1m== %s\033[0m\n' "$1"; }
pass() { printf '   \033[32mok\033[0m   %s\n' "$1"; }
fail() { printf '   \033[31mFAIL\033[0m %s\n' "$1"; failures=$(( failures + 1 )); }

#---------------------------------------------------------------------------
# Every shader, through a real GLSL compiler.
#
# --target-env=opengl4.5 with -fauto-map-locations: glslc targets SPIR-V, which
# demands an explicit layout( location ) on every uniform and varying. Those are
# Vulkan rules and not GLSL ones, and without the flag every shader "fails" for
# reasons that have nothing to do with the code.
#
# glslc is optional -- `brew install shaderc` -- so a machine without it skips
# rather than fails.
#---------------------------------------------------------------------------
shaders_compile() {
	local dir bad=0 n=0 shader

	if ! command -v glslc >/dev/null 2>&1; then
		printf '   skipped: glslc not installed (brew install shaderc)\n'
		return 0
	fi

	dir="$( mktemp -d )"

	python3 - "$dir" <<'SHADERS_PY'
import re, sys, pathlib
out = pathlib.Path( sys.argv[ 1 ] )

# Where this repo keeps its GLSL.
FILES = [
	"source/Shaders.cpp",
]

# A shader may be several adjacent raw strings (MSVC caps one literal at
# about 16 KB), so everything up to the terminating semicolon is joined.
named = {}
for f in FILES:
	text = pathlib.Path( f ).read_text()
	for m in re.finditer( r'(\w+)\s*=\s*((?:\s*(?://[^\n]*\n)*\s*R"\(.*?\)")+)\s*;', text, re.S ):
		named[ m.group( 1 ) ] = "".join( re.findall( r'R"\((.*?)\)"', m.group( 2 ), re.S ) )

def emit( name, body ):
	ext = ".vert" if re.search( r"\bgl_Position\s*=", body ) else ".frag"
	( out / ( name + ext ) ).write_text( body )

for name, body in named.items():
	if body.lstrip().startswith( "#version" ) and "void main" in body:
		emit( name, body )
SHADERS_PY

	for shader in "$dir"/*.vert "$dir"/*.frag; do
		[ -e "$shader" ] || continue
		n=$(( n + 1 ))
		if ! glslc --target-env=opengl4.5 -fauto-map-locations \
			   "$shader" -o /dev/null 2>"$dir/err"; then
			printf '   %s does not compile\n' "$( basename "$shader" )"
			sed "s|$dir/||; s|^|      |" "$dir/err"
			bad=$(( bad + 1 ))
		fi
	done

	if [ "$n" -eq 0 ]; then
		# No shaders at all is a FAILURE, not a pass. It means the extraction
		# above has lost track of where this repo keeps its GLSL.
		printf '   no shaders were extracted -- the extraction has gone stale\n'
		rm -rf "$dir"
		return 1
	fi

	if [ "$bad" -eq 0 ]; then
		printf '   %d shaders, all compile\n' "$n"
	fi
	rm -rf "$dir"
	return "$bad"
}

step "shaders"
if shaders_compile; then
	pass "every shader compiles"
else
	fail "a shader does not compile"
fi

#---------------------------------------------------------------------------
# The browser demo (graticule-demo.stoatworks-labs.com). demo/shaders.js
# carries copies of source/Shaders.cpp's raw strings and the order Render.cpp
# compiles them in, and demo/graticule-core.wasm is the plugin's C++ built by
# demo/tools/build-wasm.sh and committed (the deploy has no build step). A copy
# that drifts still paints a plausible test pattern, which is the worst kind,
# so the drift has to fail here instead: rerun
# `python3 demo/tools/check_shaders.py --write` after changing a shader, and
# `demo/tools/build-wasm.sh` (emscripten) after changing anything in source/ --
# demo/wasm/inputs.sha256 records what the .wasm was built from.
#---------------------------------------------------------------------------
step "demo"
if [[ -f demo/tools/check_shaders.py ]]; then
	log="$( mktemp )"
	if python3 demo/tools/check_shaders.py >"$log" 2>&1; then
		pass "$( tail -1 "$log" )"
	else
		grep -E '^FAIL|^ ' "$log" | sed -n '1,24p'
		tail -1 "$log"
		fail "the browser demo is not the plugin any more: its shaders or its .wasm are stale"
	fi
	rm -f "$log"
else
	printf '   skipped: no demo/\n'
fi

step "build"
if [ ! -d "$BUILD" ]; then
	cmake -B "$BUILD" -DCMAKE_BUILD_TYPE=Release >/dev/null 2>&1
fi
if cmake --build "$BUILD" --parallel >/dev/null 2>&1; then
	pass "builds"
else
	fail "build failed -- run: cmake --build $BUILD"
	exit 1
fi

step "suites"
for t in font colours defaults names pixels; do
	if "$BUILD/gttest" --$t >/dev/null 2>&1; then pass "gttest --$t"; else fail "gttest --$t"; fi
done
if "$BUILD/gttest" --bars tools/fixtures/rp219-ffmpeg.json >/dev/null 2>&1; then
	pass "gttest --bars (against ffmpeg's measurement)"
else
	fail "gttest --bars"
fi

#---------------------------------------------------------------------------
# --pipe, the frame format the video is rendered through. Five frames asked for
# must be exactly five frames out and two runs of it byte-identical; a cue
# naming no parameter must be refused, not silently do nothing to a take; and
# a reader hanging up early must end the run with exit 1 and a message, never
# SIGPIPE's silent 141.
#---------------------------------------------------------------------------
step "pipe"
frame=$(( 64 * 36 * 4 ))
pipedir=$(mktemp -d)
printf '0 Pattern 0\n2 Pattern 0\n3 Pattern 2\n' > "$pipedir/cues"
"$BUILD/gttest" --pipe --size 64x36 --frames 5 --script "$pipedir/cues" > "$pipedir/a" 2>/dev/null
status=$?
"$BUILD/gttest" --pipe --size 64x36 --frames 5 --script "$pipedir/cues" > "$pipedir/b" 2>/dev/null
got=$(wc -c < "$pipedir/a" | tr -d ' ')
if [ "$status" -eq 0 ] && [ "$got" = "$(( frame * 5 ))" ] && cmp -s "$pipedir/a" "$pipedir/b"; then
	pass "5 frames asked, exactly 5 out, the same twice"
else
	fail "--pipe gave $got bytes (want $(( frame * 5 ))), exit $status, or two runs differ"
fi
if ! cmp -s <(head -c "$frame" "$pipedir/a") <(tail -c "$frame" "$pipedir/a"); then
	pass "the cue sheet changes the picture"
else
	fail "frame 0 and frame 4 are identical although the cue sheet changes Pattern"
fi
printf '0 No Such Control 0.5\n' > "$pipedir/bad"
"$BUILD/gttest" --pipe --size 64x36 --frames 1 --script "$pipedir/bad" >/dev/null 2>&1
status=$?
if [ "$status" -eq 2 ]; then pass "a cue naming no parameter is refused (exit 2)"; else fail "a cue naming no parameter gave exit $status, not 2"; fi
"$BUILD/gttest" --pipe --size 64x36 --frames 50 2>/dev/null | head -c 1 >/dev/null
status=${PIPESTATUS[0]}
if [ "$status" -eq 1 ]; then pass "a closed stdout ends the run with exit 1, not SIGPIPE"; else fail "a closed stdout gave exit $status, not 1"; fi
rm -rf "$pipedir"

#---------------------------------------------------------------------------
# What a real host does to the plugin that no picture test does.
#
# --repeat: Resolume draws each instant two or more times -- the preview, the
# output, the thumbnails -- calling SetTime with the same time before each
# (measured in Arena 7.29 across the fleet). v0.1.0 counted every draw as a
# frame, so the Frame Counter ran two or three times fast, and by however many
# monitors were showing the clip, and a latency read off it in frames came out
# that many times too long. Twelve frames of the marker and the counter drawn
# once each must be byte-identical to the same twelve drawn three times each.
#
# --glstate: the host's blend, texture units, program, VAO, framebuffers and
# viewport are handed back as they were found, after InitGL and after a draw.
# v0.1.0 left blending and depth testing off, unit 0 active with nothing bound,
# no program and no VAO.
#---------------------------------------------------------------------------
step "host"
repdir=$(mktemp -d)
for n in 1 3; do
	"$BUILD/gttest" --pipe --size 160x90 --frames 12 --repeat "$n" \
		--set "Marker=1" --set "Frame Counter=1" > "$repdir/x$n" 2>/dev/null
done
if [ -s "$repdir/x1" ] && cmp -s "$repdir/x1" "$repdir/x3"; then
	pass "each frame drawn three times is byte-identical to each drawn once (marker, frame counter)"
else
	fail "drawing each frame three times changes the picture -- the counter or the marker steps per draw, not per frame"
fi
rm -rf "$repdir"
if "$BUILD/gttest" --glstate >/dev/null 2>&1; then
	pass "gttest --glstate (the host's GL state handed back as found)"
else
	fail "gttest --glstate -- run it to see which state the plugin leaves changed"
fi

step "presets"
if python3 tools/check_presets.py >/dev/null 2>&1; then pass "every row the right width and kind"; else fail "tools/check_presets.py"; fi

step "sweep"
if python3 tools/sweep.py >/dev/null 2>&1; then pass "no dead controls"; else fail "tools/sweep.py reports a dead control"; fi

BUNDLE="$BUILD/Graticule.bundle"
BIN="$BUNDLE/Contents/MacOS/Graticule"

if [ "$(uname)" = "Darwin" ] && [ -d "$BUNDLE" ]; then
	step "registration"
	# `nm ... | grep -q X` FAILS when grep FINDS its match under `set -o pipefail`:
	# grep exits at once, nm takes SIGPIPE, and the pipeline reports failure.
	# Capture and match instead of piping.
	syms=$(nm -gU "$BIN" 2>/dev/null)
	case "$syms" in
		*_plugMain*) pass "exports plugMain" ;;
		*) fail "no plugMain -- the bundle contains no plugin" ;;
	esac

	step "lipo"
	archs=$(lipo -archs "$BIN" 2>/dev/null)
	case "$archs" in *arm64*) pass "arm64 present" ;; *) fail "no arm64 (got: $archs)" ;; esac
	case "$archs" in *x86_64*) pass "x86_64 present" ;; *) fail "no x86_64 (got: $archs) -- a universal build was asked for" ;; esac

	step "plist"
	exe=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$BUNDLE/Contents/Info.plist" 2>/dev/null)
	if [ -n "$exe" ] && [ -f "$BUNDLE/Contents/MacOS/$exe" ]; then
		pass "CFBundleExecutable ($exe) is on disk"
	else
		fail "CFBundleExecutable is '$exe' but no such binary exists -- codesign will fail after the tag"
	fi

	step "codesign"
	tmp=$(mktemp -d)
	cp -R "$BUNDLE" "$tmp/" 2>/dev/null
	if codesign --force --sign - --timestamp=none "$tmp/Graticule.bundle" >/dev/null 2>&1; then
		pass "ad-hoc signs (the command the release job runs)"
	else
		fail "ad-hoc signing failed"
	fi
	rm -rf "$tmp"

	step "oxbow"
	OXBOW="${OXBOW:-$OXBOW_REPO/build/oxbow}"
	if [ -x "$OXBOW" ]; then
		# A source that lights pixels with no input and no file, so oxbow's
		# verdict is meaningful here, unlike gridiron's.
		out=$("$OXBOW" selftest "$BUNDLE" 2>&1)
		case "$out" in
			*"FF_INSTANTIATE_GL failed"*) fail "instantiation failed -- see: $OXBOW selftest $BUNDLE" ;;
			*PASS*) pass "registers, instantiates and lights pixels" ;;
			*"id:"*) fail "registers but oxbow reports FAIL -- see: $OXBOW selftest $BUNDLE" ;;
			*) fail "oxbow did not recognise the bundle" ;;
		esac
	else
		printf '   skipped: oxbow not built at %s\n' "$OXBOW"
	fi
fi

# ---------------------------------------------------------------------------
# Resolume's own preset menu.
#
# presets/arena.json is generated from source/Presets.h by
# tools/arena_presets_table.py, and the XML CMake compiles in is built from
# presets/arena.json by stoatworks-backend/resolume-presets. Both must be
# current. The kit lives outside this repo, so a machine without the backend
# checkout skips that half.
# ---------------------------------------------------------------------------
step "Arena presets: Resolume's own menu matches the Preset control"
if python3 tools/arena_presets_table.py --check >/dev/null; then
	pass "presets/arena.json agrees with source/Presets.h"
else
	fail "presets/arena.json is stale against source/Presets.h: run tools/arena_presets_table.py"
fi
KIT="${ARENA_PRESETS_KIT:-$HOME/Projects/infrastructure/stoatworks-backend/resolume-presets/arena_presets.py}"
if [ ! -f "$KIT" ]; then
	printf '   skipped: no kit at %s -- presets/arena/**.xml is UNCHECKED\n' "$KIT"
elif python3 "$KIT" build . --check >/dev/null 2>&1; then
	pass "presets/arena/**.xml agrees with presets/arena.json"
else
	fail "presets/arena/**.xml is stale: run $KIT build ."
fi

printf '\n'
if [ "$failures" -eq 0 ]; then
	printf '\033[32mall checks passed\033[0m\n'
else
	printf '\033[31m%d check(s) failed\033[0m\n' "$failures"
fi
exit $(( failures > 0 ? 1 : 0 ))

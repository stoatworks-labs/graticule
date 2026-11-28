cmake_minimum_required(VERSION 3.15)

project(Graticule
    VERSION 0.1.1
    LANGUAGES CXX
)

# ---------------------------------------------------------------------------
# Universal by default so one bundle loads in both the Apple Silicon and the
# Intel build of Resolume. Override with -DCMAKE_OSX_ARCHITECTURES=arm64 for a
# faster dev build.
#
# This must sit immediately after project() and before any target exists. CMake
# latches the architecture list when the first target is created; setting it
# later is silently ignored and you get an arm64-only binary that the build log
# calls a success. Verify with `lipo`, never with the log.
# ---------------------------------------------------------------------------
if(APPLE AND NOT CMAKE_OSX_ARCHITECTURES)
    set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64" CACHE STRING "" FORCE)
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Apple deprecated the whole OpenGL API in 10.14 and FFGL's plugin interface is
# still OpenGL, so every SDK call warns. There is no alternative API to move to
# here, so silencing it is not ignoring a problem.
if(APPLE)
    add_compile_definitions(GL_SILENCE_DEPRECATION)
endif()

if(MSVC)
    add_compile_options(/utf-8)
endif()

# windows.h defines min and max as macros, which turns every std::min into
# `std::(...)` and fails with an error naming neither min nor windows.h. Set
# globally rather than per-file: the next file to include windows.h hits it too,
# and the error gives no hint what happened.
if(WIN32)
    add_compile_definitions(NOMINMAX)
endif()

option(GRATICULE_BUILD_TOOLS "Build the offline render and measurement harness" ON)

# ---------------------------------------------------------------------------
# The Resolume FFGL SDK, as a git submodule pinned to b1afaf9 -- the rev the
# rest of the fleet pins.
# ---------------------------------------------------------------------------
if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/external/ffgl/CMakeLists.txt")
    message(FATAL_ERROR
        "FFGL SDK not found. Run: git submodule update --init --recursive")
endif()

set(FFGL_BUILD_EXAMPLE_PLUGINS OFF CACHE BOOL "" FORCE)
add_subdirectory(external/ffgl EXCLUDE_FROM_ALL)

# ---------------------------------------------------------------------------
# Everything the plugin shares, as an OBJECT library.
#
# OBJECT and not STATIC on purpose. `CFFGLPluginInfo` registers itself from a
# file-scope constructor and nothing ever references that object by name, so in
# an archive the linker is entitled to drop the whole translation unit -- and
# the result is a bundle that loads, exports plugMain, and reports that it
# contains no plugins.
#
# Note what is NOT in here: SourcePlugin.cpp. It carries the CFFGLPluginInfo and
# is listed directly in its own MODULE target below.
# ---------------------------------------------------------------------------
add_library(graticule_core OBJECT
    source/Controls.h
    source/StoatworksAbout.h
    source/StoatworksAboutLinks.h
    source/StoatworksAboutParams.h
    source/Presets.h
    source/Diag.h
    source/Diag.cpp
    source/Clock.h
    source/Clock.cpp
    source/Font.h
    source/Font.cpp
    source/Bars.h
    source/Bars.cpp
    source/Shaders.h
    source/Shaders.cpp
    source/Render.h
    source/Render.cpp
    source/Graticule.h
    source/Graticule.cpp
    source/ArenaPresets.h
    source/ArenaPresets.cpp
)

target_include_directories(graticule_core PUBLIC source)
target_link_libraries(graticule_core PUBLIC ffgl::sdk)
target_compile_definitions(graticule_core PUBLIC GRATICULE_VERSION="${PROJECT_VERSION}")
set_target_properties(graticule_core PROPERTIES POSITION_INDEPENDENT_CODE ON)

# Arena-native presets (presets/arena/**.xml, built by arena_presets.py),
# written into Resolume's preset folder on first load under a ledger keyed by
# GT01. See source/ArenaPresets.h.
# Anywhere but Resolume it writes nothing.
include(cmake/ArenaPresets.cmake)
arena_presets_embed(graticule_core "${CMAKE_CURRENT_SOURCE_DIR}/presets/arena" GT01)

find_package(Threads REQUIRED)
target_link_libraries(graticule_core PUBLIC Threads::Threads)

# On Windows/Linux the SDK headers pull in <GL/glew.h>. The SDK links GLEW
# privately, so consumers need it too -- for the include path and for the
# GLEW_STATIC define the static vcpkg triplet propagates. macOS uses the system
# OpenGL framework and needs none of this. GLEW arrives through vcpkg.json,
# which nothing in this file points at: lose it and only Windows breaks, and
# only at configure time.
if(NOT APPLE)
    find_package(GLEW REQUIRED)
    target_link_libraries(graticule_core PUBLIC GLEW::GLEW)
endif()

# ---------------------------------------------------------------------------
# The plugin. FFGL resolves one plugMain per binary.
# ---------------------------------------------------------------------------
function(graticule_add_plugin target entry bundle_name identifier)
    add_library(${target} MODULE ${entry})
    target_link_libraries(${target} PRIVATE graticule_core)

    if(APPLE)
        set_target_properties(${target} PROPERTIES
            BUNDLE TRUE
            BUNDLE_EXTENSION "bundle"
            OUTPUT_NAME "${bundle_name}"
            MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/cmake/Info.plist.in"
            MACOSX_BUNDLE_BUNDLE_NAME "${bundle_name}"
            MACOSX_BUNDLE_GUI_IDENTIFIER "${identifier}"
            MACOSX_BUNDLE_BUNDLE_VERSION "${PROJECT_VERSION}"
        )
        # FFGL hosts resolve plugMain by symbol name, so keep default visibility.
        target_link_libraries(${target} PRIVATE
            "-framework OpenGL"
            "-framework Carbon"
            "-framework AppKit"
        )
    else()
        set_target_properties(${target} PROPERTIES OUTPUT_NAME "${bundle_name}")
    endif()
endfunction()

graticule_add_plugin(GraticuleSource source/SourcePlugin.cpp
    "Graticule" "com.stoatworks.ffgl.graticule")

# `cmake --install build` drops the bundle where Arena reads it. Avenue reads
# ~/Documents/Resolume Avenue/Extra Effects instead; pass --prefix for that.
if(APPLE AND CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
    set(CMAKE_INSTALL_PREFIX "$ENV{HOME}/Documents/Resolume Arena/Extra Effects"
        CACHE PATH "" FORCE)
endif()
install(TARGETS GraticuleSource
    LIBRARY DESTINATION "."
    BUNDLE  DESTINATION "."
)

# ---------------------------------------------------------------------------
# The harness: the real plugin class in a real GL context, with no host.
#
# macOS only, because it stands up a CGL context directly. It renders every
# pattern through the same BuildFrame + Renderer path Resolume drives, reads the
# pixels back, and checks them -- the bars against the ffmpeg measurement, the
# grid and tiles against the pixels the arithmetic says they must light. It is
# also what tools/sweep.py drives to prove no control is dead.
# ---------------------------------------------------------------------------
if(GRATICULE_BUILD_TOOLS AND APPLE)
    enable_testing()

    add_executable(gttest tools/gttest/main.mm)
    target_link_libraries(gttest PRIVATE graticule_core "-framework OpenGL" z)
    target_compile_options(gttest PRIVATE -Wno-deprecated-declarations)

    add_test(NAME font     COMMAND gttest --font)
    add_test(NAME colours  COMMAND gttest --colours)
    add_test(NAME bars     COMMAND gttest --bars "${CMAKE_CURRENT_SOURCE_DIR}/tools/fixtures/rp219-ffmpeg.json")
    add_test(NAME defaults COMMAND gttest --defaults)
    add_test(NAME names    COMMAND gttest --names)
    add_test(NAME pixels   COMMAND gttest --pixels)
    add_test(NAME glstate  COMMAND gttest --glstate)

    # A hang fails here, by name, instead of running the CI job out of time.
    # The five that never touch GL take milliseconds. --pixels compiles the
    # pattern shader once for each of its seven fresh instances: 0.2 s on a
    # GPU, 75 s under GTTEST_SOFTWARE=1 on an M4 Max, 163 s on GitHub's macOS
    # runner -- so its ceiling sits about three times over the runner.
    # --glstate compiles it twice (the plugin under the host's state, and a
    # clean instance to compare against).
    set_tests_properties(font colours bars defaults names PROPERTIES TIMEOUT 30)
    set_tests_properties(pixels PROPERTIES TIMEOUT 480)
    set_tests_properties(glstate PROPERTIES TIMEOUT 240)
endif()

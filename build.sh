#!/bin/zsh
# Build aa_navfreq.xpl (universal macOS binary) and install it into the
# Laminar Research Cirrus SR22 plugin folder.
#
# Point XP_AIRCRAFT at any other aircraft that uses X-Plane's built-in G1000
# to install there instead, e.g. the TorqueSim SR22.
set -e
cd "$(dirname "$0")"

SDK="$PWD/SDK"
OUT="$PWD/build/aa_navfreq/mac_x64"

XP_ROOT="${XP_ROOT:-/Users/spamies/Library/Application Support/Steam/steamapps/common/X-Plane 12}"
XP_AIRCRAFT="${XP_AIRCRAFT:-$XP_ROOT/Aircraft/Laminar Research/Cirrus SR22}"

# X-Plane ships no G1000 font, so the glyph atlas comes from TorqueSim's copy.
# Build-time only — the plugin itself has no TorqueSim dependency.
G1000_TTF="${G1000_TTF:-$XP_ROOT/Aircraft/X-Aviation/SR22 Series/TorqueSim SR22/plugins/sr_systems/resources/fonts/g1000.ttf}"

if [ ! -d "$SDK" ]; then
    echo "Downloading X-Plane SDK 4.3.0..."
    curl -sSL -o /tmp/XPSDK430.zip \
        "https://developer.x-plane.com/wp-content/plugins/code-sample-generation/sdk_zip_files/XPSDK430.zip"
    unzip -q /tmp/XPSDK430.zip -d "$PWD"
    rm /tmp/XPSDK430.zip
fi

mkdir -p "$OUT"

if [ -f "$G1000_TTF" ]; then
    python3 tools/gen_font.py "$G1000_TTF" 21 src/g1000_font.h
elif [ -f src/g1000_font.h ]; then
    echo "g1000.ttf not found; reusing the existing src/g1000_font.h."
else
    echo "ERROR: no g1000.ttf at $G1000_TTF and no src/g1000_font.h to fall back on."
    echo "Set G1000_TTF, or copy g1000_font.h from a working checkout."
    exit 1
fi

clang -dynamiclib -o "$OUT/aa_navfreq.xpl" src/navfreq.c \
    -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 \
    -I "$SDK/CHeaders/XPLM" \
    -F "$SDK/Libraries/Mac" -framework XPLM -framework OpenGL \
    -DAPL=1 -DIBM=0 -DLIN=0 -DGL_SILENCE_DEPRECATION \
    -DXPLM200 -DXPLM210 -DXPLM300 -DXPLM301 -DXPLM303 -DXPLM400 -DXPLM410 \
    -Wall -Wextra -O2 -fvisibility=hidden

echo "Built: $OUT/aa_navfreq.xpl"
lipo -info "$OUT/aa_navfreq.xpl"

# Keep the folder named aa_navfreq — see the draw-order note in README.md.
dst="$XP_AIRCRAFT/plugins/aa_navfreq/mac_x64"
if [ -d "$XP_AIRCRAFT" ]; then
    mkdir -p "$dst"
    cp "$OUT/aa_navfreq.xpl" "$dst/"
    echo "Installed -> $dst/aa_navfreq.xpl"
else
    echo "Aircraft not found: $XP_AIRCRAFT"
    echo "Set XP_AIRCRAFT and run again, or copy the .xpl in by hand."
fi

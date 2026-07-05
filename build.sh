#!/bin/zsh
# Build aa_navfreq.xpl (universal macOS binary) and install it into the
# TorqueSim SR22 / SR22TN aircraft plugin folders.
set -e
cd "$(dirname "$0")"

SDK="$PWD/SDK"
OUT="$PWD/build/aa_navfreq/mac_x64"
XP_AIRCRAFT="${XP_AIRCRAFT:-/Users/spamies/Library/Application Support/Steam/steamapps/common/X-Plane 12/Aircraft/X-Aviation/SR22 Series}"

if [ ! -d "$SDK" ]; then
    echo "Downloading X-Plane SDK 4.3.0..."
    curl -sSL -o /tmp/XPSDK430.zip \
        "https://developer.x-plane.com/wp-content/plugins/code-sample-generation/sdk_zip_files/XPSDK430.zip"
    unzip -q /tmp/XPSDK430.zip -d "$PWD"
    rm /tmp/XPSDK430.zip
fi

mkdir -p "$OUT"

G1000_TTF="$XP_AIRCRAFT/TorqueSim SR22/plugins/sr_systems/resources/fonts/g1000.ttf"
python3 tools/gen_font.py "$G1000_TTF" 21 src/g1000_font.h

clang -dynamiclib -o "$OUT/aa_navfreq.xpl" src/navfreq.c \
    -arch arm64 -arch x86_64 -mmacosx-version-min=11.0 \
    -I "$SDK/CHeaders/XPLM" \
    -F "$SDK/Libraries/Mac" -framework XPLM -framework OpenGL \
    -DAPL=1 -DIBM=0 -DLIN=0 -DGL_SILENCE_DEPRECATION \
    -DXPLM200 -DXPLM210 -DXPLM300 -DXPLM301 -DXPLM303 -DXPLM400 -DXPLM410 \
    -Wall -Wextra -O2 -fvisibility=hidden

echo "Built: $OUT/aa_navfreq.xpl"
lipo -info "$OUT/aa_navfreq.xpl"

for ac in "TorqueSim SR22" "TorqueSim SR22TN"; do
    dst="$XP_AIRCRAFT/$ac/plugins/aa_navfreq/mac_x64"
    if [ -d "$XP_AIRCRAFT/$ac/plugins" ]; then
        mkdir -p "$dst"
        cp "$OUT/aa_navfreq.xpl" "$dst/"
        echo "Installed -> $dst/aa_navfreq.xpl"
    fi
done

# SR22 PFD NAV Frequency Window (aa_navfreq)

X-Plane 12 plugin that adds the NAV1/NAV2 frequency window to the upper-left
of the Laminar Research Cirrus SR22's G1000 PFD, copying the behaviour of the
TorqueSim SR22.

![NAV frequencies on the PFD](screenshots/pfd-navfreq.png)

The window mirrors the MFD top bar: `NAV1  <standby> ↔ <active> <ident>`,
active frequency in green, received station ident in amber. Frequencies stay
fully functional — this only changes what the PFD displays; tuning works
through the normal knobs and datarefs.

![Cockpit overview](screenshots/cockpit.png)

## Background

The stock Laminar SR22 leaves the PFD's upper-left corner empty and carries
NAV frequencies only on the MFD top bar. TorqueSim's SR22 shows them on the
PFD itself. This plugin reproduces that on the stock aircraft: it registers a
draw callback on the PFD device (`XPLMRegisterAvionicsCallbacksEx`), paints
an opaque panel over that corner, and renders the two NAV rows into it.

Three implementation notes that cost real debugging time, recorded here so
nobody pays twice:

- Even the XP12.1+ X1000 answers to plain `xplm_device_G1000_PFD_1`
  (screen 1024x768).
- X-Plane dispatches "after" avionics draw callbacks
  **newest-registration-first** — the earliest registration draws last and
  ends up on top. Hence the `aa_` prefix on the folder name: it makes the
  plugin enable, and therefore register, before anything alphabetically
  later. That ordering does not matter in the stock SR22, which loads no
  competing avionics plugin, but it is what lets the same build drop into
  the TorqueSim SR22 and win against its `sr_systems` "% Power" box. Keep
  the folder named `aa_navfreq`.
- The draw is gated on `afm/sr/avionics/g1000PFD < 3` so the TorqueSim
  boot/AHRS-align screens aren't painted over. That dataref lives in
  `sr_systems`, so it resolves to NULL in the stock SR22 and the gate is
  simply skipped — harmless, and it keeps one binary working in both.

## Requirements

- X-Plane 12.1 or later (avionics callback API)
- The Laminar Research Cirrus SR22 — ships with X-Plane, nothing to buy
- TorqueSim SR22 **at build time only**, for its `g1000.ttf`. X-Plane ships no
  G1000 font, so the glyph atlas is rasterized from TorqueSim's. If you don't
  own it, take `src/g1000_font.h` from someone who built it, or point
  `tools/gen_font.py` at any font you like.
- macOS with Xcode command line tools, **or** Windows with Visual Studio Build
  Tools (C++ workload)
- Python 3 with Pillow, for the font step only
- The build downloads the X-Plane SDK automatically on first run

## Build and install

### macOS

```
./build.sh
```

Builds a universal (arm64 + x86_64) `aa_navfreq.xpl` and copies it into
`Cirrus SR22/plugins/aa_navfreq/mac_x64/`. If X-Plane lives somewhere other
than the Steam default, point the build at the aircraft folder:

```
XP_AIRCRAFT="/path/to/X-Plane 12/Aircraft/Laminar Research/Cirrus SR22" ./build.sh
```

To put the same binary in the TorqueSim SR22 as well, point `XP_AIRCRAFT` at
that aircraft and run it again.

### Windows

Open an **x64 Native Tools Command Prompt for VS** and run:

```
build.bat
```

Builds a 64-bit `aa_navfreq.xpl` into `build\aa_navfreq\win_x64\` and installs
it into the aircraft. Same override if Steam is on another drive:

```
set XP_AIRCRAFT=D:\SteamLibrary\steamapps\common\X-Plane 12\Aircraft\Laminar Research\Cirrus SR22
build.bat
```

The CRT is linked statically (`/MT`), so the plugin needs no VC++ redist. If
X-Plane sits under `Program Files`, run the command prompt as Administrator or
the install step cannot write.

Mac and Windows builds are independent: the `.xpl` is a native binary, so a
macOS build is useless on Windows and vice versa. Both live side by side in
the aircraft as `plugins/aa_navfreq/mac_x64/` and `plugins/aa_navfreq/win_x64/`,
and X-Plane loads whichever matches.

Note that `src/g1000_font.h` is gitignored, so a fresh clone has no glyph
atlas. On Windows `build.bat` regenerates it from your licensed `g1000.ttf`
(needs Python 3 + Pillow); copying the file across from a working Mac checkout
also works and skips the Python dependency entirely.

The display font is rasterized at build time from the TorqueSim installation's
own `g1000.ttf` (see `tools/gen_font.py`), so the text matches the Garmin
displays exactly. The generated atlas is not shipped in this repo — the font
belongs to TorqueSim, and the build reads it from your licensed copy.

Aircraft updates wipe the installed plugin; rerun `./build.sh` (or `build.bat`)
afterwards.

## Tuning the look

Layout constants (box extent, rows, columns, colors) sit at the top of
`src/navfreq.c`; the font size is the `21` passed to `gen_font.py` in
`build.sh` / `build.bat`. Edit, build, reload the aircraft.

Display logic:

- Active frequency: green, second column (Garmin convention).
- Standby: white, first column. The MFD's cyan tuning highlight is not
  replicated — X-Plane exposes no dataref for which radio the NAV knob tunes.
- Station ident (`sim/cockpit2/radios/indicators/nav1/2_nav_id`): amber,
  shown only while the radio receives a station.
- The ↔ swap arrow is GL geometry — `g1000.ttf` has no arrow glyphs.

Every frequency dataref is stock `sim/cockpit2/radios/...`, and the callback
binds to the generic G1000 PFD device, so nothing here is SR22-specific. Drop
the folder into any aircraft that uses X-Plane's built-in G1000 and it works.

## Troubleshooting

`Log.txt` should contain `aa_navfreq: avionics draw callback registered on
G1000 PFD 1`. If it doesn't, the aircraft isn't using the built-in G1000 PFD,
or the plugin folder landed somewhere X-Plane doesn't scan.

In the TorqueSim SR22 specifically: if the "% Power" box still wins, the
draw-order behavior (newest registration first) changed in an X-Plane or
TorqueSim update; revisit the ordering strategy.

## Removal

Delete the `plugins/aa_navfreq` folder from the aircraft directory.

## Disclaimer

Not affiliated with or endorsed by TorqueSim, X-Aviation, Laminar Research,
Cirrus, or Garmin. For simulation use only.

@echo off
rem Build aa_navfreq.xpl (64-bit Windows) and install it into the
rem Laminar Research Cirrus SR22 plugin folder.
rem
rem Run from an "x64 Native Tools Command Prompt for VS" so cl.exe is on PATH
rem and targets x64. Visual Studio Build Tools alone is enough; no IDE needed.
rem
rem Override if X-Plane is not on C:, or to install into another aircraft that
rem uses the built-in G1000:
rem     set XP_ROOT=D:\SteamLibrary\steamapps\common\X-Plane 12
rem     set XP_AIRCRAFT=%XP_ROOT%\Aircraft\X-Aviation\SR22 Series\TorqueSim SR22

setlocal enabledelayedexpansion
cd /d "%~dp0"

set "SDK=%CD%\SDK"
set "BUILD=%CD%\build\win"
set "OUT=%CD%\build\aa_navfreq\win_x64"

if not defined XP_ROOT set "XP_ROOT=C:\Program Files (x86)\Steam\steamapps\common\X-Plane 12"
if not defined XP_AIRCRAFT set "XP_AIRCRAFT=%XP_ROOT%\Aircraft\Laminar Research\Cirrus SR22"

rem X-Plane ships no G1000 font, so the glyph atlas comes from TorqueSim's
rem copy. Build-time only — the plugin itself has no TorqueSim dependency.
if not defined G1000_TTF set "G1000_TTF=%XP_ROOT%\Aircraft\X-Aviation\SR22 Series\TorqueSim SR22\plugins\sr_systems\resources\fonts\g1000.ttf"

where cl.exe >nul 2>&1
if errorlevel 1 (
    echo ERROR: cl.exe not found.
    echo Open "x64 Native Tools Command Prompt for VS" and run this again.
    exit /b 1
)

rem ---- X-Plane SDK -------------------------------------------------------
if not exist "%SDK%" (
    echo Downloading X-Plane SDK 4.3.0...
    curl -sSL -o "%TEMP%\XPSDK430.zip" "https://developer.x-plane.com/wp-content/plugins/code-sample-generation/sdk_zip_files/XPSDK430.zip"
    if errorlevel 1 echo ERROR: SDK download failed. & exit /b 1
    tar -xf "%TEMP%\XPSDK430.zip" -C "%CD%"
    if errorlevel 1 echo ERROR: SDK extraction failed. & exit /b 1
    del "%TEMP%\XPSDK430.zip"
)

if not exist "%SDK%\Libraries\Win\XPLM_64.lib" (
    echo ERROR: %SDK%\Libraries\Win\XPLM_64.lib is missing.
    exit /b 1
)

rem ---- Glyph atlas -------------------------------------------------------
rem src\g1000_font.h is gitignored (proprietary font), so a fresh clone has
rem none. Regenerate from g1000.ttf, or reuse a copy carried across.
if not exist "src\g1000_font.h" (
    if not exist "%G1000_TTF%" (
        echo ERROR: no src\g1000_font.h, and no g1000.ttf at:
        echo   %G1000_TTF%
        echo Set G1000_TTF, or copy g1000_font.h from a working checkout.
        exit /b 1
    )
    echo Generating src\g1000_font.h from g1000.ttf...
    python tools\gen_font.py "%G1000_TTF%" 21 src\g1000_font.h
    if errorlevel 1 echo ERROR: font generation failed ^(needs Python 3 + Pillow^). & exit /b 1
)

rem ---- Compile -----------------------------------------------------------
rem /LD  -> DLL, renamed .xpl   /MT -> static CRT, so no VC++ redist needed
rem IBM=1 makes XPLMDefs.h export the XPlugin* entry points via dllexport,
rem and navfreq.c pull in <windows.h> + <GL/gl.h> instead of <OpenGL/gl.h>.
if not exist "%BUILD%" mkdir "%BUILD%"
if not exist "%OUT%" mkdir "%OUT%"

cl /nologo /LD /MT /O2 /W3 /DNDEBUG ^
   /I "%SDK%\CHeaders\XPLM" ^
   /DIBM=1 /DAPL=0 /DLIN=0 ^
   /DXPLM200 /DXPLM210 /DXPLM300 /DXPLM301 /DXPLM303 /DXPLM400 /DXPLM410 ^
   /Fo"%BUILD%\\" /Fd"%BUILD%\\" ^
   src\navfreq.c ^
   /Fe"%OUT%\aa_navfreq.xpl" ^
   /link "%SDK%\Libraries\Win\XPLM_64.lib" opengl32.lib

if errorlevel 1 (
    echo BUILD FAILED
    exit /b 1
)

echo.
echo Built: %OUT%\aa_navfreq.xpl

rem ---- Install -----------------------------------------------------------
rem Keep the folder named aa_navfreq - see the draw-order note in README.md.
if not exist "%XP_AIRCRAFT%" (
    echo.
    echo Aircraft not found: %XP_AIRCRAFT%
    echo Set XP_AIRCRAFT and run again, or copy the .xpl in by hand.
    exit /b 0
)

set "DST=%XP_AIRCRAFT%\plugins\aa_navfreq\win_x64"
if not exist "%DST%" mkdir "%DST%"
copy /y "%OUT%\aa_navfreq.xpl" "%DST%\" >nul
if errorlevel 1 (
    echo WARNING: could not write to %DST%
    echo If X-Plane is under Program Files, run this prompt as Administrator.
) else (
    echo Installed -^> %DST%\aa_navfreq.xpl
)

endlocal

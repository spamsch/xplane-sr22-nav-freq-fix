@echo off
rem Build aa_navfreq.xpl (64-bit Windows) and install it into the
rem TorqueSim SR22 / SR22TN aircraft plugin folders.
rem
rem Run from an "x64 Native Tools Command Prompt for VS" so cl.exe is on PATH
rem and targets x64. Visual Studio Build Tools alone is enough; no IDE needed.
rem
rem Override the aircraft location if your Steam library is elsewhere:
rem     set XP_AIRCRAFT=D:\SteamLibrary\steamapps\common\X-Plane 12\Aircraft\X-Aviation\SR22 Series

setlocal enabledelayedexpansion
cd /d "%~dp0"

set "SDK=%CD%\SDK"
set "BUILD=%CD%\build\win"
set "OUT=%CD%\build\aa_navfreq\win_x64"

if not defined XP_AIRCRAFT set "XP_AIRCRAFT=C:\Program Files (x86)\Steam\steamapps\common\X-Plane 12\Aircraft\X-Aviation\SR22 Series"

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
rem src\g1000_font.h is generated from the TorqueSim g1000.ttf and is
rem gitignored (proprietary font). It normally travels with the working copy.
rem Regenerate it only if it is absent; needs Python 3 with Pillow.
if not exist "src\g1000_font.h" (
    echo src\g1000_font.h missing - regenerating from g1000.ttf...
    set "G1000_TTF=%XP_AIRCRAFT%\TorqueSim SR22\plugins\sr_systems\resources\fonts\g1000.ttf"
    if not exist "!G1000_TTF!" (
        echo ERROR: cannot find !G1000_TTF!
        echo Set XP_AIRCRAFT to your "SR22 Series" folder, or copy g1000_font.h from the Mac.
        exit /b 1
    )
    python tools\gen_font.py "!G1000_TTF!" 21 src\g1000_font.h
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
rem The folder MUST stay named aa_navfreq: X-Plane dispatches "after" avionics
rem draw callbacks newest-registration-first, so aa_navfreq has to register
rem before sr_systems to end up drawing on top of the % Power box.
set "INSTALLED=0"
for %%A in ("TorqueSim SR22" "TorqueSim SR22TN") do (
    set "DST=%XP_AIRCRAFT%\%%~A\plugins\aa_navfreq\win_x64"
    if exist "%XP_AIRCRAFT%\%%~A\plugins" (
        if not exist "!DST!" mkdir "!DST!"
        copy /y "%OUT%\aa_navfreq.xpl" "!DST!\" >nul
        if errorlevel 1 (
            echo WARNING: could not write to !DST!
            echo If X-Plane is under Program Files, run this prompt as Administrator.
        ) else (
            echo Installed -^> !DST!\aa_navfreq.xpl
            set "INSTALLED=1"
        )
    )
)

if "!INSTALLED!"=="0" (
    echo.
    echo No aircraft plugin folder found under:
    echo   %XP_AIRCRAFT%
    echo Set XP_AIRCRAFT and run again, or copy the .xpl in by hand.
)

endlocal

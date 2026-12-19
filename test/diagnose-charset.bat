@echo off
rem diagnose-charset.bat - locate the source of box-drawing mojibake
rem Run this INSIDE cmd.exe or powershell.exe after: chcp 65001  (or 936)
rem It dumps the raw bytes tree.exe emits, so you can tell whether the
rem problem is in tree's output or in the console font.

setlocal
set EXE=%~dp0..\build\tree.exe
set FIX=%~dp0fixtures
set PROBE=%TEMP%\tree_probe.txt

echo === 1. current console code page ===
chcp

echo.
echo === 2. tree output redirected to file (bytes are NOT decoded by console) ===
"%EXE%" -L 1 "%FIX%" > "%PROBE%"

echo === 3. raw bytes of the box-drawing line (first 12 bytes) ===
powershell -NoProfile -Command ^
  "$b=[IO.File]::ReadAllBytes('%PROBE%'); $s=[Text.Encoding]::UTF8.GetString($b); $lines=$s.Split([char]10); $ln=$lines[1]; $bb=[Text.Encoding]::UTF8.GetBytes($ln); ($bb[0..11] | ForEach-Object { $_.ToString('x2') }) -join ' '"

echo.
echo === 4. interpretation ===
echo   e2 94 9c e2 94 80 ...  = tree emits correct UTF-8 box bytes.
echo                             Garbled display => console FONT lacks box glyphs.
echo                             Fix: console font -> NSimSun / Consolas / Cascadia.
echo   a9 c0 a9 a4 a9 a4 ...    = GB2312 box bytes (CP936 rendering).
echo   anything else            = tree output is wrong, not a font issue.

endlocal

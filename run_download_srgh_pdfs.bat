@echo off
setlocal
cd /d "%~dp0"

echo Pornesc descarcarea PDF-urilor de pe srgh.ro...
echo Folder destinatie: %~dp0
echo.

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0download-srgh-pdfs.ps1"

echo.
echo Script terminat. Daca au aparut erori, le poti citi mai sus.
pause

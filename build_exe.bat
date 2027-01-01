@echo off
chcp 65001 >nul
echo === Bumblebee & Optimus Co-op EXE Olusturucu ===
if not exist "build" mkdir "build"

set "GODOT_EXE="
where godot >nul 2>&1 && for /f "delims=" %%i in ('where godot') do set "GODOT_EXE=%%i"
if "%GODOT_EXE%"=="" where godot4 >nul 2>&1 && for /f "delims=" %%i in ('where godot4') do set "GODOT_EXE=%%i"

if "%GODOT_EXE%"=="" (
  echo.
  echo Godot otomatik bulunamadi. Lutfen Godot'u su sekilde kullanin:
  echo   1. Godot Editor'de projeyi acin.
  echo   2. Ust menuden Project ^> Export... tiklayin.
  echo   3. Hazir gelen "Windows Desktop" ayarini secin.
  echo   4. "Export Project..." butonuna basin -^> build\BumblebeeOptimusCoop.exe olusur!
  echo.
  pause
  exit /b 1
)

echo Godot bulundu: %GODOT_EXE%
"%GODOT_EXE%" --headless --export-release "Windows Desktop" "build/BumblebeeOptimusCoop.exe"
if %ERRORLEVEL% EQU 0 (
  echo.
  echo BASARILI! Dosya hazir: build\BumblebeeOptimusCoop.exe
  echo Bu tek .exe dosyasini arkadasinizla paylasabilirsiniz!
) else (
  echo.
  echo Export sirasinda hata olustu. Godot'da Export Templates yuklu oldugundan emin olun.
)
pause

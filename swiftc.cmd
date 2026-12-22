@echo off
rem Runs Swift on Windows with Visual Studio's linker: swift.cmd build, swift.cmd test, swift.cmd run MadeUpScan ...
setlocal
set "LOCALAPPDATA=C:\Users\%USERNAME%\AppData\Local"
set "S=%LOCALAPPDATA%\Programs\Swift"
set "PATH=%PATH%;C:\Program Files (x86)\Microsoft Visual Studio\Installer"
call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1
for /d %%t in ("%S%\Toolchains\*") do set "PATH=%%t\usr\bin;%PATH%"
for /d %%r in ("%S%\Runtimes\*") do set "PATH=%%r\usr\bin;%PATH%"
for /d %%p in ("%S%\Platforms\*") do set "SDKROOT=%%p\Windows.platform\Developer\SDKs\Windows.sdk"
"%~n0.exe" %*

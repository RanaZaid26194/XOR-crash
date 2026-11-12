@echo off
rem assemble 8086 source into com binary
tools\nasm.exe -f bin src\main.asm -o build\xorcrash.com
if errorlevel 1 goto build_error

echo build succeeded: build\xorcrash.com

rem pass run as argument to launch inside dosbox
rem example: build.bat run
if /i "%1"=="run" goto launch_dosbox
goto end

:launch_dosbox
tools\dosbox.exe -c "mount c ." -c "c:" -c "build\xorcrash.com"
goto end

:build_error
echo error: nasm build failed
exit /b 1

:end
rem to debug with afd inside dosbox
rem start dosbox, mount c ., then run: tools\afd.exe build\xorcrash.com
@echo off
rem assemble 8086 source into com binary using dosbox (nasm.exe is 16-bit)
if exist build\xorcrash.com del build\xorcrash.com
tools\dosbox.exe -c "mount c ." -c "c:" -c "cycles max" -c "tools\nasm.exe -f bin src\main.asm -o build\xorcrash.com -E errors.txt" -c "exit" -noconsole

if not exist build\xorcrash.com goto build_error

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
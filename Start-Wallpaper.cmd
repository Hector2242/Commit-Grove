@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not exist "desktop\bin" mkdir "desktop\bin"
set "csc=%SystemRoot%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%csc%" (
    echo The 64-bit .NET Framework compiler is missing. Check your Windows .NET Framework installation.
    goto failed
)
"%csc%" /nologo /platform:x64 /target:winexe /optimize+ /win32manifest:desktop\CommitGrove.manifest /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll /r:Microsoft.CSharp.dll /out:desktop\bin\CommitGrove.next.exe desktop\*.cs
if errorlevel 1 goto failed
if /i "%~1"=="--restart" (
    echo Closing the previous Commit Grove tray app. Recovery may take up to 12 seconds.
    start "" /wait "desktop\bin\CommitGrove.next.exe" --close-for-restart
    if errorlevel 1 goto restartfailed
)
move /y "desktop\bin\CommitGrove.next.exe" "desktop\bin\CommitGrove.exe" >nul
if errorlevel 1 goto failed
if /i not "%~1"=="--build-only" start "" "desktop\bin\CommitGrove.exe"
popd
exit /b 0
:restartfailed
echo Could not close the previous Commit Grove tray app. Run this as the same Windows user that started it.
popd
pause
exit /b 1
:failed
echo Could not build the wallpaper. If Commit Grove is running, quit it from the tray first.
popd
if /i not "%~1"=="--build-only" pause
exit /b 1

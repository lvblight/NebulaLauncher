@echo off
rem Builds build\preview (preview.exe and the stand-in ViceHook.dll). Run build.bat first: it makes Zenix.asi.
setlocal EnableExtensions
cd /d "%~dp0..\.."
where cl >nul 2>&1
if not errorlevel 1 goto have_cl
for /f "usebackq delims=" %%I in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do call "%%I\VC\Auxiliary\Build\vcvars64.bat" >nul
:have_cl
if not exist build\preview mkdir build\preview
cl /nologo /std:c++17 /O2 /EHsc /MT /LD /utf-8 /D_CRT_SECURE_NO_WARNINGS /Isdk\vicehook\inc /Fobuild\preview\ tests\preview\fake_vicehook.cpp /link /OUT:build\preview\ViceHook.dll || exit /b 1
cl /nologo /std:c++17 /O2 /EHsc /MT /utf-8 /D_CRT_SECURE_NO_WARNINGS /Fobuild\preview\ tests\preview\preview.cpp /link /OUT:build\preview\preview.exe || exit /b 1

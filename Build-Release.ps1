param(
    [Parameter(Mandatory=$true)][ValidatePattern('^\d+\.\d+\.\d+(\.\d+)?$')][string]$Version,
    [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$')][string]$Repository,
    [Parameter(Mandatory=$true)][string]$ViceHookPath,
    # Local builds only: allow packaging a Zenix whose version.h is older than -Version.
    # CI never passes it, so a release cannot ship a Zenix that reports itself out of date.
    [switch]$AllowZenixVersionLag
)
$ErrorActionPreference = 'Stop'
# Windows wants four numbers: 1.31.0 is 1.31.0.0, 1.31.0.1 stays as it is.
$fullVersion = if ($Version.Split('.').Count -eq 4) { $Version } else { "$Version.0" }
$root = $PSScriptRoot
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null

$asiCandidates = @(
    (Join-Path $root 'Zenix\build\Zenix.asi'),
    (Join-Path $root 'Zenix\target\Zenix.asi')
)
$asiSource = $asiCandidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $asiSource) { throw 'Zenix.asi introuvable. Compile Zenix avec Zenix\build.bat.' }
if (-not (Test-Path -LiteralPath $ViceHookPath -PathType Leaf)) { throw "ViceHook.dll introuvable : $ViceHookPath" }

# Zenix compares its own version with the latest Nebula release tag and shows "update available"
# when it is lower. Keep the source version, the binary and the Nebula release in step.
$versionHeader = Get-Content -LiteralPath (Join-Path $root 'Zenix\src\version.h') -Raw
$versionMatch = [regex]::Match($versionHeader, 'KEROSENE_VERSION_STRING\s+"([0-9]+\.[0-9]+\.[0-9]+(?:\.[0-9]+)?)"')
if (-not $versionMatch.Success) { throw 'KEROSENE_VERSION_STRING introuvable dans Zenix\src\version.h.' }
$zenixVersion = $versionMatch.Groups[1].Value
$asiText = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($asiSource))
$asiMarker = [regex]::Match($asiText, 'KEROSENE-VERSION:([0-9]+\.[0-9]+\.[0-9]+(?:\.[0-9]+)?):')
if (-not $asiMarker.Success) { throw "Zenix.asi ne contient pas de marqueur KEROSENE-VERSION : $asiSource" }
if ($asiMarker.Groups[1].Value -ne $zenixVersion) { throw ("Zenix.asi annonce {0} mais version.h vaut {1} : recompile Zenix." -f $asiMarker.Groups[1].Value, $zenixVersion) }
if ([version]$zenixVersion -gt [version]$Version) { throw "Zenix $zenixVersion est plus récent que Nebula $Version." }
if ([version]$zenixVersion -lt [version]$Version) {
    if (-not $AllowZenixVersionLag) { throw "Zenix $zenixVersion est plus ancien que Nebula $Version : il afficherait une mise à jour disponible après publication. Mets à jour Zenix\src\version.h et recompile." }
    Write-Warning "Build local : Zenix $zenixVersion empaqueté dans Nebula $Version (-AllowZenixVersionLag)."
}

$packageRoot = Join-Path $dist 'Zenix-package'
$packageZip = Join-Path $dist 'ZenixPackage.zip'
$packageRootResolved = [System.IO.Path]::GetFullPath($packageRoot)
$distResolved = [System.IO.Path]::GetFullPath($dist).TrimEnd('\') + '\'
if (-not $packageRootResolved.StartsWith($distResolved, [StringComparison]::OrdinalIgnoreCase)) { throw 'Chemin de paquet hors de dist.' }
if (Test-Path -LiteralPath $packageRootResolved) { Remove-Item -LiteralPath $packageRootResolved -Recurse -Force }
if (Test-Path -LiteralPath $packageZip) { Remove-Item -LiteralPath $packageZip -Force }

$modsDir = Join-Path $packageRoot 'mods'
$dataDir = Join-Path $modsDir 'Zenix'
$licenseDir = Join-Path $packageRoot 'licenses'
New-Item -ItemType Directory -Force -Path $dataDir,$licenseDir | Out-Null
Copy-Item -LiteralPath $asiSource -Destination (Join-Path $modsDir 'Zenix.asi')
Copy-Item -LiteralPath $ViceHookPath -Destination (Join-Path $modsDir 'ViceHook.dll')
Get-ChildItem -LiteralPath (Join-Path $root 'Zenix\data') -Force | Copy-Item -Destination $dataDir -Recurse -Force
Copy-Item -LiteralPath (Join-Path $root 'Zenix\LICENSE') -Destination (Join-Path $licenseDir 'Kerosene-LICENSE.txt')
Copy-Item -LiteralPath (Join-Path $root 'Zenix\sdk\vicehook\LICENSE') -Destination (Join-Path $licenseDir 'ViceHook-LICENSE.txt')
Copy-Item -LiteralPath (Join-Path $root 'Zenix\sdk\vicehook\NOTICE.md') -Destination (Join-Path $licenseDir 'ViceHook-NOTICE.md')
Copy-Item -LiteralPath (Join-Path $root 'Zenix\release\THIRD-PARTY.txt') -Destination (Join-Path $licenseDir 'THIRD-PARTY.txt')
Copy-Item -LiteralPath (Join-Path $root 'Zenix\INSTALL.txt') -Destination (Join-Path $packageRoot 'INSTALL.txt')
Compress-Archive -Path (Join-Path $packageRoot '*') -DestinationPath $packageZip -CompressionLevel Optimal

$packageHash = (Get-FileHash -LiteralPath $packageZip -Algorithm SHA256).Hash.ToLowerInvariant()
$asiHash = (Get-FileHash -LiteralPath (Join-Path $modsDir 'Zenix.asi') -Algorithm SHA256).Hash.ToLowerInvariant()
$viceHookHash = (Get-FileHash -LiteralPath (Join-Path $modsDir 'ViceHook.dll') -Algorithm SHA256).Hash.ToLowerInvariant()

$hostText = Get-Content -LiteralPath (Join-Path $root 'NebulaLauncherHost.cs') -Raw
$hostText = $hostText.Replace('__VERSION__.0', $fullVersion).Replace('__VERSION__', $Version).Replace('__MANIFEST_URL__', "https://github.com/$Repository/releases/latest/download/NebulaUpdate.json").Replace('__ZENIX_PACKAGE_SHA256__', $packageHash)
$hostPath = Join-Path $dist 'NebulaLauncherHost.build.cs'
Set-Content -LiteralPath $hostPath -Value $hostText -Encoding UTF8

$exe = Join-Path $dist 'NebulaLauncher.exe'
$ps1 = Join-Path $root 'NebulaLauncher.ps1'
$scriptResource = Join-Path $dist 'NebulaLauncherScript.build.ps1'
$scriptText = [System.IO.File]::ReadAllText($ps1).Replace('__VERSION__', $Version).Replace('__ZENIX_PACKAGE_SHA256__', $packageHash).Replace('__ZENIX_ASI_SHA256__', $asiHash).Replace('__VICEHOOK_SHA256__', $viceHookHash).Replace('__ZENIX_VERSION__', $zenixVersion)
[System.IO.File]::WriteAllText($scriptResource, $scriptText, [System.Text.UTF8Encoding]::new($true))
$resourceArgs = @(
    "/resource:$scriptResource,NebulaLauncherScript",
    "/resource:$packageZip,NebulaZenixPackage"
)
$heroArt = Join-Path $root 'assets\jason-lucia-robbery.jpg'
if (-not (Test-Path -LiteralPath $heroArt -PathType Leaf)) { throw "Visuel de fond introuvable : $heroArt" }
$resourceArgs += "/resource:$heroArt,NebulaHeroArt"
$spaceArt = Join-Path $root 'assets\nebula-space.jpg'
if (-not (Test-Path -LiteralPath $spaceArt -PathType Leaf)) { throw "Décor 3D introuvable : $spaceArt" }
$resourceArgs += "/resource:$spaceArt,NebulaSpaceArt"
$emblem = Join-Path $root 'assets\nebula-emblem.png'
if (-not (Test-Path -LiteralPath $emblem -PathType Leaf)) { throw "Logo Nebula introuvable : $emblem" }
$resourceArgs += "/resource:$emblem,NebulaEmblem"
$iconPath = Join-Path $root 'assets\NebulaIcon.ico'
if (-not (Test-Path -LiteralPath $iconPath -PathType Leaf)) { throw "Icône Nebula introuvable : $iconPath" }
$compiler = $null
$compilerIsDotnet = $false
$legacyCsc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (Test-Path -LiteralPath $legacyCsc -PathType Leaf) { $compiler = $legacyCsc }

# Current hosted Windows runners no longer include the legacy .NET Framework csc.exe.
# Prefer the Roslyn compiler shipped with Visual Studio, then the installed .NET SDK.
if (-not $compiler) {
    $programFilesX86 = [Environment]::GetFolderPath('ProgramFilesX86')
    $vswhere = Join-Path $programFilesX86 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path -LiteralPath $vswhere -PathType Leaf) {
        $vsInstall = & $vswhere -latest -products '*' -property installationPath 2>$null
        if ($vsInstall) {
            $vsCsc = Join-Path ([string]$vsInstall) 'MSBuild\Current\Bin\Roslyn\csc.exe'
            if (Test-Path -LiteralPath $vsCsc -PathType Leaf) { $compiler = $vsCsc }
        }
    }
}
if (-not $compiler) {
    $dotnetRoot = Join-Path $env:ProgramFiles 'dotnet'
    $sdkRoot = Join-Path $dotnetRoot 'sdk'
    $sdkCompilers = @(Get-ChildItem -LiteralPath $sdkRoot -Directory -ErrorAction SilentlyContinue |
        Sort-Object { try { [version]$_.Name } catch { [version]'0.0' } } -Descending |
        ForEach-Object { Join-Path $_.FullName 'Roslyn\bincore\csc.dll' } |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
    if ($sdkCompilers.Count -gt 0) {
        $compiler = $sdkCompilers[0]
        $compilerIsDotnet = $true
    }
}
if (-not $compiler) { throw 'Compilateur C# introuvable : .NET Framework csc.exe, Roslyn de Visual Studio ou SDK .NET requis.' }

$formsAssembly = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\System.Windows.Forms.dll'
$webAssembly = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\System.Web.Extensions.dll'
if (-not (Test-Path -LiteralPath $formsAssembly -PathType Leaf) -or -not (Test-Path -LiteralPath $webAssembly -PathType Leaf)) {
    $referenceRoots = @(
        (Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Reference Assemblies\Microsoft\Framework\.NETFramework\v4.8'),
        (Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Reference Assemblies\Microsoft\Framework\.NETFramework\v4.7.2')
    )
    foreach ($referenceRoot in $referenceRoots) {
        $candidateForms = Join-Path $referenceRoot 'System.Windows.Forms.dll'
        $candidateWeb = Join-Path $referenceRoot 'System.Web.Extensions.dll'
        if ((Test-Path -LiteralPath $candidateForms -PathType Leaf) -and (Test-Path -LiteralPath $candidateWeb -PathType Leaf)) {
            $formsAssembly = $candidateForms
            $webAssembly = $candidateWeb
            break
        }
    }
}
if (-not (Test-Path -LiteralPath $formsAssembly -PathType Leaf) -or -not (Test-Path -LiteralPath $webAssembly -PathType Leaf)) {
    throw 'Assemblies de référence .NET Framework introuvables : System.Windows.Forms et System.Web.Extensions sont requis.'
}
$compilerArgs = @('/nologo', '/target:winexe', '/platform:anycpu', "/win32icon:$iconPath", "/reference:$formsAssembly", "/reference:$webAssembly") + $resourceArgs + @("/out:$exe", $hostPath)
if ($compilerIsDotnet) {
    $dotnet = Get-Command dotnet -ErrorAction Stop
    & $dotnet.Source $compiler @compilerArgs
} else {
    & $compiler @compilerArgs
}
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { throw 'Échec de compilation du lanceur.' }

$manifest = [ordered]@{
    version = $fullVersion
    exeUrl = "https://github.com/$Repository/releases/latest/download/NebulaLauncher.exe"
    sha256 = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
}
$manifestPath = Join-Path $dist 'NebulaUpdate.json'
$manifest | ConvertTo-Json | Set-Content -LiteralPath $manifestPath -Encoding UTF8
Remove-Item -LiteralPath $hostPath -Force
Remove-Item -LiteralPath $scriptResource -Force
Write-Host "Release prête : $exe, $packageZip et $manifestPath"

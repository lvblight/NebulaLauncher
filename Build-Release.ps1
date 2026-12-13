param(
    [Parameter(Mandatory=$true)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$')][string]$Repository,
    [Parameter(Mandatory=$true)][string]$ViceHookPath
)
$ErrorActionPreference = 'Stop'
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
$hostText = $hostText.Replace('__VERSION__', $Version).Replace('__MANIFEST_URL__', "https://github.com/$Repository/releases/latest/download/NebulaUpdate.json").Replace('__ZENIX_PACKAGE_SHA256__', $packageHash)
$hostPath = Join-Path $dist 'NebulaLauncherHost.build.cs'
Set-Content -LiteralPath $hostPath -Value $hostText -Encoding UTF8

$exe = Join-Path $dist 'NebulaLauncher.exe'
$ps1 = Join-Path $root 'NebulaLauncher.ps1'
$scriptResource = Join-Path $dist 'NebulaLauncherScript.build.ps1'
$scriptText = [System.IO.File]::ReadAllText($ps1).Replace('__ZENIX_PACKAGE_SHA256__', $packageHash).Replace('__ZENIX_ASI_SHA256__', $asiHash).Replace('__VICEHOOK_SHA256__', $viceHookHash)
[System.IO.File]::WriteAllText($scriptResource, $scriptText, [System.Text.UTF8Encoding]::new($true))
$resourceArgs = @(
    "/resource:$scriptResource,NebulaLauncherScript",
    "/resource:$packageZip,NebulaZenixPackage"
)
$heroArt = Join-Path $root 'assets\jason-lucia-robbery.jpg'
if (-not (Test-Path -LiteralPath $heroArt -PathType Leaf)) { throw "Visuel de fond introuvable : $heroArt" }
$resourceArgs += "/resource:$heroArt,NebulaHeroArt"
$csc = Join-Path $env:WINDIR 'Microsoft\NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) { throw "C# compiler introuvable : $csc" }
& $csc /nologo /target:winexe /platform:anycpu /reference:System.Windows.Forms.dll /reference:System.Web.Extensions.dll $resourceArgs "/out:$exe" $hostPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exe)) { throw 'Échec de compilation du lanceur.' }

$manifest = [ordered]@{
    version = "$Version.0"
    exeUrl = "https://github.com/$Repository/releases/latest/download/NebulaLauncher.exe"
    sha256 = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
}
$manifestPath = Join-Path $dist 'NebulaUpdate.json'
$manifest | ConvertTo-Json | Set-Content -LiteralPath $manifestPath -Encoding UTF8
Remove-Item -LiteralPath $hostPath -Force
Remove-Item -LiteralPath $scriptResource -Force
Write-Host "Release prête : $exe, $packageZip et $manifestPath"

param(
    [Parameter(Mandatory=$true)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$')][string]$Repository
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$zenixCandidates = @(
    (Join-Path $root 'Zenix\target\x86_64-pc-windows-msvc\release\zenix.dll'),
    (Join-Path $root 'Zenix\target\release\zenix.dll')
)
$zenixSource = $zenixCandidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $zenixSource) { throw 'Zenix.dll fehlt. Baue zuerst Zenix mit Cargo für x86_64-pc-windows-msvc.' }
$zenixAsset = Join-Path $dist 'Zenix.dll'
Copy-Item -LiteralPath $zenixSource -Destination $zenixAsset -Force
$zenixHash = (Get-FileHash -LiteralPath $zenixAsset -Algorithm SHA256).Hash.ToLowerInvariant()
$hostText = Get-Content -LiteralPath (Join-Path $root 'NebulaLauncherHost.cs') -Raw
$hostText = $hostText.Replace('__VERSION__', $Version).Replace('__MANIFEST_URL__', "https://github.com/$Repository/releases/latest/download/NebulaUpdate.json").Replace('__ZENIX_SHA256__', $zenixHash)
$hostPath = Join-Path $dist 'NebulaLauncherHost.build.cs'
Set-Content -LiteralPath $hostPath -Value $hostText -Encoding UTF8
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) { throw "C# compiler introuvable : $csc" }
$exe = Join-Path $dist 'NebulaLauncher.exe'
$ps1 = Join-Path $root 'NebulaLauncher.ps1'
$scriptResource = Join-Path $dist 'NebulaLauncherScript.build.ps1'
$scriptText = [System.IO.File]::ReadAllText($ps1).Replace('__ZENIX_PLUGIN_SHA256__', $zenixHash)
[System.IO.File]::WriteAllText($scriptResource, $scriptText, [System.Text.UTF8Encoding]::new($true))
$resourceArgs = @(
    "/resource:$scriptResource,NebulaLauncherScript",
    "/resource:$zenixAsset,NebulaZenixPlugin"
)
$heroArt = Join-Path $root 'assets\jason-lucia-robbery.jpg'
if (-not (Test-Path -LiteralPath $heroArt -PathType Leaf)) { throw "Visuel de fond introuvable : $heroArt" }
$resourceArgs += "/resource:$heroArt,NebulaHeroArt"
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
Write-Host "Release prête : $exe, $zenixAsset et $manifestPath"
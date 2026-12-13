$ErrorActionPreference = 'Stop'
$script:AppDataPath = Join-Path $env:LOCALAPPDATA 'NebulaLauncher'
$script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
try {
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    Add-Type -AssemblyName Microsoft.VisualBasic
} catch {
    $startupFailure = $_.ToString()
    try {
        New-Item -ItemType Directory -Path $script:AppDataPath -Force | Out-Null
        [System.IO.File]::AppendAllText((Join-Path $script:AppDataPath 'startup-errors.log'), ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + [Environment]::NewLine + 'Échec du chargement des assemblies de démarrage :' + [Environment]::NewLine + $startupFailure + [Environment]::NewLine), $script:Utf8NoBom)
    } catch { }
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        [void][System.Windows.Forms.MessageBox]::Show(('Nebula ne peut pas charger ses composants graphiques :' + [Environment]::NewLine + $startupFailure + [Environment]::NewLine + 'Journal : ' + (Join-Path $script:AppDataPath 'startup-errors.log')), 'Nebula Launcher', 'OK', 'Error')
    } catch { }
    exit 1
}

$script:AppDataPath = Join-Path $env:LOCALAPPDATA 'NebulaLauncher'
$script:ConfigPath = Join-Path $script:AppDataPath 'runtime-config.json'
$script:LegacyConfigPath = Join-Path $env:APPDATA 'app.skuza.vodka\launcher-config.json'
$script:RuntimeRoot = Join-Path $script:AppDataPath 'engine'
$script:ProfilePath = Join-Path $script:AppDataPath 'profiles.json'
$script:LocalConfigPath = Join-Path $script:AppDataPath 'nebula-local.json'
$script:ConfigBackupPath = Join-Path $script:AppDataPath 'config-backups'
$script:SaveBackupPath = Join-Path $script:AppDataPath 'save-backups'
$script:LogPath = Join-Path $script:AppDataPath 'logs'
$script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$script:Controls = @{}
$script:ZenixPackageSha256 = '__ZENIX_PACKAGE_SHA256__'
$script:ZenixAsiSha256 = '__ZENIX_ASI_SHA256__'
$script:ViceHookSha256 = '__VICEHOOK_SHA256__'
$script:NavButtons = @{}

function Read-VodkaConfig {
    New-Item -ItemType Directory -Path $script:AppDataPath -Force | Out-Null
    $sourceConfig = if (Test-Path -LiteralPath $script:ConfigPath) { $script:ConfigPath } elseif (Test-Path -LiteralPath $script:LegacyConfigPath) { $script:LegacyConfigPath } else { $null }
    $script:ConfigIsNewInstall = -not [bool]$sourceConfig
    if ($sourceConfig) {
        try { $script:Config = Get-Content -LiteralPath $sourceConfig -Raw | ConvertFrom-Json }
        catch {
            $script:Config = $null
            $script:ConfigLoadWarning = $_.Exception.Message
            if ($sourceConfig -eq $script:ConfigPath) {
                $corruptDir = Join-Path $script:AppDataPath 'config-backups'
                New-Item -ItemType Directory -Path $corruptDir -Force | Out-Null
                Copy-Item -LiteralPath $sourceConfig -Destination (Join-Path $corruptDir ('runtime-config-corrupt-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json'))
            }
        }
    } else { $script:Config = $null }

    if ($null -eq $script:Config) {
        $gameDir = Select-GameDirectory
        $dataDir = Join-Path $script:AppDataPath 'game-data'
        $script:Config = [pscustomobject]@{
            paths = [pscustomobject]@{ gameDir=$gameDir; dataDir=$dataDir; cacheDir=(Join-Path $script:AppDataPath 'cache'); bindings=(Join-Path $dataDir 'bindings.ini'); larpExe=(Join-Path $script:RuntimeRoot 'vodka.exe') }
        launch = [pscustomobject]@{ console='series-s'; resolution='default'; subrenderWorkers=5; asyncCompute=$false; lazyPipelines=$false; shaderPrepMode='balanced'; vsync=$false; allowTearing=$true; perfOverlay=$true; perfOverlayMode='medium'; autoMinimize=$true; ultrawide=$false; weatherFix=$false; skipIntro=$false; useMfgUnlocker=$false; dlssPreset='default'; rt='hardware' }
        }
    }
    if ($null -eq $script:Config.paths) { $script:Config | Add-Member -NotePropertyName paths -NotePropertyValue ([pscustomobject]@{}) -Force }
    if ($null -eq $script:Config.launch) { $script:Config | Add-Member -NotePropertyName launch -NotePropertyValue ([pscustomobject]@{}) -Force }
    $gameDir = [string]$script:Config.paths.gameDir
    if ([string]::IsNullOrWhiteSpace($gameDir) -or -not (Test-Path -LiteralPath (Join-Path $gameDir 'game_scarlett_master.exe'))) {
        $gameDir = Select-GameDirectory
        $script:Config.paths | Add-Member -NotePropertyName gameDir -NotePropertyValue $gameDir -Force
    }
    $dataDir = [string]$script:Config.paths.dataDir
    if ([string]::IsNullOrWhiteSpace($dataDir)) { $dataDir = Join-Path $script:AppDataPath 'game-data'; $script:Config.paths | Add-Member -NotePropertyName dataDir -NotePropertyValue $dataDir -Force }
    if ([string]::IsNullOrWhiteSpace([string]$script:Config.paths.cacheDir)) { $script:Config.paths | Add-Member -NotePropertyName cacheDir -NotePropertyValue (Join-Path $script:AppDataPath 'cache') -Force }
    if ([string]::IsNullOrWhiteSpace([string]$script:Config.paths.bindings)) { $script:Config.paths | Add-Member -NotePropertyName bindings -NotePropertyValue (Join-Path $dataDir 'bindings.ini') -Force }
    $launchDefaults = [ordered]@{ console='series-s'; resolution='default'; subrenderWorkers=5; asyncCompute=$false; lazyPipelines=$false; shaderPrepMode='balanced'; vsync=$false; allowTearing=$true; perfOverlay=$true; perfOverlayMode='medium'; autoMinimize=$true; ultrawide=$false; weatherFix=$false; skipIntro=$false; useMfgUnlocker=$false; dlssPreset='default'; rt='hardware' }
    foreach ($entry in $launchDefaults.GetEnumerator()) { if ($null -eq $script:Config.launch.PSObject.Properties[$entry.Key]) { $script:Config.launch | Add-Member -NotePropertyName $entry.Key -NotePropertyValue $entry.Value -Force } }
    if ([string]$script:Config.launch.dlssPreset -match '^[a-z]$') { $script:Config.launch.dlssPreset = ([string]$script:Config.launch.dlssPreset).ToUpperInvariant() }

    $script:CorePath = [string]$script:Config.paths.larpExe
    if ([string]::IsNullOrWhiteSpace($script:CorePath)) { $script:CorePath = Join-Path $script:RuntimeRoot 'vodka.exe' }
    if (-not (Test-Path -LiteralPath $script:CorePath -PathType Leaf)) {
        $script:CorePath = Install-NebulaRuntime
        $script:Config.paths | Add-Member -NotePropertyName larpExe -NotePropertyValue $script:CorePath -Force
    }
    $script:ConfigPath = Join-Path $script:AppDataPath 'runtime-config.json'
    Save-Json $script:ConfigPath $script:Config
    $script:CoreRoot = Split-Path -Parent $script:CorePath
    $script:ModsRoot = Join-Path $script:CoreRoot 'mods'
    $script:GameExe = Join-Path ([string]$script:Config.paths.gameDir) 'game_scarlett_master.exe'
    $script:SettingsPath = Join-Path $script:Config.paths.dataDir '7952987A\settings.ini'
    $script:SaveRoot = Join-Path $script:Config.paths.dataDir '7952987A\saves'
    $script:Ini = Read-Ini $script:SettingsPath
    $script:LocalSettings = [pscustomobject]@{modsEnabled=$true; modsDirectory=''}
    if(Test-Path -LiteralPath $script:LocalConfigPath) {
        try { $script:LocalSettings = Get-Content -LiteralPath $script:LocalConfigPath -Raw | ConvertFrom-Json } catch { }
    }
}

function Select-GameDirectory {
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Choisis le dossier de jeu contenant game_scarlett_master.exe. Nebula ne copie aucun fichier du jeu.'
    $dialog.ShowNewFolderButton = $false
    try {
        if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { throw 'Configuration annulée : choisis le dossier du jeu pour continuer.' }
        $selected = [string]$dialog.SelectedPath
        if (-not (Test-Path -LiteralPath (Join-Path $selected 'game_scarlett_master.exe') -PathType Leaf)) { throw 'Le dossier choisi ne contient pas game_scarlett_master.exe.' }
        return $selected
    } finally { $dialog.Dispose() }
}

function Get-FileSha256([string]$Path) {
    $stream = [System.IO.File]::OpenRead($Path)
    $algorithm = [System.Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($algorithm.ComputeHash($stream)).Replace('-','') }
    finally { $stream.Dispose(); $algorithm.Dispose() }
}

function Install-NebulaRuntime {
    $script:RuntimeInstallError = $null
    $script:RuntimeInstallPath = $null
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Nebula — préparation initiale'
    $form.Width = 560; $form.Height = 165; $form.StartPosition = 'CenterScreen'; $form.FormBorderStyle = 'FixedDialog'; $form.ControlBox = $false; $form.TopMost = $true
    $label = New-Object System.Windows.Forms.Label
    $label.Left = 22; $label.Top = 20; $label.Width = 500; $label.Height = 48
    $label.Text = 'Installation automatique du moteur et des runtimes vérifiés depuis leurs éditeurs. Cela peut prendre quelques minutes la première fois.'
    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Left = 22; $bar.Top = 82; $bar.Width = 500; $bar.Height = 20; $bar.Style = 'Marquee'; $bar.MarqueeAnimationSpeed = 24
    [void]$form.Controls.Add($label); [void]$form.Controls.Add($bar)
    $worker = New-Object System.ComponentModel.BackgroundWorker
    $work = {
        param($sender, $eventArgs)
        $stage = Join-Path ([IO.Path]::GetTempPath()) ('Nebula-runtime-' + [guid]::NewGuid().ToString('N'))
        try {
            $previousTls = [Net.ServicePointManager]::SecurityProtocol
            [Net.ServicePointManager]::SecurityProtocol = $previousTls -bor [Net.SecurityProtocolType]::Tls12
            New-Item -ItemType Directory -Path $stage -Force | Out-Null
            $headers = @{ 'User-Agent'='NebulaLauncher'; 'Accept'='application/vnd.github+json' }
            $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/skuza-oss/vodka/releases/latest' -Headers $headers -UseBasicParsing
            if ([string]$release.tag_name -notmatch '^v\d+\.\d+\.\d+(?:[-+][A-Za-z0-9.-]+)?$') { throw 'Numéro de version invalide dans la release officielle.' }
            $asset = @($release.assets | Where-Object name -EQ 'vodka-win64.zip' | Select-Object -First 1)[0]
            if (-not $asset) { throw 'La release officielle ne contient pas lʼarchive Windows x64.' }
            $digestText = [string]$asset.digest
            if ($digestText -notmatch '^sha256:([0-9a-fA-F]{64})$') { throw 'La release officielle ne fournit pas de SHA-256 vérifiable pour le moteur.' }
            $expectedHash = $Matches[1]
            if ([string]$asset.browser_download_url -notmatch '^https://github\.com/skuza-oss/vodka/releases/download/') { throw 'URL du moteur inattendue; téléchargement interrompu.' }
            $zipPath = Join-Path $stage 'vodka-win64.zip'
            Invoke-WebRequest -Uri ([string]$asset.browser_download_url) -OutFile $zipPath -UseBasicParsing
            $actual = Get-FileSha256 $zipPath
            if ($actual -ine $expectedHash) { throw 'La vérification SHA-256 du moteur VODKA a échoué.' }
            $extract = Join-Path $stage 'engine'
            Expand-Archive -LiteralPath $zipPath -DestinationPath $extract -Force
            $runner = Join-Path $extract 'vodka.exe'
            $runtimeScript = Join-Path $extract 'scripts\get-runtimes.ps1'
            if (-not (Test-Path -LiteralPath $runner -PathType Leaf) -or -not (Test-Path -LiteralPath $runtimeScript -PathType Leaf)) { throw 'Le paquet officiel est incomplet; aucune installation partielle ne sera conservée.' }
            $components = @('D3D12','FSR','SDL3')
            $gpu = Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)NVIDIA|RTX|AMD|Radeon|Intel.*Arc' } | Select-Object -First 1
            if ($gpu -and $gpu.Name -match '(?i)RTX\s*(20|30|40|50)\d{2}') { $components += @('DLSS','Streamline','MFG','XeSS') }
            elseif ($gpu -and $gpu.Name -match '(?i)AMD|Radeon|Intel.*Arc') { $components += 'XeSS' }
            & $runtimeScript -Destination $extract -Components $components
            $tag = [string]$release.tag_name
            $safeVersion = $tag -replace '[^A-Za-z0-9._-]',''
            $runtimeParent = $script:RuntimeRoot
            New-Item -ItemType Directory -Path $runtimeParent -Force | Out-Null
            $final = Join-Path $runtimeParent $safeVersion
            if (Test-Path -LiteralPath $final) { $final = Join-Path $runtimeParent ($safeVersion + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)) }
            Remove-Item -LiteralPath $zipPath -Force
            $vodkaUi = Join-Path $extract 'vodka-launcher.exe'
            if (Test-Path -LiteralPath $vodkaUi) { Remove-Item -LiteralPath $vodkaUi -Force }
            Move-Item -LiteralPath $extract -Destination $final
            $script:RuntimeInstallPath = Join-Path $final 'vodka.exe'
        } catch {
            $script:RuntimeInstallError = $_.Exception.Message
        } finally {
            if ($null -ne $previousTls) { [Net.ServicePointManager]::SecurityProtocol = $previousTls }
            if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
        }
        $eventArgs.Result = $script:RuntimeInstallPath
    }.GetNewClosure()
    $completed = {
        param($sender, $eventArgs)
        if ($eventArgs.Error) { $script:RuntimeInstallError = $eventArgs.Error.Exception.Message }
        $form.Close()
    }.GetNewClosure()
    $worker.add_DoWork($work); $worker.add_RunWorkerCompleted($completed)
    $shown = { param($sender,$eventArgs) $worker.RunWorkerAsync() }.GetNewClosure()
    $form.add_Shown($shown)
    [System.Windows.Forms.Application]::Run($form)
    $worker.Dispose(); $form.Dispose()
    if ($script:RuntimeInstallError) { throw "Préparation automatique impossible : $($script:RuntimeInstallError)" }
    if (-not (Test-Path -LiteralPath $script:RuntimeInstallPath -PathType Leaf)) { throw 'Le moteur téléchargé est introuvable après préparation.' }
    return [string]$script:RuntimeInstallPath
}

function Update-NebulaEngine {
    if ((Get-GameProcess).Count -gt 0) { Message 'Ferme le jeu avant de changer le moteur VODKA utilisé par Nebula.' 'Mise à jour VODKA' 'Warning'; return }
    try {
        $newCore = Install-NebulaRuntime
        $script:Config.paths | Add-Member -NotePropertyName larpExe -NotePropertyValue $newCore -Force
        Save-Json $script:ConfigPath $script:Config
        $versionFile = Join-Path (Split-Path -Parent $newCore) 'CHANGELOG.md'
        $newVersion = 'inconnue'
        if (Test-Path -LiteralPath $versionFile) {
            $first = Get-Content -LiteralPath $versionFile -TotalCount 8 | Where-Object { $_ -match '^##\s+\d+\.\d+\.\d+' } | Select-Object -First 1
            if ($first -match '^##\s+(\d+\.\d+\.\d+)') { $newVersion = $Matches[1] }
        }
        Message ('VODKA ' + $newVersion + ' est installé à côté du moteur précédent. Redémarre Nebula pour recharger ses fonctions. Les réglages du jeu, les sauvegardes et le cache restent dans leurs dossiers actuels.') 'Moteur VODKA mis à jour' 'Information'
    } catch { Message ('Mise à jour VODKA impossible : ' + $_.Exception.Message) 'Mise à jour VODKA' 'Error' }
}

function Ensure-XeMfgRuntime {
    param([string]$GpuName)
    $script:XeMfgStatus = 'XeMFG non requis pour le GPU détecté.'
    if ($GpuName -notmatch '(?i)RTX\s*(20|30|40|50)\d{2}') { return }

    $sourceRoot = Join-Path $script:CoreRoot 'xess'
    $targetRoot = Join-Path $script:CoreRoot 'mfg\RTXMFG-XeSS'
    $files = @(
        [pscustomobject]@{ Name='libxess_fg.dll'; Entry='bin/libxess_fg.dll'; Hash='EC5E0C65E075570C6EDE72618BB666D0BE0C2E10B2EA9762C0FE8CB8E375AB27' },
        [pscustomobject]@{ Name='libxell.dll'; Entry='bin/libxell.dll'; Hash='D2030DCD694FDA8F2EC7E044B13E6DB8F0B56D4BA9113A5EFAD334E3F3DED8C7' },
        [pscustomobject]@{ Name='LICENSE.txt'; Entry='LICENSE.txt'; Hash='784BE42C39A4A4D03CF85D88E15E59D75828FCA773CE45B8DBFFFBD7EAF208DF' }
    )
    $ready = $true
    foreach ($file in $files) {
        foreach ($folder in @($sourceRoot,$targetRoot)) {
            $path = Join-Path $folder $file.Name
            if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-FileSha256 $path) -ine $file.Hash) { $ready = $false }
        }
    }
    if ($ready) { $script:XeMfgStatus = 'XeMFG prêt — runtimes Intel vérifiés.'; return }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Nebula — préparation XeMFG'
    $form.Width = 560; $form.Height = 165; $form.StartPosition = 'CenterScreen'; $form.FormBorderStyle = 'FixedDialog'; $form.ControlBox = $false; $form.TopMost = $true
    $label = New-Object System.Windows.Forms.Label
    $label.Left = 22; $label.Top = 20; $label.Width = 500; $label.Height = 48
    $label.Text = 'Récupération des runtimes XeSS officiels manquants pour XeMFG. Vérification SHA-256 avant installation.'
    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Left = 22; $bar.Top = 82; $bar.Width = 500; $bar.Height = 20; $bar.Style = 'Marquee'; $bar.MarqueeAnimationSpeed = 24
    [void]$form.Controls.Add($label); [void]$form.Controls.Add($bar)
    $worker = New-Object System.ComponentModel.BackgroundWorker
    $sourceRootForWork = $sourceRoot; $targetRootForWork = $targetRoot
    $work = {
        param($sender,$eventArgs)
        $stage = Join-Path ([IO.Path]::GetTempPath()) ('Nebula-XeMFG-' + [guid]::NewGuid().ToString('N'))
        $archive = $null; $zip = $null; $previousTls = [Net.ServicePointManager]::SecurityProtocol
        try {
            [Net.ServicePointManager]::SecurityProtocol = $previousTls -bor [Net.SecurityProtocolType]::Tls12
            [IO.Directory]::CreateDirectory($stage) | Out-Null
            $expectedArchiveHash = '88B8A373F30E33F3558A77A93E634F11B8132FC3047EA1A8EDEEAD32B8471990'
            $stagedFiles = @{}
            $sourceVerified = $true
            foreach ($file in $files) {
                $sourceFile = Join-Path $sourceRootForWork $file.Name
                if (-not (Test-Path -LiteralPath $sourceFile -PathType Leaf) -or (Get-FileSha256 $sourceFile) -ine $file.Hash) { $sourceVerified = $false }
                else { $stagedFiles[$file.Name] = $sourceFile }
            }
            if (-not $sourceVerified) {
                $stagedFiles = @{}
                $archive = Join-Path $stage 'XeSS_SDK_3.0.2.zip'
                Invoke-WebRequest -Uri 'https://github.com/intel/xess/releases/download/v3.0.2/XeSS_SDK_3.0.2.zip' -OutFile $archive -UseBasicParsing
                if ((Get-FileSha256 $archive) -ine $expectedArchiveHash) { throw 'Lʼarchive XeSS officielle ne correspond pas à son empreinte attendue.' }
                Add-Type -AssemblyName System.IO.Compression.FileSystem
                $zip = [IO.Compression.ZipFile]::OpenRead($archive)
                foreach ($file in $files) {
                    $entry = $zip.GetEntry($file.Entry)
                    if (-not $entry) { throw "Fichier manquant dans lʼarchive Intel : $($file.Entry)" }
                    $staged = Join-Path $stage $file.Name
                    $inputStream = $entry.Open(); $outputStream = [IO.File]::Create($staged)
                    try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose(); $inputStream.Dispose() }
                    if ((Get-FileSha256 $staged) -ine $file.Hash) { throw "Lʼempreinte du fichier Intel $($file.Name) ne correspond pas." }
                    $stagedFiles[$file.Name] = $staged
                }
            }
            foreach ($folder in @($sourceRootForWork,$targetRootForWork)) {
                [IO.Directory]::CreateDirectory($folder) | Out-Null
                foreach ($file in $files) {
                    $target = Join-Path $folder $file.Name
                    $part = $target + '.' + [guid]::NewGuid().ToString('N') + '.part'
                    try {
                        [IO.File]::Copy($stagedFiles[$file.Name],$part)
                        if ([IO.File]::Exists($target)) { [IO.File]::Replace($part,$target,$null) } else { [IO.File]::Move($part,$target) }
                    } finally { [IO.File]::Delete($part) }
                }
            }
            $eventArgs.Result = [pscustomobject]@{ Success=$true; Message='XeMFG prêt — DLL Intel et licence vérifiées.' }
        } catch {
            $eventArgs.Result = [pscustomobject]@{ Success=$false; Message=('XeMFG indisponible : ' + $_.Exception.Message) }
        } finally {
            if ($zip) { $zip.Dispose() }
            [Net.ServicePointManager]::SecurityProtocol = $previousTls
            if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }.GetNewClosure()
    $completed = {
        param($sender,$eventArgs)
        if ($eventArgs.Error) { $script:XeMfgStatus = 'XeMFG indisponible : ' + $eventArgs.Error.Exception.Message }
        elseif ($eventArgs.Result) { $script:XeMfgStatus = [string]$eventArgs.Result.Message }
        $form.Close()
    }.GetNewClosure()
    $worker.add_DoWork($work); $worker.add_RunWorkerCompleted($completed)
    $shown = { param($sender,$eventArgs) $worker.RunWorkerAsync() }.GetNewClosure()
    $form.add_Shown($shown)
    [System.Windows.Forms.Application]::Run($form)
    $worker.Dispose(); $form.Dispose()
}

function Get-VodkaVersion {
    $changelog=Join-Path $script:CoreRoot 'CHANGELOG.md'
    if(Test-Path -LiteralPath $changelog){$first=Get-Content -LiteralPath $changelog -TotalCount 8 | Where-Object {$_ -match '^##\s+\d+\.\d+\.\d+'} | Select-Object -First 1;if($first -match '^##\s+(\d+\.\d+\.\d+)') {return $Matches[1]}}
    return 'inconnue'
}

function Get-HardwareProfile {
    $gpuName = 'Carte graphique non détectée'
    $cpuName = 'Processeur non détecté'
    $driverVersion = ''
    $vramGb = 0
    $ramGb = 0
    $cpuCores = 6
    $logicalProcessors = 12
    $displayWidth = 1920
    $displayHeight = 1080
    $gpuRows = @()
    try { $gpuRows = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop | Where-Object { $_.Name -and $_.Name -notmatch 'Microsoft Basic' }) } catch { }
    if ($gpuRows.Count -eq 0) { try { $gpuRows = @(Get-WmiObject -Class Win32_VideoController -ErrorAction Stop | Where-Object { $_.Name -and $_.Name -notmatch 'Microsoft Basic' }) } catch { } }
    $gpuRow = $gpuRows | Where-Object { $_.Name -match '(?i)NVIDIA|RTX' } | Select-Object -First 1
    if (-not $gpuRow) { $gpuRow = $gpuRows | Where-Object { $_.Name -match '(?i)AMD|Radeon|Arc' } | Select-Object -First 1 }
    if (-not $gpuRow) { $gpuRow = $gpuRows | Select-Object -First 1 }
    if ($gpuRow) { $gpuName = [string]$gpuRow.Name; $driverVersion = [string]$gpuRow.DriverVersion }
    try {
        $cpuRow = Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | Select-Object -First 1
        if ($cpuRow) { $cpuName = [string]$cpuRow.Name; if ($cpuRow.NumberOfCores -gt 0) { $cpuCores = [int]$cpuRow.NumberOfCores }; if ($cpuRow.NumberOfLogicalProcessors -gt 0) { $logicalProcessors = [int]$cpuRow.NumberOfLogicalProcessors } }
    } catch { try { $cpuRow = Get-WmiObject -Class Win32_Processor -ErrorAction Stop | Select-Object -First 1; if ($cpuRow) { $cpuName = [string]$cpuRow.Name; if ($cpuRow.NumberOfCores -gt 0) { $cpuCores = [int]$cpuRow.NumberOfCores }; if ($cpuRow.NumberOfLogicalProcessors -gt 0) { $logicalProcessors = [int]$cpuRow.NumberOfLogicalProcessors } } } catch { } }
    try { $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop; $ramGb = [int][Math]::Round(([double]$computer.TotalPhysicalMemory / 1GB)) } catch { }
    try { $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $displayWidth = [int]$bounds.Width; $displayHeight = [int]$bounds.Height } catch { }
    $smiPaths = @()
    try { $smiPaths += (Get-Command 'nvidia-smi.exe' -ErrorAction Stop).Source } catch { }
    $smiPaths += @((Join-Path $env:ProgramFiles 'NVIDIA Corporation\NVSMI\nvidia-smi.exe'),(Join-Path $env:WINDIR 'System32\nvidia-smi.exe'))
    foreach ($smiPath in $smiPaths | Select-Object -Unique) {
        if (-not (Test-Path -LiteralPath $smiPath)) { continue }
        try {
            $smiRow = & $smiPath --query-gpu=name,memory.total,driver_version --format=csv,noheader 2>$null | Select-Object -First 1
            if ($smiRow -match '^\s*(.+?),\s*(\d+)\s*MiB,\s*(.+?)\s*$') { $gpuName = $Matches[1].Trim(); $vramGb = [int][Math]::Round(([double]$Matches[2] / 1024)); $driverVersion = $Matches[3].Trim(); break }
        } catch { }
    }
    if ($vramGb -eq 0 -and $gpuRow) {
        # Display driver registry values retain the full memory size on cards where WMI truncates AdapterRAM.
        $displayClass = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
        $pnpId = [string]$gpuRow.PNPDeviceID
        try {
            foreach ($adapterKey in Get-ChildItem -LiteralPath $displayClass -ErrorAction Stop | Where-Object { $_.PSChildName -match '^\d{4}$' }) {
                $adapterInfo = Get-ItemProperty -LiteralPath $adapterKey.PSPath -ErrorAction SilentlyContinue
                if (-not $adapterInfo) { continue }
                $matchingId = [string]$adapterInfo.MatchingDeviceId
                $driverDesc = [string]$adapterInfo.DriverDesc
                $sameAdapter = ($matchingId -and $pnpId.StartsWith($matchingId,[StringComparison]::OrdinalIgnoreCase)) -or ($driverDesc -and $driverDesc -eq $gpuName)
                if (-not $sameAdapter) { continue }
                $registryBytes = $adapterInfo.'HardwareInformation.qwMemorySize'
                if ($registryBytes -is [byte[]] -and $registryBytes.Length -ge 8) { $registryBytes = [BitConverter]::ToUInt64($registryBytes,0) }
                if (-not $registryBytes) { $registryBytes = $adapterInfo.'HardwareInformation.MemorySize' }
                $registryBytes = [long]$registryBytes
                if ($registryBytes -ge 1GB -and $registryBytes -le 128GB) { $vramGb = [int][Math]::Round($registryBytes / 1GB); break }
            }
        } catch { }
    }
    if ($vramGb -eq 0 -and $gpuRow) {
        # AdapterRAM is 32-bit on this WMI class and can truncate cards with 4+ GiB.
        $adapterBytes = 0L
        try { $adapterBytes = [long]$gpuRow.AdapterRAM } catch { }
        if ($adapterBytes -gt 0 -and $adapterBytes -lt 4GB) { $vramGb = [int][Math]::Round($adapterBytes / 1GB) }
    }
    if ($vramGb -eq 0) {
        $vramModels = @(
            @{ Pattern='(?i)RTX\s*5090'; Gb=32 }, @{ Pattern='(?i)RTX\s*5080'; Gb=16 }, @{ Pattern='(?i)RTX\s*5070\s*Ti'; Gb=16 }, @{ Pattern='(?i)RTX\s*5070'; Gb=12 },
            @{ Pattern='(?i)RTX\s*5060\s*Ti.*16\s*GB'; Gb=16 }, @{ Pattern='(?i)RTX\s*5060\s*Ti'; Gb=8 }, @{ Pattern='(?i)RTX\s*(5060|5050)'; Gb=8 },
            @{ Pattern='(?i)RTX\s*4090'; Gb=24 }, @{ Pattern='(?i)RTX\s*(4080\s*Super|4080)'; Gb=16 }, @{ Pattern='(?i)RTX\s*4070\s*Ti\s*Super'; Gb=16 }, @{ Pattern='(?i)RTX\s*(4070\s*Ti|4070\s*Super|4070)'; Gb=12 }, @{ Pattern='(?i)RTX\s*4060\s*Ti.*16\s*GB'; Gb=16 }, @{ Pattern='(?i)RTX\s*4060\s*Ti'; Gb=8 }, @{ Pattern='(?i)RTX\s*4060'; Gb=8 },
            @{ Pattern='(?i)RTX\s*3090'; Gb=24 }, @{ Pattern='(?i)RTX\s*3080\s*Ti'; Gb=12 }, @{ Pattern='(?i)RTX\s*3080\s*12\s*GB'; Gb=12 }, @{ Pattern='(?i)RTX\s*3080'; Gb=10 }, @{ Pattern='(?i)RTX\s*(3070\s*Ti|3070|3060\s*Ti)'; Gb=8 }, @{ Pattern='(?i)RTX\s*3060.*8\s*GB'; Gb=8 }, @{ Pattern='(?i)RTX\s*3060'; Gb=12 }, @{ Pattern='(?i)RTX\s*3050'; Gb=8 },
            @{ Pattern='(?i)RX\s*9070\s*XT'; Gb=16 }, @{ Pattern='(?i)RX\s*9070'; Gb=16 }, @{ Pattern='(?i)RX\s*9060\s*XT.*8\s*GB'; Gb=8 }, @{ Pattern='(?i)RX\s*9060\s*XT'; Gb=16 },
            @{ Pattern='(?i)RX\s*7900\s*XTX'; Gb=24 }, @{ Pattern='(?i)RX\s*7900\s*XT'; Gb=20 }, @{ Pattern='(?i)RX\s*(7900\s*GRE|7800\s*XT|7600\s*XT)'; Gb=16 }, @{ Pattern='(?i)RX\s*7700\s*XT'; Gb=12 }, @{ Pattern='(?i)RX\s*7600'; Gb=8 },
            @{ Pattern='(?i)RX\s*(6750\s*XT|6700\s*XT)'; Gb=12 }, @{ Pattern='(?i)RX\s*6700'; Gb=10 }, @{ Pattern='(?i)RX\s*(6650\s*XT|6600\s*XT|6600)'; Gb=8 }, @{ Pattern='(?i)RX\s*(6500\s*XT|6400)'; Gb=4 },
            @{ Pattern='(?i)ARC\s*B580'; Gb=12 }, @{ Pattern='(?i)ARC\s*B570'; Gb=10 }, @{ Pattern='(?i)ARC\s*A770'; Gb=16 }, @{ Pattern='(?i)ARC\s*(A750|A580)'; Gb=8 }, @{ Pattern='(?i)ARC\s*A380'; Gb=6 }
        )
        foreach ($model in $vramModels) { if ($gpuName -match $model.Pattern) { $vramGb = [int]$model.Gb; break } }
    }
    $isRtx50 = $gpuName -match '(?i)RTX\s*50\d{2}'
    $isRtx40 = $gpuName -match '(?i)RTX\s*40\d{2}'
    $isRtx30 = $gpuName -match '(?i)RTX\s*30\d{2}'
    $isRtx20 = $gpuName -match '(?i)RTX\s*20\d{2}'
    $isNvidiaRtx = $gpuName -match '(?i)RTX\s*\d{4}'
    $isRadeon = $gpuName -match '(?i)AMD|Radeon'
    $isRadeonRdna2Plus = [bool]($isRadeon -and $gpuName -match '(?i)RX\s*(6|7|9)\d{3}')
    $vodkaVersionParsed = [version]'0.0.0'
    $vodkaSupportsRadeon = [bool]([version]::TryParse([string]$script:VodkaVersion,[ref]$vodkaVersionParsed) -and $vodkaVersionParsed -ge [version]'0.7.0')
    $target3070Profile = [bool]($gpuName -match '(?i)RTX\s*3070(?:\D|$)' -and $vramGb -eq 8 -and $ramGb -ge 32 -and $cpuName -match '(?i)Ryzen\s+7\s+5800X')
    $hasMfgUnlocker = Test-Path -LiteralPath (Join-Path $script:CoreRoot 'mfg\MFGUnlocker.dll')
    $nativeMfg = [bool]$isRtx50
    $mfgUnlockerAvailable = [bool]($hasMfgUnlocker -and ($isRtx20 -or $isRtx30 -or $isRtx40))
    $useMfgUnlocker = $mfgUnlockerAvailable
    # Keep third-party MFG opt-in on RTX 30 generally; enable 2x only for the verified 3070 target profile.
    if ($isRtx30) { $useMfgUnlocker = [bool]($target3070Profile -and $mfgUnlockerAvailable) }
    $hasStreamline = Test-Path -LiteralPath (Join-Path $script:CoreRoot 'streamline')
    $hasFsr = Test-Path -LiteralPath (Join-Path $script:CoreRoot 'fsr')
    $hasXeSsfG = (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'xess\libxess_fg.dll')) -and (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'xess\libxell.dll'))
    if ($nativeMfg -and $hasStreamline) { $frameGeneration = '2x' }
    elseif ($hasStreamline -and $isRtx40) { $frameGeneration = '2x' }
    elseif ($hasStreamline -and $useMfgUnlocker) { $frameGeneration = '2x' }
    else { $frameGeneration = 'off' }
    if ($vramGb -ge 16 -and $displayWidth -ge 3840 -and $displayHeight -ge 2160) { $resolution = '3840x2160' }
    elseif ($vramGb -ge 8 -and $displayWidth -ge 2560 -and $displayHeight -ge 1440) { $resolution = '2560x1440' }
    else { $resolution = '1920x1080' }
    $upscalerMode = if ($resolution -eq '3840x2160') { 'performance' } else { 'quality' }
    if ($cpuCores -ge 12) { $workers = 8 } elseif ($cpuCores -ge 8) { $workers = 7 } elseif ($cpuCores -ge 6) { $workers = 5 } else { $workers = 5 }
    $textureDetail = if ($vramGb -eq 0 -or $vramGb -le 8) { '1 level down' } else { 'default' }
    $hasDlss = Test-Path -LiteralPath (Join-Path $script:CoreRoot 'dlss')
    if ($isNvidiaRtx -and $hasDlss) { $preferredUpscaler = 'dlss' }
    elseif ($isRadeon -and $hasFsr) { $preferredUpscaler = 'fsr' }
    elseif ($hasFsr) { $preferredUpscaler = 'fsr' }
    else { $preferredUpscaler = 'default' }
    $vramLabel = if ($vramGb -gt 0) { "$vramGb GB" } else { 'VRAM inconnue' }
    $ramLabel = if ($ramGb -gt 0) { "$ramGb GB RAM" } else { 'RAM inconnue' }
    $summary = "$gpuName / $vramLabel • $cpuName • $ramLabel • Frame Generation $frameGeneration"
    if ($nativeMfg -and $hasStreamline) { $featureNote = 'RTX 50 : DLSS natif; 2× conseillé par défaut. Les multiplicateurs supérieurs augmentent les images générées, pas le rythme de rendu réel.' }
    elseif ($isRtx30 -and $useMfgUnlocker -and $hasStreamline) { $featureNote = 'RTX 30 : DLSS SR; Frame Generation 2× via Unlocker uniquement avec XeMFG vérifié. Le modèle K reste le choix léger; le profil RTX 3070 vise 60 FPS natifs et FG 2×, soit 120 affichés au mieux si 60 natifs sont tenus, pas 120 FPS calculés.' }
    elseif ($isRtx30) { $featureNote = 'RTX 30 : DLSS SR; M/L peuvent coûter davantage sans FP8. Le modèle K offre un bon équilibre; FG tierce reste désactivée par défaut.' }
    elseif ($isRtx40 -and $useMfgUnlocker -and $hasStreamline) { $featureNote = 'RTX 40 : DLSS SR et FG 2×; les options Unlocker sont limitées aux runtimes vérifiés.' }
    elseif ($isRtx40 -and $hasStreamline) { $featureNote = 'RTX 40 : DLSS SR et FG 2×. Auto laisse VODKA et le pilote choisir selon le mode de rendu.' }
    elseif ($isNvidiaRtx -and ($hasFsr -or $hasXeSsfG)) { $featureNote = 'RTX : FSR/XeSS Frame Generation 2× est disponible en option avec les runtimes; le profil laisse cette génération désactivée par défaut.' }
    elseif ($isRadeonRdna2Plus -and $vodkaSupportsRadeon) { $featureNote = 'Radeon RDNA 2+ avec VODKA 0.7+ : prise en charge expérimentale. FSR est le profil par défaut; FG FSR/XeSS 2× reste optionnelle et dépend des runtimes.' }
    elseif ($isRadeon) { $featureNote = 'Support Radeon expérimental dans VODKA 0.7+ pour RX 6000/7000/9000; cette carte ou cette version n''est pas confirmée. Utilise FSR/Auto et garde la Frame Generation désactivée.' }
    elseif (($isRtx50 -or $isRtx40 -or $isRtx30) -and -not $hasStreamline) { $featureNote = 'Streamline manque : Frame Generation désactivée; DLSS Super Resolution reste disponible si son runtime est installé.' }
    else { $featureNote = 'Profil prudent basé sur le matériel détecté; les fonctions non confirmées restent désactivées.' }
    $preferredFrameGenerator = if ($isRadeon -and $hasFsr) { 'fsr' } elseif ($isNvidiaRtx -and $hasStreamline) { 'dlss' } elseif ($isRadeon -and $hasXeSsfG) { 'xess' } elseif ($hasFsr) { 'fsr' } else { 'dlss' }
    $radeonFrameGeneration = [bool]($isRadeonRdna2Plus -and $vodkaSupportsRadeon -and ($hasFsr -or $hasXeSsfG))
    return [pscustomobject]@{
        GpuName=$gpuName; VramGb=$vramGb; DriverVersion=$driverVersion; CpuName=$cpuName; CpuCores=$cpuCores; LogicalProcessors=$logicalProcessors; DisplayWidth=$displayWidth; DisplayHeight=$displayHeight; CompileJobs=[int][Math]::Max(2,[Math]::Min(24,[Math]::Round($logicalProcessors * 0.75))); RamGb=$ramGb
        Resolution=$resolution; FrameGeneration=$frameGeneration; FrameRate='60'; UpscalerMode=$upscalerMode; TextureDetail=$textureDetail
        Workers=$workers; RayTracing='hardware'; NativeMfg=$nativeMfg; IsNvidiaRtx=$isNvidiaRtx; IsRadeon=$isRadeon; IsRadeonRdna2Plus=$isRadeonRdna2Plus; SupportsRadeonCore=$vodkaSupportsRadeon; IsRtx20=$isRtx20; IsRtx30=$isRtx30; IsRtx40=$isRtx40; IsRtx50=$isRtx50; IsTarget3070Profile=$target3070Profile; HasDlss=$hasDlss; HasStreamline=$hasStreamline; HasFsr=$hasFsr; HasXeSsfG=$hasXeSsfG; MfgUnlockerAvailable=$mfgUnlockerAvailable; SupportsFrameGeneration=[bool](($hasStreamline -and ($nativeMfg -or $isRtx40 -or $mfgUnlockerAvailable)) -or $radeonFrameGeneration -or $hasFsr); PreferredUpscaler=$preferredUpscaler; PreferredFrameGenerator=$preferredFrameGenerator; DlssPreset=$(if($isRtx20 -or $isRtx30){'K'}else{'default'})
        MaxFrameGeneration=$(if($hasStreamline -and $nativeMfg){'6x'}elseif($hasStreamline -and $mfgUnlockerAvailable){'4x'}elseif($hasStreamline -and $isRtx40){'2x'}elseif($radeonFrameGeneration -or $hasFsr){'2x'}else{'off'}); UseMfgUnlocker=$useMfgUnlocker; Summary=$summary; FeatureNote=$featureNote
    }
}

function Read-Ini([string]$Path) {
    $map = @{}
    if (-not (Test-Path -LiteralPath $Path)) { return $map }
    $section = ''
    foreach ($line in (Get-Content -LiteralPath $Path)) {
        if ($line -match '^\s*\[([^\]]+)\]') { $section = $Matches[1].Trim().ToLowerInvariant(); continue }
        if ($section -eq 'picture' -and $line -match '^\s*([^;#][^=]*?)\s*=\s*(.*?)\s*$') {
            $map[$Matches[1].Trim().ToLowerInvariant()] = $Matches[2].Trim()
        }
    }
    return $map
}

function Write-PictureIni([hashtable]$Values) {
    $lines = @()
    if (Test-Path -LiteralPath $script:SettingsPath) { $lines = @(Get-Content -LiteralPath $script:SettingsPath) }
    $out = New-Object 'System.Collections.Generic.List[string]'
    $section = ''
    $hasPicture = $false
    $done = @{}
    foreach ($line in $lines) {
        if ($line -match '^\s*\[([^\]]+)\]') {
            $nextSection = $Matches[1].Trim().ToLowerInvariant()
            if ($section -eq 'picture' -and $nextSection -ne 'picture') {
                foreach ($key in $Values.Keys) { if (-not $done.ContainsKey($key)) { $out.Add(('{0} = {1}' -f $key,$Values[$key])); $done[$key] = $true } }
            }
            $section = $nextSection
            if ($section -eq 'picture') { $hasPicture = $true }
            $out.Add($line)
            continue
        }
        if ($section -eq 'picture' -and $line -match '^\s*([^;#][^=]*?)\s*=') {
            $key = $Matches[1].Trim().ToLowerInvariant()
            if ($Values.ContainsKey($key)) {
                $out.Add(('{0} = {1}' -f $key,$Values[$key]))
                $done[$key] = $true
                continue
            }
        }
        $out.Add($line)
    }
    if (-not $hasPicture) {
        if ($out.Count -gt 0) { $out.Add('') }
        $out.Add('[picture]')
        foreach ($key in $Values.Keys) { if (-not $done.ContainsKey($key)) { $out.Add(('{0} = {1}' -f $key,$Values[$key])); $done[$key] = $true } }
    } elseif ($section -eq 'picture') {
        foreach ($key in $Values.Keys) { if (-not $done.ContainsKey($key)) { $out.Add(('{0} = {1}' -f $key,$Values[$key])); $done[$key] = $true } }
    }
    $parent = Split-Path -Parent $script:SettingsPath
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    [System.IO.File]::WriteAllText($script:SettingsPath,($out -join [Environment]::NewLine) + [Environment]::NewLine,$script:Utf8NoBom)
}

function Save-Json([string]$Path,$Object) {
    [System.IO.File]::WriteAllText($Path,($Object | ConvertTo-Json -Depth 60),$script:Utf8NoBom)
}

function Get-GameProcess {
    @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^(vodka|game_scarlett_master|gta6)$' })
}

$script:ColorMap = @{
    '#101B2A'='#17111C'; '#111B2A'='#1A1420'; '#111E2B'='#1C1421'; '#0A1421'='#15101C'; '#0A1420'='#15101C'; '#0A1320'='#15101C'; '#0B1421'='#17111D'; '#0B1420'='#17111D'; '#142031'='#201824'; '#142338'='#241427'; '#14283A'='#2A1728'; '#101827'='#17101C'; '#101A28'='#17101C'; '#10243C'='#211227'; '#0C1A2A'='#17101D'; '#0B1B2A'='#160B1B'; '#080F1A'='#0C0810'; '#07101C'='#0B0711'; '#07101A'='#0B0711'; '#0D1725'='#170D1C'; '#131326'='#271122'; '#1A2030'='#211725'; '#172A3B'='#29192D'; '#1D5362'='#A62D64'; '#26384B'='#423149'; '#263A4D'='#423149'; '#2B3C4F'='#423149'; '#34485C'='#503A54'; '#2A3A4B'='#49354D'; '#1D2D3E'='#3D2A42'; '#2C4054'='#493249'; '#17283A'='#3A2439'; '#1B2B3C'='#3C263B'; '#3A938B'='#D84890'; '#397D7A'='#D84890'; '#3C9C91'='#F55DA4'; '#17484A'='#702343'; '#193943'='#54213E'; '#154445'='#48203A'; '#161E2B'='#241523'; '#503141'='#6E3150'; '#2A1D2A'='#3B1A2A'; '#483454'='#572A51'; '#743A67'='#8E3974'; '#326F83'='#6A3167'; '#00743A'='#8E3974';
    '#58DCC8'='#FF65A8'; '#60DFCE'='#FF73B7'; '#8AF0DE'='#FFABD0'; '#7BE6D6'='#FF8FC4'; '#68E8D6'='#FF5FA2'; '#69D8D0'='#FF5FA2'; '#68DCD0'='#FF6AAE'; '#56D6D0'='#FF61A7'; '#79EFDC'='#FFB3D2'; '#79C1B5'='#FB7FB4'; '#8BD7D0'='#FFB4D3'; '#74AAA9'='#B06D8F'; '#42D5C2'='#FF5FA2'; '#84D9C9'='#FF85BE'; '#6EDBCB'='#FF7AB6'; '#6FE0C8'='#FF82BA'; '#75DACA'='#FF99C7'; '#87DCCD'='#FF91C4'; '#61DCC9'='#FF7EB8'; '#7C91A6'='#B7A5B6'; '#62778D'='#A08FA5'; '#61758A'='#A08FA5'; '#73869A'='#A998A8'; '#8294A7'='#A998A8'; '#8596A8'='#A998A8'; '#899BAD'='#AE9BAE'; '#91A5B8'='#B6A5B5'; '#95A6B8'='#B7A7B7'; '#A6B7C7'='#C0AFC0'; '#A8B7C6'='#BDAEBC'; '#A8B7C7'='#BDAEBC'; '#A9B8C6'='#C2B2C1'; '#AAB8C6'='#C2B2C1'; '#AFC2D2'='#CDBBCC'; '#B6C5D2'='#D1C0CF'; '#B8C8D6'='#D0BFCE'; '#B9C9D6'='#D1C2D0'; '#BBC8D6'='#D0C0CE'; '#C0CCD8'='#DDCAD8'; '#C1CEDA'='#DDCAD8'; '#C5D0DC'='#DDCDD9'; '#D1A889'='#E7A8BF'; '#D5E0EA'='#E7DDE6'; '#D7E2EC'='#F0E5EF'; '#E1E9F1'='#F6EDF5'; '#E1EAF2'='#F6EDF5'; '#E4FFF8'='#FFF2FA'; '#E5EDF5'='#F7F1F6'; '#E7EDF5'='#F7F1F6'; '#E8F0F7'='#F4ECF3'; '#EDF4FA'='#F7EFF6'; '#EEF4FA'='#F7EFF6'; '#F0F5F9'='#FFF7FC'; '#F1F6FA'='#FFF7FC'; '#F3F7FB'='#FFF7FC'; '#F4F7FB'='#FFF7FC'; '#FFBF98'='#FF9BBA'; '#FFBD96'='#FF9BBA'; '#FF9D8F'='#FF6D96'; '#FFD18D'='#F6B1D0';
}

# Convert the previous warm neon palette into the quieter graphite, cyan and violet system.
# This keeps existing page code and its contrast while refreshing every page consistently.
$script:ModernColorMap = @{
    '#0B0711'='#0B111A'; '#0C0810'='#0C111A'; '#15101C'='#101722'; '#160B1B'='#101620';
    '#170D1C'='#121A27'; '#17101C'='#121A26'; '#17101D'='#121A26'; '#17111C'='#121A27'; '#17111D'='#121A27';
    '#1A1420'='#171F2C'; '#1C1421'='#192231'; '#201824'='#1D2634'; '#211227'='#1E2434'; '#211725'='#1E2735';
    '#241427'='#20283A'; '#241523'='#202935'; '#271122'='#222941'; '#29192D'='#273247'; '#2A1728'='#273044';
    '#3A2439'='#263348'; '#3B1A2A'='#2B2F48'; '#3C263B'='#2A354B'; '#3D2A42'='#2D3C53'; '#423149'='#34445C';
    '#48203A'='#303C5A'; '#493249'='#35465E'; '#49354D'='#384760'; '#503A54'='#414D69'; '#54213E'='#37445E';
    '#572A51'='#414D69'; '#6A3167'='#6263A8'; '#6E3150'='#5D536A'; '#702343'='#454B6D'; '#8E3974'='#706CB5';
    '#A62D64'='#B56287'; '#D84890'='#62D8C8'; '#F55DA4'='#8B83FF';
    '#FF65A8'='#62D8C8'; '#FF73B7'='#78E0D3'; '#FFABD0'='#B4F1E8'; '#FF8FC4'='#8AE5D9'; '#FF5FA2'='#62D8C8';
    '#FF6AAE'='#66D9CC'; '#FF61A7'='#62D8C8'; '#FFB3D2'='#B4F1E8'; '#FB7FB4'='#9B8BFF'; '#FFB4D3'='#B4F1E8';
    '#B06D8F'='#A7B3C5'; '#FF85BE'='#8B83FF'; '#FF7AB6'='#7F80F2'; '#FF82BA'='#8887F7'; '#FF99C7'='#A8ABFF';
    '#FF91C4'='#A3A8FF'; '#FF7EB8'='#8B83FF'; '#B7A5B6'='#A7B3C5'; '#A08FA5'='#929FB2'; '#A998A8'='#A0ADBF';
    '#AE9BAE'='#A6B2C4'; '#B6A5B5'='#B2BECE'; '#B7A7B7'='#B2BECE'; '#C0AFC0'='#C0CAD7'; '#BDAEBC'='#BBC6D3';
    '#C2B2C1'='#C0CAD7'; '#CDBBCC'='#C8D2DE'; '#D1C0CF'='#CCD6E0'; '#D0BFCE'='#CBD5E0'; '#D1C2D0'='#CCD6E0';
    '#D0C0CE'='#CBD5E0'; '#DDCAD8'='#D8E0E9'; '#DDCDD9'='#D8E0E9'; '#E7A8BF'='#E6B9C9'; '#E7DDE6'='#E3E9F0';
    '#F0E5EF'='#EFF3F7'; '#F6EDF5'='#F3F6FA'; '#FFF2FA'='#F5F7FB'; '#F7F1F6'='#F3F6FA'; '#F4ECF3'='#F0F4F8';
    '#F7EFF6'='#F3F6FA'; '#FFF7FC'='#F8FAFC'; '#FF9BBA'='#F0A5B8'; '#FF6D96'='#EA7694'; '#F6B1D0'='#EDB7CA'
}

function Brush([string]$Color) {
    if ($script:ColorMap.ContainsKey($Color)) { $Color = $script:ColorMap[$Color] }
    if ($script:ModernColorMap.ContainsKey($Color)) { $Color = $script:ModernColorMap[$Color] }
    $converter=New-Object System.Windows.Media.BrushConverter
    return $converter.ConvertFromString($Color)
}

function Txt([string]$Text,[double]$Size=13,[string]$Color='#E5EDF5',[string]$Weight='Normal') {
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = $Text; $t.FontSize = $Size; $t.Foreground = Brush $Color
    switch($Weight) {
        'Bold' { $t.FontWeight = [System.Windows.FontWeights]::Bold }
        'SemiBold' { $t.FontWeight = [System.Windows.FontWeights]::SemiBold }
        default { $t.FontWeight = [System.Windows.FontWeights]::Normal }
    }
    $t.FontFamily = [System.Windows.Media.FontFamily]::new('Segoe UI')
    $t.TextWrapping = 'Wrap'
    return $t
}

function Panel([double]$Padding=20) {
    $b = New-Object System.Windows.Controls.Border
    $b.CornerRadius = [System.Windows.CornerRadius]::new(14)
    $b.Padding = [System.Windows.Thickness]::new($Padding)
    $b.Margin = [System.Windows.Thickness]::new(0,0,12,12)
    $b.Background = Brush '#101B2A'; $b.BorderBrush = Brush '#26384B'; $b.BorderThickness = [System.Windows.Thickness]::new(1)
    return $b
}

function Button([string]$Label,[scriptblock]$Click,[bool]$Primary=$false) {
    $b = New-Object System.Windows.Controls.Button
    $b.Content = $Label; $b.Padding = [System.Windows.Thickness]::new(16,10,16,10)
    $b.Margin = [System.Windows.Thickness]::new(0,0,9,8); $b.BorderThickness = [System.Windows.Thickness]::new(1)
    $b.Background = Brush $(if($Primary){'#17484A'}else{'#142031'})
    $b.BorderBrush = Brush $(if($Primary){'#3C9C91'}else{'#2A3A4B'})
    $b.Foreground = Brush $(if($Primary){'#E4FFF8'}else{'#D7E2EC'})
    $b.FontWeight = [System.Windows.FontWeights]::SemiBold; $b.Cursor = [System.Windows.Input.Cursors]::Hand
    $b.MinHeight=40; $b.FocusVisualStyle=$null
    if ($null -eq $script:ModernButtonTemplate) {
        $template = @'
<ControlTemplate xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="{x:Type Button}">
  <Border x:Name="Chrome" CornerRadius="9" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" SnapsToDevicePixels="True">
    <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="{TemplateBinding VerticalContentAlignment}" Margin="{TemplateBinding Padding}" RecognizesAccessKey="True"/>
  </Border>
  <ControlTemplate.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Chrome" Property="Opacity" Value="0.88"/></Trigger>
    <Trigger Property="IsPressed" Value="True"><Setter TargetName="Chrome" Property="Opacity" Value="0.72"/></Trigger>
    <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Chrome" Property="Opacity" Value="0.45"/></Trigger>
  </ControlTemplate.Triggers>
</ControlTemplate>
'@
        $script:ModernButtonTemplate = [System.Windows.Markup.XamlReader]::Parse($template)
    }
    $b.Template=$script:ModernButtonTemplate
    $handler = {
        try { & $Click }
        catch {
            $detail = $_.Exception.Message
            try {
                New-Item -ItemType Directory -Path $script:LogPath -Force | Out-Null
                $entry = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $_.ToString() + [Environment]::NewLine
                [System.IO.File]::AppendAllText((Join-Path $script:LogPath 'ui-errors.log'),$entry,$script:Utf8NoBom)
            } catch { }
            Message ("Cette action a échoué : " + $detail) 'Action échouée' 'Error'
        }
    }.GetNewClosure()
    $b.Add_Click($handler)
    return $b
}

function Style-ComboItem($Item) {
    $Item.Background = Brush '#111B2A'
    $Item.Foreground = Brush '#EDF4FA'
    $Item.Padding = [System.Windows.Thickness]::new(9,6,9,6)
    return $Item
}

function ComboRow([string]$Key,[string]$Label,[string]$Hint,[array]$Options) {
    $grid = New-Object System.Windows.Controls.Grid; $grid.Margin = [System.Windows.Thickness]::new(0,9,0,9)
    $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star)
    $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::new(225)
    [void]$grid.ColumnDefinitions.Add($c1); [void]$grid.ColumnDefinitions.Add($c2)
    $text = New-Object System.Windows.Controls.StackPanel
    [void]$text.Children.Add((Txt $Label 12 '#E1E9F1' 'SemiBold'))
    [void]$text.Children.Add((Txt $Hint 10 '#8294A7'))
    [void]$grid.Children.Add($text)
    $combo = New-Object System.Windows.Controls.ComboBox; $combo.Height = 39; $combo.VerticalContentAlignment = 'Center'
    $combo.Padding = [System.Windows.Thickness]::new(10,4,10,4); $combo.FontSize=12; $combo.FontWeight=[System.Windows.FontWeights]::SemiBold
    $combo.Background = Brush '#0A1421'; $combo.Foreground = Brush '#E8F0F7'; $combo.BorderBrush = Brush '#34485C'
    foreach($pair in $Options) { $item = New-Object System.Windows.Controls.ComboBoxItem; $item.Content=$pair[0]; $item.Tag=[string]$pair[1]; $item=Style-ComboItem $item; [void]$combo.Items.Add($item) }
    if ($Key -in @('console','resolution','subrenderWorkers','dlssPreset','perfOverlayMode')) { $value = [string]$script:Config.launch.$Key }
    else { $value = [string]$script:Ini[$Key.ToLowerInvariant()] }
    if ([string]::IsNullOrWhiteSpace($value)) { $value = 'default' }
    if ($Key -eq 'subrenderWorkers' -and [string]::IsNullOrWhiteSpace([string]$script:Config.launch.subrenderWorkers)) { $value = '8' }
    Select-Combo $combo $value
    [System.Windows.Controls.Grid]::SetColumn($combo,1); [void]$grid.Children.Add($combo)
    $script:Controls[$Key]=$combo
    return $grid
}

function Select-Combo($Combo,[string]$Value) {
    foreach($item in $Combo.Items) { if([string]$item.Tag -eq $Value) { $Combo.SelectedItem=$item; return } }
    if ($Combo.Items.Count -gt 0) { $Combo.SelectedIndex=0 }
}

function Get-ComboValue($Combo) {
    if ($null -eq $Combo -or $null -eq $Combo.SelectedItem) { return '' }
    if ($null -ne $Combo.SelectedItem.Tag) { return [string]$Combo.SelectedItem.Tag }
    return [string]$Combo.SelectedItem.Content
}

function Set-DrivingPreset([switch]$Quiet) {
    $hw = $script:HardwareProfile
    $modelPreset = [string]$hw.DlssPreset
    if ([string]::IsNullOrWhiteSpace($modelPreset)) { $modelPreset = 'default' }
    if ($null -eq $script:Config.launch.PSObject.Properties['dlssPreset']) { $script:Config.launch | Add-Member -NotePropertyName dlssPreset -NotePropertyValue $modelPreset -Force }
    else { $script:Config.launch.dlssPreset = $modelPreset }
    if($script:Controls.ContainsKey('dlssPreset')) { Select-Combo $script:Controls['dlssPreset'] $modelPreset }
    if($script:Controls.ContainsKey('frame_generator')) { Select-Combo $script:Controls['frame_generator'] ([string]$hw.PreferredFrameGenerator) }
    if($script:Controls.ContainsKey('frame_generation')) { Select-Combo $script:Controls['frame_generation'] ([string]$hw.FrameGeneration) }
    if($hw.IsRtx30 -and $hw.UseMfgUnlocker -and $script:Controls.ContainsKey('frame_generator')) { Select-Combo $script:Controls['frame_generator'] 'dlss' }
    if($script:Controls.ContainsKey('resolution')) { Select-Combo $script:Controls['resolution'] ([string]$hw.Resolution) }
    if($script:Controls.ContainsKey('upscaler')) { Select-Combo $script:Controls['upscaler'] ([string]$hw.PreferredUpscaler) }
    if($script:Controls.ContainsKey('upscaler_mode')) { Select-Combo $script:Controls['upscaler_mode'] ([string]$hw.UpscalerMode) }
    if($script:Controls.ContainsKey('frame_rate')) { Select-Combo $script:Controls['frame_rate'] ([string]$hw.FrameRate) }
    if($script:Controls.ContainsKey('subrenderWorkers')) { Select-Combo $script:Controls['subrenderWorkers'] ([string]$hw.Workers) }
    if($script:Controls.ContainsKey('shaderPrepMode')) { Select-Combo $script:Controls['shaderPrepMode'] 'balanced' }
    if($script:Controls.ContainsKey('texture_detail')) { Select-Combo $script:Controls['texture_detail'] ([string]$hw.TextureDetail) }
    if($script:Controls.ContainsKey('memory_saver') -and $hw.RamGb -le 32) { Select-Combo $script:Controls['memory_saver'] 'auto' }
    if($script:Controls.ContainsKey('ray_tracing') -and ($hw.VramGb -eq 0 -or $hw.VramGb -le 8)) { Select-Combo $script:Controls['ray_tracing'] 'reduced' }
    if($script:Controls.ContainsKey('draw_scale')) { Select-Combo $script:Controls['draw_scale'] '0.9' }
    if($script:Controls.ContainsKey('crowd_density')) { Select-Combo $script:Controls['crowd_density'] '0.75' }
    if($script:Controls.ContainsKey('traffic_density')) { Select-Combo $script:Controls['traffic_density'] '0.75' }
    if($script:Controls.ContainsKey('upscaler_sharpening')) { Select-Combo $script:Controls['upscaler_sharpening'] '0.4' }
    foreach($key in @('motion_blur','depth_of_field','aim_vignette')) { if($script:Controls.ContainsKey($key)) { Select-Combo $script:Controls[$key] 'off' } }
    if(-not $hw.IsNvidiaRtx -and $script:Controls.ContainsKey('reflex')) { Select-Combo $script:Controls['reflex'] 'default' }
    if($script:Controls.ContainsKey('lazyPipelines')) { $script:Controls['lazyPipelines'].IsChecked = $false }
    if($script:Controls.ContainsKey('useMfgUnlocker')) { $script:Controls['useMfgUnlocker'].IsChecked = [bool]$hw.UseMfgUnlocker }
    if(-not $Quiet) { Message ('Profil net/stable adapté à ' + $hw.GpuName + ' : ' + [string]$hw.Resolution + ', ' + [string]$hw.PreferredUpscaler + ' ' + [string]$hw.UpscalerMode + ', Frame Generation ' + [string]$hw.FrameGeneration + '. Enregistre-le seulement si tu veux activer ce profil; Nebula crée une copie des réglages actuels lors de la sauvegarde.') 'Profil matériel Nebula' 'Information' }
}

function Get-GraphicsPresetValues([string]$Preset) {
    $hw = $script:HardwareProfile
    $vram = [int]$hw.VramGb
    $screenIs1440p = ([int]$hw.DisplayWidth -ge 2560 -and [int]$hw.DisplayHeight -ge 1440)
    $screenIs4k = ([int]$hw.DisplayWidth -ge 3840 -and [int]$hw.DisplayHeight -ge 2160)
    if ($vram -ge 16 -and $screenIs4k) { $resolution = '3840x2160' }
    elseif ($vram -ge 8 -and $screenIs1440p) { $resolution = '2560x1440' }
    else { $resolution = '1920x1080' }
    $upscaler = [string]$hw.PreferredUpscaler
    if ($upscaler -notin @('dlss','fsr')) { $upscaler = 'default' }
    $textureDetail = if ($vram -eq 0 -or $vram -le 8) { '1 level down' } else { 'default' }
    $rayTracing = if ($vram -eq 0 -or $vram -le 8) { 'reduced' } else { 'default' }
    $memorySaver = if ([int]$hw.RamGb -gt 0 -and [int]$hw.RamGb -le 32) { 'auto' } else { 'default' }
    $dlssPreset = [string]$hw.DlssPreset
    if ([string]::IsNullOrWhiteSpace($dlssPreset)) { $dlssPreset = 'default' }
    $values = [ordered]@{
        resolution=$resolution; upscaler=$upscaler; upscaler_mode='quality'; dlssPreset=$dlssPreset
        frame_rate='60'; frame_generation='off'; reflex=$(if($hw.IsNvidiaRtx){'on'}else{'default'})
        texture_detail=$textureDetail; memory_saver=$memorySaver; ray_tracing=$rayTracing
        reflection_quality=$(if($vram -eq 0 -or $vram -le 8){'medium'}else{'high'})
        draw_scale='0.9'; crowd_density='0.85'; traffic_density='0.85'; upscaler_sharpening='0.4'
    }
    switch ($Preset) {
        'Économie' {
            $values.resolution='1920x1080'; $values.upscaler_mode='performance'; $values.frame_rate='40'
            $values.texture_detail=if($vram -eq 0 -or $vram -le 8){'2 levels down'}else{'1 level down'}
            $values.ray_tracing='off'; $values.reflection_quality='low'; $values.draw_scale='0.8'; $values.crowd_density='0.65'; $values.traffic_density='0.65'
        }
        'Équilibré' {
            if ($resolution -eq '3840x2160') { $values.upscaler_mode='balanced' }
        }
        'Qualité' {
            if ($resolution -eq '3840x2160') { $values.upscaler_mode='quality' }
            if ($vram -gt 8) { $values.texture_detail='full' }
            $values.reflection_quality=if($vram -gt 8){'ultra'}else{'high'}
            $values.draw_scale='1.0'; $values.crowd_density='1.0'; $values.traffic_density='1.0'
        }
        'Qualité maximale' {
            $values.texture_detail='full'; $values.ray_tracing='full'; $values.reflection_quality='ultra'
            $values.upscaler_mode='quality'; $values.frame_rate='60'; $values.reflex=if($hw.IsNvidiaRtx){'on'}else{'default'}
            $values.draw_scale='1.0'; $values.crowd_density='1.0'; $values.traffic_density='1.0'; $values.upscaler_sharpening='0.4'
            # Frame generation remains opt-in: it can add latency and visual artifacts, and is not native FPS.
            $values.frame_generation='off'
            $values.motion_blur='off'; $values.depth_of_field='off'; $values.aim_vignette='off'
            # A 4K output plus full textures and RT can overrun common 8 GB cards in dense scenes.
            # Keep the high-quality profile sharp while reserving headroom; unknown VRAM is treated conservatively.
            if ($vram -eq 0 -or $vram -le 6) {
                $values.resolution='1920x1080'; $values.texture_detail='2 levels down'; $values.ray_tracing='off'
                $values.reflection_quality='low'; $values.upscaler_mode='balanced'; $values.draw_scale='0.9'
                $values.crowd_density='0.85'; $values.traffic_density='0.85'
            } elseif ($vram -le 8) {
                $values.resolution=if($screenIs1440p){'2560x1440'}else{'1920x1080'}
                $values.texture_detail='1 level down'; $values.ray_tracing='reduced'; $values.reflection_quality='high'
            }
        }
        'Performances' {
            if ($vram -gt 8 -and $screenIs1440p) { $values.resolution='2560x1440' } else { $values.resolution='1920x1080' }
            $values.upscaler_mode=if($values.resolution -eq '1920x1080'){'performance'}else{'balanced'}
            $values.ray_tracing='off'; $values.reflection_quality='low'; $values.draw_scale='0.8'; $values.crowd_density='0.65'; $values.traffic_density='0.65'
        }
    }
    return $values
}

# Only seed graphics values when Nebula creates a brand-new config and no game settings file exists.
# Existing VODKA/game configurations remain user-owned and are never rewritten during startup.
function Initialize-NewInstallGraphics {
    if (-not $script:ConfigIsNewInstall) { return }
    if (Test-Path -LiteralPath $script:SettingsPath) { return }
    $values = Get-GraphicsPresetValues -Preset 'Qualité'
    $script:Config.launch.resolution = [string]$values.resolution
    $script:Config.launch.subrenderWorkers = [int]$script:HardwareProfile.Workers
    $script:Config.launch.dlssPreset = [string]$script:HardwareProfile.DlssPreset
    $script:Config.launch.shaderPrepMode = 'balanced'
    $script:Config.launch.lazyPipelines = $false
    $picture = @{}
    foreach ($key in @('upscaler','upscaler_mode','upscaler_sharpening','frame_generation','reflex','texture_detail',
                        'memory_saver','ray_tracing','reflection_quality','draw_scale','crowd_density','traffic_density')) {
        if ($values.Contains($key)) { $picture[$key] = [string]$values[$key] }
    }
    $picture.motion_blur = 'off'
    $picture.depth_of_field = 'off'
    $picture.aim_vignette = 'off'
    Write-PictureIni $picture
    $script:Ini = Read-Ini $script:SettingsPath
    Save-Json $script:ConfigPath $script:Config
}

function Apply-GraphicsPreset([string]$Preset) {
    $values = Get-GraphicsPresetValues -Preset $Preset
    foreach ($key in $values.Keys) {
        if ($script:Controls.ContainsKey($key) -and $script:Controls[$key] -is [System.Windows.Controls.ComboBox]) {
            Select-Combo $script:Controls[$key] ([string]$values[$key])
        }
    }
    if ($script:Controls.ContainsKey('presetStatus')) {
        if ($Preset -eq 'Qualité maximale') {
            $vram = [int]$script:HardwareProfile.VramGb
            if ($vram -eq 0 -or $vram -le 6) {
                $vramText = if($vram -eq 0){'VRAM inconnue'}else{"$vram Go"}
                $script:Controls.presetStatus.Text = "Garde-fou actif : $vramText. Qualité nette en 1080p, textures réduites, ray tracing coupé et Frame Generation désactivée."
            } elseif ($vram -le 8) {
                $limit = if($script:HardwareProfile.DisplayWidth -ge 2560 -and $script:HardwareProfile.DisplayHeight -ge 1440){'1440p'}else{'1080p'}
                $script:Controls.presetStatus.Text = "Garde-fou actif pour $vram Go : sortie limitée à $limit, textures -1 niveau, ray tracing réduit et Frame Generation désactivée pour éviter les pointes VRAM et les artefacts."
            } else {
                $script:Controls.presetStatus.Text = "Profil haute qualité adapté à $($script:HardwareProfile.GpuName) ($vram Go). Frame Generation reste désactivée; active-la seulement si tu acceptes sa latence et ses artefacts possibles."
            }
        } else {
            $script:Controls.presetStatus.Text = "Profil $Preset sélectionné pour $($script:HardwareProfile.GpuName). La génération dʼimages reste désactivée afin dʼéviter latence et flou généré."
        }
    }
}

function Reset-GraphicsControls {
    $defaults = [ordered]@{
        upscaler='default'; upscaler_mode='default'; upscaler_sharpening='default'; frame_generation='off'; reflex='default'
        ray_tracing='default'; reflection_quality='default'; texture_detail='default'; memory_saver='default'; draw_scale='1.0'; crowd_density='1.0'
        traffic_density='1.0'; frame_rate='default'; hdr='default'; motion_blur='default'; depth_of_field='default'
        vignette='default'; aim_vignette='default'; dark_edges='default'; heat_haze='default'
    }
    foreach ($key in $defaults.Keys) {
        if ($script:Controls.ContainsKey($key) -and $script:Controls[$key] -is [System.Windows.Controls.ComboBox]) {
            Select-Combo $script:Controls[$key] ([string]$defaults[$key])
        }
    }
    if ($script:Controls.ContainsKey('presetStatus')) { $script:Controls.presetStatus.Text = 'Valeurs neutres sélectionnées dans Nebula; aucun fichier ne sera écrit avant « Appliquer au prochain lancement ».' }
}

function ToggleRow([string]$Key,[string]$Title,[string]$Hint,[bool]$Value) {
    $check = New-Object System.Windows.Controls.CheckBox; $check.IsChecked=$Value; $check.Margin=[System.Windows.Thickness]::new(0,8,0,8)
    $check.Foreground=Brush '#E1E9F1'; $check.FontSize=12; $check.Margin=[System.Windows.Thickness]::new(0,10,0,10)
    $body=New-Object System.Windows.Controls.StackPanel
    [void]$body.Children.Add((Txt $Title 12 '#E7EDF5' 'SemiBold')); [void]$body.Children.Add((Txt $Hint 10 '#8596A8'))
    $check.Content=$body; $script:Controls[$Key]=$check
    return $check
}

function Header([string]$Tag,[string]$Title,[string]$Description) {
    $s=New-Object System.Windows.Controls.StackPanel; $s.Margin=[System.Windows.Thickness]::new(0,0,0,17)
    $accent=New-Object System.Windows.Controls.Border; $accent.Width=34; $accent.Height=3; $accent.HorizontalAlignment='Left'; $accent.CornerRadius=[System.Windows.CornerRadius]::new(2); $accent.Background=Brush '#58DCC8'; $accent.Margin=[System.Windows.Thickness]::new(0,0,0,9); [void]$s.Children.Add($accent)
    [void]$s.Children.Add((Txt $Tag 9 '#60DFCE' 'Bold')); [void]$s.Children.Add((Txt $Title 29 '#F1F6FA' 'SemiBold')); [void]$s.Children.Add((Txt $Description 12 '#95A6B8'))
    return $s
}

function Set-Page([string]$Name) {
    foreach($key in $script:NavButtons.Keys) {
        $active = $key -eq $Name
        $script:NavButtons[$key].Background = Brush $(if($active){'#193943'}else{'#0B1420'})
        $script:NavButtons[$key].Foreground = Brush $(if($active){'#7BE6D6'}else{'#AAB8C6'})
        $script:NavButtons[$key].BorderBrush = Brush $(if($active){'#397D7A'}else{'#1D2D3E'})
    }
    $root = New-Object System.Windows.Controls.StackPanel
    $scroll = New-Object System.Windows.Controls.ScrollViewer; $scroll.VerticalScrollBarVisibility='Auto'; $scroll.Padding=[System.Windows.Thickness]::new(25,20,16,18); $scroll.Content=$root
    $script:Stack=$root; $script:PageHost.Content=$scroll
    switch($Name) { 'home' { Page-Home } 'graphics' { Page-Graphics } 'saves' { Page-Saves } 'mods' { Page-Mods } 'tools' { Page-Tools } }
}

function New-CinematicBackdrop {
    $layout=New-Object System.Windows.Controls.Grid
    $layout.ClipToBounds=$true
    $background=New-Object System.Windows.Controls.Border
    $gradient=New-Object System.Windows.Media.LinearGradientBrush
    $gradient.StartPoint=[System.Windows.Point]::new(0,0); $gradient.EndPoint=[System.Windows.Point]::new(1,1)
    $gradient.GradientStops.Add([System.Windows.Media.GradientStop]::new((Brush '#101722').Color,0)) | Out-Null
    $gradient.GradientStops.Add([System.Windows.Media.GradientStop]::new((Brush '#1B2032').Color,.58)) | Out-Null
    $gradient.GradientStops.Add([System.Windows.Media.GradientStop]::new((Brush '#151B2A').Color,1)) | Out-Null
    $background.Background=$gradient
    [void]$layout.Children.Add($background)

    $heroImage=New-Object System.Windows.Controls.Image
    $heroImage.Source=$script:Window.FindName('HeroArt').Source
    $heroImage.Stretch=[System.Windows.Media.Stretch]::UniformToFill
    $heroImage.Opacity=.34
    [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($heroImage,[System.Windows.Media.BitmapScalingMode]::LowQuality)
    [void]$layout.Children.Add($heroImage)

    $shade=New-Object System.Windows.Controls.Border
    $shade.Background=[System.Windows.Media.LinearGradientBrush]::new(
        [System.Windows.Media.Color]::FromArgb(242,11,16,24),
        [System.Windows.Media.Color]::FromArgb(40,11,16,24),
        [System.Windows.Point]::new(0,0),[System.Windows.Point]::new(1,0))
    [void]$layout.Children.Add($shade)

    $glow=New-Object System.Windows.Shapes.Ellipse
    $glow.Width=520; $glow.Height=250; $glow.Opacity=.54
    $glow.Fill=[System.Windows.Media.RadialGradientBrush]::new(
        [System.Windows.Media.Color]::FromArgb(82,91,131,255),
        [System.Windows.Media.Color]::FromArgb(0,91,131,255))
    [System.Windows.Controls.Grid]::SetColumn($glow,1)
    $glow.HorizontalAlignment='Right'; $glow.VerticalAlignment='Top'
    $glow.Margin=[System.Windows.Thickness]::new(0,-90,-60,0)
    [void]$layout.Children.Add($glow)

    $copy=New-Object System.Windows.Controls.StackPanel
    $copy.Margin=[System.Windows.Thickness]::new(30,18,20,18)
    $copy.Width=540; $copy.HorizontalAlignment='Left'; $copy.VerticalAlignment='Center'
    [void]$copy.Children.Add((Txt 'NEBULA • CONFIGURATION GTA VI' 9 '#78E0D3' 'Bold'))
    [void]$copy.Children.Add((Txt 'PRÊT POUR VICE CITY' 25 '#F3F6FA' 'SemiBold'))
    [void]$copy.Children.Add((Txt 'Une image nette, un moteur prêt à jouer.' 15 '#E3E9F0' 'SemiBold'))
    [void]$copy.Children.Add((Txt ('GPU détecté : ' + $script:HardwareProfile.GpuName + '  •  ' + [string]$script:HardwareProfile.VramGb + ' Go VRAM') 10 '#B2BECE'))
    $profileLabel = if ($script:HardwareProfile.IsTarget3070Profile) { 'RTX 3070 • PROFIL NET / STABLE DISPONIBLE' } elseif ($script:HardwareProfile.IsRadeonRdna2Plus -and $script:HardwareProfile.SupportsRadeonCore) { 'RADEON • PROFIL FSR EXPÉRIMENTAL DISPONIBLE' } elseif ($script:HardwareProfile.IsNvidiaRtx -and $script:HardwareProfile.HasDlss) { 'RTX • PROFIL DLSS DISPONIBLE' } else { 'PROFIL MANUEL / ' + [string]$script:HardwareProfile.Resolution + ' / FG ' + [string]$script:HardwareProfile.FrameGeneration }
    [void]$copy.Children.Add((Txt $profileLabel 10 '#AEB4FF' 'SemiBold'))
    [void]$layout.Children.Add($copy)
    return $layout
}

function Page-Home {
    [void]$script:Stack.Children.Add((Header ('NEBULA / VODKA ' + $script:VodkaVersion) 'Vice City, à ton rythme.' 'Un launcher autonome qui démarre directement le jeu via le cœur VODKA.'))
    $hero=Panel 0; $hero.Margin=[System.Windows.Thickness]::new(0,0,14,14); $hero.Padding=[System.Windows.Thickness]::new(0); $hero.Height=274; $hero.ClipToBounds=$true
    $hero.Child=New-CinematicBackdrop
    [void]$script:Stack.Children.Add($hero)
    $grid=New-Object System.Windows.Controls.Grid
    1..3 | ForEach-Object { $col=New-Object System.Windows.Controls.ColumnDefinition; $col.Width=[System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star); [void]$grid.ColumnDefinitions.Add($col) }
    $upscaler=Get-ComboValue $script:Controls['upscaler']; if([string]::IsNullOrWhiteSpace($upscaler)){$upscaler='Default'}
    $mode=Get-ComboValue $script:Controls['upscaler_mode']; if([string]::IsNullOrWhiteSpace($mode)){$mode='Default'}
    $generator=Get-ComboValue $script:Controls['frame_generator']; if([string]::IsNullOrWhiteSpace($generator)){$generator='Default'}
    $frames=Get-ComboValue $script:Controls['frame_generation']; if([string]::IsNullOrWhiteSpace($frames)){$frames='Off'}
    $data=@(@('IMAGE',($upscaler.ToUpperInvariant() + ' • ' + $mode),'Réglage actuellement sélectionné'),@('MOUVEMENT',($generator.ToUpperInvariant() + ' Frame Gen • ' + $frames),'Cap de base : ' + (Get-ComboValue $script:Controls['frame_rate']) + ' FPS'),@('PIPELINES',$script:PipelinePrepStatus,'Cache dédié au GPU et au pilote'))
    for($i=0;$i -lt 3;$i++) { $card=Panel 16; $inner=New-Object System.Windows.Controls.StackPanel; [void]$inner.Children.Add((Txt $data[$i][0] 9 '#58DCC8' 'Bold')); [void]$inner.Children.Add((Txt $data[$i][1] 14 '#EDF4FA' 'SemiBold')); [void]$inner.Children.Add((Txt $data[$i][2] 10 '#899BAD')); $card.Child=$inner; [System.Windows.Controls.Grid]::SetColumn($card,$i); [void]$grid.Children.Add($card) }
    [void]$script:Stack.Children.Add($grid)
    $disabled=Panel 18; $d=New-Object System.Windows.Controls.StackPanel
    [void]$d.Children.Add((Txt 'PROFIL MATÉRIEL DÉTECTÉ' 13 '#FFBF98' 'Bold'))
    [void]$d.Children.Add((Txt $script:HardwareProfile.FeatureNote 11 '#A8B7C7'))
    $disabled.Child=$d; [void]$script:Stack.Children.Add($disabled)
    $limit=Panel 18; $limitBody=New-Object System.Windows.Controls.StackPanel
    [void]$limitBody.Children.Add((Txt ('PROFIL DISPONIBLE • ' + $script:HardwareProfile.Resolution + ' • FG ' + $script:HardwareProfile.FrameGeneration) 13 '#F0F5F9' 'SemiBold'))
    [void]$limitBody.Children.Add((Txt 'Nebula choisit un profil de lancement adapté au GPU détecté. Le jeu garde ses autres options; les changements sont sauvegardés avec retour arrière.' 11 '#B6C5D2'))
    $limit.Child=$limitBody; [void]$script:Stack.Children.Add($limit)
    $actions=New-Object System.Windows.Controls.WrapPanel
    [void]$actions.Children.Add((Button 'RÉGLAGES GRAPHIQUES' { Set-Page 'graphics' } $true))
    [void]$actions.Children.Add((Button 'SAUVEGARDES' { Set-Page 'saves' }))
    [void]$actions.Children.Add((Button 'LANCER LE JEU DIRECT' { Start-GameDirect } $true))
    [void]$script:Stack.Children.Add($actions)
}

function Page-Graphics {
    [void]$script:Stack.Children.Add((Header 'CONFIGURATION / PRÉSETS' 'Image & performances' 'Les options sont appliquées aux fichiers VODKA après validation, avec retour arrière.'))
    $profileBar=New-Object System.Windows.Controls.WrapPanel
    [void]$profileBar.Children.Add((Txt 'PROFILS' 10 '#A6B7C7' 'Bold'))
    $profileCombo=New-Object System.Windows.Controls.ComboBox; $profileCombo.Width=250; $profileCombo.Height=34; $profileCombo.Margin=[System.Windows.Thickness]::new(14,0,8,10)
    $profileCombo.Background=Brush '#0B1421'; $profileCombo.Foreground=Brush '#E8F0F7'; $profileCombo.BorderBrush=Brush '#34485C'
    $none=New-Object System.Windows.Controls.ComboBoxItem; $none.Content='Choisir un profil'; $none.Tag=''; $none=Style-ComboItem $none; [void]$profileCombo.Items.Add($none)
    if(Test-Path $script:ProfilePath) { try { foreach($p in @(Get-Content $script:ProfilePath -Raw | ConvertFrom-Json)) { $it=New-Object System.Windows.Controls.ComboBoxItem; $it.Content=$p.name; $it.Tag=$p; $it=Style-ComboItem $it; [void]$profileCombo.Items.Add($it) } } catch {} }
    $profileCombo.SelectedIndex=0
    $profileCombo.Add_SelectionChanged(({ if($null -ne $profileCombo.SelectedItem -and $profileCombo.SelectedItem.Tag -isnot [string]) { foreach($prop in $profileCombo.SelectedItem.Tag.values.PSObject.Properties) { if($script:Controls.ContainsKey($prop.Name)) { if($script:Controls[$prop.Name] -is [System.Windows.Controls.ComboBox]) { Select-Combo $script:Controls[$prop.Name] ([string]$prop.Value) } elseif($script:Controls[$prop.Name] -is [System.Windows.Controls.CheckBox]) { $script:Controls[$prop.Name].IsChecked=[bool]$prop.Value } } } } }).GetNewClosure())
    $script:Controls['profile']=$profileCombo
    [void]$profileBar.Children.Add($profileCombo); [void]$profileBar.Children.Add((Button 'ENREGISTRER CE PROFIL' { Save-Profile }))
    [void]$script:Stack.Children.Add($profileBar)
    $quickPresets=Panel 14; $quickBody=New-Object System.Windows.Controls.StackPanel
    [void]$quickBody.Children.Add((Txt 'PROFILS GRAPHIQUES RAPIDES' 13 '#F0F5F9' 'SemiBold'))
    [void]$quickBody.Children.Add((Txt 'Chaque profil sʼadapte à la VRAM détectée et change seulement les contrôles de Nebula. Enregistre explicitement pour écrire les réglages VODKA.' 10 '#A8B7C6'))
    $quickButtons=New-Object System.Windows.Controls.WrapPanel
    [void]$quickButtons.Children.Add((Button 'ÉCONOMIE' { Apply-GraphicsPreset 'Économie' }))
    [void]$quickButtons.Children.Add((Button 'ÉQUILIBRÉ' { Apply-GraphicsPreset 'Équilibré' } $true))
    [void]$quickButtons.Children.Add((Button 'QUALITÉ' { Apply-GraphicsPreset 'Qualité' }))
    [void]$quickButtons.Children.Add((Button 'QUALITÉ MAX' { Apply-GraphicsPreset 'Qualité maximale' }))
    [void]$quickButtons.Children.Add((Button 'PERFORMANCES' { Apply-GraphicsPreset 'Performances' }))
    [void]$quickBody.Children.Add($quickButtons)
    $script:Controls['presetStatus']=Txt 'Les profils ne modifient pas tes fichiers tant que tu ne choisis pas « Appliquer au prochain lancement ».' 10 '#91A5B8'
    [void]$quickBody.Children.Add($script:Controls['presetStatus'])
    $quickPresets.Child=$quickBody; [void]$script:Stack.Children.Add($quickPresets)
    $presetCard=Panel 15; $presetBody=New-Object System.Windows.Controls.StackPanel
    [void]$presetBody.Children.Add((Txt 'PROFIL COMPATIBLE DU PC' 13 '#F0F5F9' 'SemiBold'))
    [void]$presetBody.Children.Add((Txt $script:HardwareProfile.Summary 11 '#B9C9D6'))
    [void]$presetBody.Children.Add((Txt ('PC détecté : ' + $script:HardwareProfile.GpuName + ' / ' + $script:HardwareProfile.CpuName + '. Ce profil conserve DLSS/FSR quand les runtimes sont présents et réduit certains détails selon la VRAM. Son application reste manuelle.') 10 '#91A5B8'))
    [void]$presetBody.Children.Add((Button 'APPLIQUER LE PROFIL NET / STABLE' { Set-DrivingPreset } $true))
    $presetCard.Child=$presetBody; [void]$script:Stack.Children.Add($presetCard)
    $memoryCard=Panel 14; $memoryBody=New-Object System.Windows.Controls.StackPanel
    [void]$memoryBody.Children.Add((Txt 'GARDE-FOU VRAM' 12 '#60DFCE' 'Bold'))
    $vramDescription = if ($script:HardwareProfile.VramGb -gt 0) { [string]$script:HardwareProfile.VramGb + ' Go dédiés détectés • Qualité maximale se limite à 1440p, textures -1 et RT réduit jusquʼà 8 Go; à 6 Go ou moins, 1080p et RT coupé.' } else { 'VRAM non détectée • garde-fou conservateur : 1080p, textures réduites, RT coupé et Frame Generation désactivée.' }
    [void]$memoryBody.Children.Add((Txt $vramDescription 11 '#F0F5F9' 'SemiBold'))
    [void]$memoryBody.Children.Add((Txt 'Ce garde-fou agit sur les profils Nebula; VODKA ne fournit pas de plafond VRAM dur. Il ne bride pas tes réglages manuels et ne garantit pas une limite exacte. « Mémoire système » concerne la RAM, pas la VRAM. Le panneau Zenix sur Insert affiche la mesure du jeu quand Windows la fournit.' 10 '#95A6B8'))
    $memoryCard.Child=$memoryBody; [void]$script:Stack.Children.Add($memoryCard)
    $grid=New-Object System.Windows.Controls.Grid; $c1=New-Object System.Windows.Controls.ColumnDefinition; $c2=New-Object System.Windows.Controls.ColumnDefinition; $c1.Width=[System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star); $c2.Width=$c1.Width; [void]$grid.ColumnDefinitions.Add($c1); [void]$grid.ColumnDefinitions.Add($c2)
    $left=Panel 20; $l=New-Object System.Windows.Controls.StackPanel
    [void]$l.Children.Add((Txt 'RENDU / SORTIE' 15 '#F0F5F9' 'SemiBold'))
    [void]$l.Children.Add((ComboRow 'console' 'Profil console' ('Profil actuellement enregistré : ' + [string]$script:Config.launch.console + '.') @(@('Series S','series-s'),@('Series X','series-x'))))
    [void]$l.Children.Add((ComboRow 'resolution' 'Résolution' '1080p réduit la charge de rendu et de mémoire pendant les trajets rapides.' @(@('Auto / Default','default'),@('1080p  •  1920×1080','1920x1080'),@('1440p  •  2560×1440','2560x1440'),@('4K  •  3840×2160','3840x2160'))))
    $upscalerOptions = @(@('Auto / moteur','default'))
    if ($script:HardwareProfile.HasFsr) { $upscalerOptions = @(@('FSR','fsr')) + $upscalerOptions }
    if ($script:HardwareProfile.IsNvidiaRtx -and $script:HardwareProfile.HasDlss) { $upscalerOptions = @(@('DLSS','dlss')) + $upscalerOptions }
    [void]$l.Children.Add((ComboRow 'upscaler' 'Upscaler' ('Profil conseillé : ' + [string]$script:HardwareProfile.PreferredUpscaler + '. DLSS pour RTX, FSR pour Radeon; Auto laisse le moteur choisir.') $upscalerOptions))
    $upscalerModeOptions = @(@('Ultra Quality','ultra quality'),@('Quality','quality'),@('Balanced','balanced'),@('Performance','performance'),@('Ultra Performance','ultra performance'),@('Default','default'))
    if ($script:HardwareProfile.IsNvidiaRtx -and $script:HardwareProfile.HasDlss) { $upscalerModeOptions = @(@('Native / DLAA','native')) + $upscalerModeOptions }
    [void]$l.Children.Add((ComboRow 'upscaler_mode' 'Mode qualité DLSS / FSR' 'Qualité garde plus de détails; Balanced/Performance réduisent la charge GPU et VRAM avec une légère perte de finesse. DLAA utilise la résolution native.' $upscalerModeOptions))
    [void]$l.Children.Add((ComboRow 'dlssPreset' 'DLSS — modèle' 'Auto laisse VODKA et le pilote choisir selon le mode. K est recommandé sur RTX 20/30; M/L peuvent coûter davantage sans FP8. Garde tes choix actuels sauf si tu appliques le profil.' @(@('Auto / moteur','default'),@('M — récent','M'),@('L — ultra performance','L'),@('K — équilibré RTX 20/30','K'),@('J','J'),@('E — ancien','E'),@('D — ancien','D'),@('C — ancien','C'),@('B — ancien','B'),@('A — ancien','A'))))
    if (-not $script:HardwareProfile.IsNvidiaRtx) { $script:Controls['dlssPreset'].IsEnabled = $false }
    $left.Child=$l; [System.Windows.Controls.Grid]::SetColumn($left,0); [void]$grid.Children.Add($left)
    $right=Panel 20; $r=New-Object System.Windows.Controls.StackPanel
    [void]$r.Children.Add((Txt 'MOUVEMENT / DÉTAIL' 15 '#F0F5F9' 'SemiBold'))
    $frameGeneratorOptions = @()
    if ($script:HardwareProfile.IsNvidiaRtx -and $script:HardwareProfile.HasStreamline) { $frameGeneratorOptions += ,@('DLSS','dlss') }
    if ($script:HardwareProfile.HasFsr) { $frameGeneratorOptions += ,@('FSR','fsr') }
    if ($script:HardwareProfile.HasXeSsfG -and ($script:HardwareProfile.IsNvidiaRtx -or $script:HardwareProfile.IsRadeonRdna2Plus)) { $frameGeneratorOptions += ,@('XeSS','xess') }
    if ($frameGeneratorOptions.Count -eq 0) { $frameGeneratorOptions = @(@('FSR — runtime à installer','fsr')) }
    [void]$r.Children.Add((ComboRow 'frame_generator' 'Générateur' 'DLSS pour RTX; FSR et XeSS 2× sur Radeon RDNA 2+ avec VODKA 0.7+. La génération reste désactivée par défaut sur Radeon.' $frameGeneratorOptions))
    $frameHint = 'Profil auto : ' + [string]$script:HardwareProfile.FrameGeneration + '. Les multiplicateurs élevés peuvent ajouter latence et images fantômes.'
    if ($script:HardwareProfile.IsRtx30) { $frameHint = 'RTX 30 : MFG tiers désactivé par défaut; active-le seulement si Unlocker et runtimes sont validés.' }
    if ($script:HardwareProfile.IsTarget3070Profile) { $frameHint = 'Profil RTX 3070 : DLSS + MFG 2× si XeMFG est validé. Les modes élevés peuvent ajouter latence et images fantômes.' }
    $frameOptions = @(@('Désactivé','off'))
    if ($script:HardwareProfile.MaxFrameGeneration -ne 'off') { $frameOptions += @(@('2×','2x')) }
    if ($script:HardwareProfile.MaxFrameGeneration -in @('4x','6x')) { $frameOptions += @(@('3×','3x'),@('4×','4x')) }
    if ($script:HardwareProfile.MaxFrameGeneration -eq '6x') { $frameOptions += @(@('5×','5x'),@('6×','6x')) }
    [void]$r.Children.Add((ComboRow 'frame_generation' 'Frame Generation' $frameHint $frameOptions))
    [void]$r.Children.Add((ComboRow 'reflex' 'NVIDIA Reflex' 'Réduit la file de rendu quand disponible.' @(@('Boost','boost'),@('On','on'),@('Off','off'),@('Default','default'))))
    if (-not $script:HardwareProfile.IsNvidiaRtx) { $script:Controls['reflex'].IsEnabled = $false }
    $dlssNote = if ($script:HardwareProfile.IsRtx20 -or $script:HardwareProfile.IsRtx30) { 'RTX 20/30 : le modèle K garde un bon équilibre qualité / temps GPU; les modèles M/L sont plus lourds sur ces cartes.' } else { 'Auto suit le choix du moteur et du pilote; modifie le modèle uniquement si tu compares le rendu sur ta carte.' }
    [void]$r.Children.Add((Txt $dlssNote 10 '#75DACA'))
    [void]$r.Children.Add((ComboRow 'texture_detail' 'Textures' ('Auto : ' + [string]$script:HardwareProfile.TextureDetail + ' sur ' + [string]$script:HardwareProfile.VramGb + ' Go. Chaque niveau en moins réduit fortement la mémoire des textures proches.') @(@('Auto / Default','default'),@('Full','full'),@('1 niveau en moins','1 level down'),@('2 niveaux en moins','2 levels down'))))
    [void]$r.Children.Add((ComboRow 'draw_scale' 'Distance de dessin' '90% réduit légèrement les appels de rendu en déplacement; réglable en direct avec F10.' @(@('100%','1.0'),@('90%','0.9'),@('80%','0.8'),@('70%','0.7'),@('60%','0.6'))))
    [void]$r.Children.Add((ComboRow 'crowd_density' 'Densité de foule' 'Réduit modérément les PNJ et leur charge CPU en ville.' @(@('100%','1.0'),@('85%','0.85'),@('75%','0.75'),@('65%','0.65'),@('50%','0.5'))))
    [void]$r.Children.Add((ComboRow 'traffic_density' 'Densité du trafic' 'Réduit modérément les véhicules simulés pendant les trajets.' @(@('100%','1.0'),@('85%','0.85'),@('75%','0.75'),@('65%','0.65'),@('50%','0.5'))))
    [void]$r.Children.Add((ComboRow 'frame_rate' 'Limite de FPS natifs' 'Le moteur documente 30, 40 ou 60 FPS natifs. La génération peut augmenter le compteur affiché, sans accélérer les calculs du jeu ni réduire la latence de base.' @(@('Auto / moteur','default'),@('30 FPS','30'),@('40 FPS','40'),@('60 FPS','60'))))
    $memoryRow = ComboRow 'memory_saver' 'Mémoire système (RAM)' 'Libère plus tôt les copies hôtes inutilisées avec 32 Go de RAM ou moins. Ce réglage ne limite pas la VRAM.' @(@('Auto','auto'),@('Activé','on'),@('Désactivé','off'),@('Défaut moteur','default'))
    if ($script:HardwareProfile.RamGb -le 32 -and [string]$script:Ini.memory_saver -in @('','default')) { Select-Combo $script:Controls['memory_saver'] 'auto' }
    [void]$r.Children.Add($memoryRow)
    $right.Child=$r; [System.Windows.Controls.Grid]::SetColumn($right,1); [void]$grid.Children.Add($right)
    [void]$script:Stack.Children.Add($grid)

    $advanced=Panel 20; $a=New-Object System.Windows.Controls.StackPanel
    [void]$a.Children.Add((Txt 'OPTIONS VODKA' 15 '#F0F5F9' 'SemiBold'))
    [void]$a.Children.Add((ComboRow 'subrenderWorkers' 'Workers de rendu' ('Profil auto : ' + [string]$script:HardwareProfile.Workers + ' workers pour ' + [string]$script:HardwareProfile.CpuName + '.') @(@('5','5'),@('6','6'),@('7','7'),@('8','8'))))
    [void]$a.Children.Add((ComboRow 'shaderPrepMode' 'Préparation shaders / pipelines' 'Équilibré prépare les compute shaders et les pipelines déjà utilisés; Complet prépare davantage avant de jouer; Rapide traduit sans précompiler les pipelines.' @(@('Équilibré — conseillé','balanced'),@('Complet — plus long','full'),@('Rapide — compilation en jeu','fast'))))
    [void]$a.Children.Add((ComboRow 'ray_tracing' 'Ray tracing' 'Valeurs natives du cœur : défaut, réduit, complet ou désactivé. Le mode complet coûte plus de FPS.' @(@('Défaut du jeu','default'),@('Réduit','reduced'),@('Complet','full'),@('Désactivé','off'))))
    $vodkaSettingsVersion=[version]'0.0.0'
    if ([version]::TryParse([string]$script:VodkaVersion,[ref]$vodkaSettingsVersion) -and $vodkaSettingsVersion -ge [version]'0.7.0') {
        [void]$a.Children.Add((ComboRow 'reflection_quality' 'Qualité des reflets' 'Réglage VODKA 0.7+ (faible, moyen, élevé, ultra). Il sʼapplique au prochain lancement; garde Moyen sur une carte de 8 Go pour réduire la charge.' @(@('Défaut moteur','default'),@('Faible','low'),@('Moyen','medium'),@('Élevé','high'),@('Ultra','ultra'))))
    }
    $mfgHint = if($script:HardwareProfile.IsTarget3070Profile) { 'Activé en MFG 2× pour le profil RTX 3070 si XeMFG est vérifié; les autres RTX 30 le gardent désactivé par défaut.' } else { 'Option tierce; RTX 30 la garde désactivée par défaut. XeMFG et ses runtimes doivent être présents.' }
    foreach($entry in @(@('asyncCompute','Calcul asynchrone','Utiliser les files de calcul GPU en parallèle.'),@('lazyPipelines','Pipelines différés','Peuvent réduire le temps de préparation mais créer des saccades quand un nouveau pipeline est demandé; désactivés dans le profil net/stable.'),@('vsync','V-Sync','Synchroniser la présentation à lʼécran.'),@('allowTearing','Autoriser le tearing','Peut réduire la latence sans V-Sync.'),@('perfOverlay','HUD au lancement','Le raccourci VODKA en jeu reste F9.'),@('autoMinimize','Réduire Nebula après lancement','Masquer lʼinterface pendant le jeu pour limiter son activité graphique.'),@('ultrawide','Ultrawide','Activer les correctifs dʼécran large VODKA.'),@('weatherFix','Correctif météo','Option de compatibilité VODKA.'),@('skipIntro','Ignorer lʼintroduction','Passer la séquence de démarrage.'),@('useMfgUnlocker','MFG-Unlocker',$mfgHint))) {
        $toggleKey=[string]$entry[0]
        [void]$a.Children.Add((ToggleRow $toggleKey $entry[1] $entry[2] ([bool]$script:Config.launch.$toggleKey)))
    }
    [void]$a.Children.Add((ComboRow 'perfOverlayMode' 'HUD Nebula FPS / VRAM' 'Compteur intégré au moteur, sans application overlay tierce. F9 bascule son affichage pendant le jeu.' @(@('Compact','mini'),@('Moyen — FPS + mesures','medium'))))
    [void]$a.Children.Add((Txt 'Le cœur VODKA actuel ne propose pas XeSS SR. Les fichiers Intel XeSS servent à XeMFG/Unlocker; DLSS est le chemin pris en charge sur cette RTX.' 10 '#FFBD96'))
    [void]$a.Children.Add((Txt 'Le profil adapte résolution, upscaler, plafond FPS, threads et Frame Generation au matériel détecté; le reste des options reste modifiable.' 11 '#87DCCD'))
    [void]$a.Children.Add((Txt $script:HardwareProfile.FeatureNote 11 '#FFBD96'))
    [void]$a.Children.Add((Txt 'Profil conduite : Draw Distance 90%, foule et trafic 75%; les curseurs restent modifiables en direct dans F10 → Graphics.' 11 '#B8C8D6'))
    $advanced.Child=$a; [void]$script:Stack.Children.Add($advanced)
    $fx=Panel 20; $f=New-Object System.Windows.Controls.StackPanel
    [void]$f.Children.Add((Txt 'EFFETS DʼIMAGE / OPTIONS EXPÉRIMENTALES' 14 '#F0F5F9' 'SemiBold'))
    [void]$f.Children.Add((ComboRow 'hdr' 'Sortie HDR10' 'À utiliser uniquement avec un écran compatible HDR.' @(@('Default','default'),@('On','on'),@('Off','off'))))
    [void]$f.Children.Add((ComboRow 'upscaler_sharpening' 'Netteté de lʼupscaler' 'Ajuste le sharpening après lʼupscaling.' @(@('Default','default'),@('Off','off'),@('0.2','0.2'),@('0.4','0.4'),@('0.6','0.6'),@('0.8','0.8'),@('1.0','1'))))
    foreach($entry in @(@('motion_blur','Flou de mouvement'),@('depth_of_field','Profondeur de champ'),@('vignette','Vignette'),@('aim_vignette','Vignette visée / conduite'),@('dark_edges','Bords sombres'),@('heat_haze','Mirage de chaleur'))) {
        [void]$f.Children.Add((ComboRow $entry[0] $entry[1] 'Default conserve le rendu du jeu.' @(@('Default','default'),@('On','on'),@('Off','off'))))
    }
    $fx.Child=$f; [void]$script:Stack.Children.Add($fx)
    $keys=Panel 17; $k=New-Object System.Windows.Controls.StackPanel
    [void]$k.Children.Add((Txt 'TOUCHES EN JEU' 13 '#F0F5F9' 'SemiBold'))
    [void]$k.Children.Add((Txt 'F9 HUD FPS  /  F10 réglages VODKA  /  Delete Menyoo 4.1  /  Alt+Entrée sans bordure' 11 '#C1CEDA'))
    [void]$k.Children.Add((Txt 'Nebula prépare les réglages VODKA avant le prochain lancement; il ne sʼinjecte pas dans le jeu.' 10 '#8294A7'))
    $keys.Child=$k; [void]$script:Stack.Children.Add($keys)
    $buttons=New-Object System.Windows.Controls.WrapPanel
    [void]$buttons.Children.Add((Button 'APPLIQUER AU PROCHAIN LANCEMENT' { if(Save-CurrentSettings) { Message 'Réglages enregistrés. La configuration précédente a été sauvegardée.' 'Réglages' 'Information' } } $true))
    [void]$buttons.Children.Add((Button 'RESTAURER LES DÉFAUTS GRAPHIQUES' { Reset-GraphicsControls }))
    [void]$buttons.Children.Add((Button 'APPLIQUER & LANCER LE JEU' { Start-GameDirect } $true))
    [void]$script:Stack.Children.Add($buttons)
}

function Save-Profile {
    $name=[Microsoft.VisualBasic.Interaction]::InputBox('Nom du profil graphique :','Enregistrer un profil','Mon profil')
    if([string]::IsNullOrWhiteSpace($name)){return}
    $profiles=@(); if(Test-Path $script:ProfilePath){try{$profiles=@(Get-Content $script:ProfilePath -Raw | ConvertFrom-Json)}catch{}}
    $profiles=@($profiles | Where-Object {$_.name -ne $name})
    $values=[ordered]@{}
    foreach($key in @('console','resolution','upscaler','upscaler_mode','dlssPreset','shaderPrepMode','ray_tracing','reflection_quality','perfOverlayMode','upscaler_sharpening','frame_generator','frame_generation','reflex','texture_detail','memory_saver','draw_scale','crowd_density','traffic_density','frame_rate','hdr','subrenderWorkers','motion_blur','depth_of_field','vignette','aim_vignette','dark_edges','heat_haze')) {
        if($script:Controls.ContainsKey($key)){ $values[$key]=[string]$script:Controls[$key].SelectedItem.Tag }
    }
    foreach($key in @('asyncCompute','lazyPipelines','vsync','allowTearing','perfOverlay','autoMinimize','ultrawide','weatherFix','skipIntro','useMfgUnlocker')) { $values[$key]=[bool]$script:Controls[$key].IsChecked }
    $saved=[pscustomobject]@{name=$name.Trim();values=$values}
    $profiles+= $saved
    Save-Json $script:ProfilePath $profiles
    $profileCombo=$script:Controls['profile']
    if($null -ne $profileCombo) {
        $item=New-Object System.Windows.Controls.ComboBoxItem
        $item.Content=$saved.name; $item.Tag=$saved; $item=Style-ComboItem $item
        [void]$profileCombo.Items.Add($item); $profileCombo.SelectedItem=$item
    }
    Message "Profil « $name » enregistré dans Nebula." 'Profil enregistré' 'Information'
}

function Save-CurrentSettings {
    if((Get-GameProcess).Count -gt 0){Message 'Le jeu tourne encore. Termine ta session avant dʼappliquer des paramètres.' 'Session en cours' 'Warning'; return $false}
    $vram = [int]$script:HardwareProfile.VramGb
    $selectedResolution = [string]$script:Controls.resolution.SelectedItem.Tag
    $selectedTextures = [string]$script:Controls.texture_detail.SelectedItem.Tag
    $selectedRt = [string]$script:Controls.ray_tracing.SelectedItem.Tag
    $selectedReflections = 'default'
    if ($script:Controls.ContainsKey('reflection_quality') -and $null -ne $script:Controls.reflection_quality.SelectedItem) {
        $selectedReflections = [string]$script:Controls.reflection_quality.SelectedItem.Tag
    }
    $overBudgetRisk = ($vram -eq 0 -or $vram -le 8) -and (
        $selectedResolution -eq '3840x2160' -or
        ($selectedTextures -eq 'full' -and $selectedRt -eq 'full') -or
        ($selectedTextures -eq 'full' -and $selectedReflections -eq 'ultra') -or
        ($selectedRt -eq 'full' -and $selectedReflections -eq 'ultra'))
    if ($overBudgetRisk) {
        $capacity = if($vram -eq 0){'VRAM inconnue'}else{"$vram Go de VRAM"}
        $warning = "Cette combinaison dépasse le profil de sécurité pour $capacity. En ville, elle peut provoquer des pointes mémoire, des saccades ou des textures tardives. Continuer quand même ?"
        $answer = [System.Windows.MessageBox]::Show($script:Window,$warning,'Garde-fou VRAM',[System.Windows.MessageBoxButton]::YesNo,[System.Windows.MessageBoxImage]::Warning)
        if ($answer -ne [System.Windows.MessageBoxResult]::Yes) { return $false }
    }
    try {
        New-Item -ItemType Directory -Path $script:ConfigBackupPath -Force | Out-Null
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
        Copy-Item -LiteralPath $script:ConfigPath -Destination (Join-Path $script:ConfigBackupPath "launcher-config-$stamp.json")
        if(Test-Path $script:SettingsPath){Copy-Item -LiteralPath $script:SettingsPath -Destination (Join-Path $script:ConfigBackupPath "settings-$stamp.ini")}
        $script:Config.launch.console=([string]$script:Controls.console.SelectedItem.Tag)
        $script:Config.launch.resolution=([string]$script:Controls.resolution.SelectedItem.Tag)
        $script:Config.launch.subrenderWorkers=[int]$script:Controls.subrenderWorkers.SelectedItem.Tag
        $script:Config.launch.dlssPreset=[string]$script:Controls.dlssPreset.SelectedItem.Tag
        $script:Config.launch.shaderPrepMode=[string]$script:Controls.shaderPrepMode.SelectedItem.Tag
        $script:Config.launch.perfOverlayMode=[string]$script:Controls.perfOverlayMode.SelectedItem.Tag
        foreach($key in @('asyncCompute','lazyPipelines','vsync','allowTearing','perfOverlay','autoMinimize','ultrawide','weatherFix','skipIntro','useMfgUnlocker')){$script:Config.launch.$key=[bool]$script:Controls[$key].IsChecked}
        $script:Config.launch.perfOverlay=[bool]($script:Controls.perfOverlay.IsChecked -and $script:Config.launch.perfOverlayMode -ne 'off')
        Save-Json $script:ConfigPath $script:Config
        $ini=@{}
        foreach($key in @('upscaler','upscaler_mode','upscaler_sharpening','frame_generator','frame_generation','reflex','ray_tracing','reflection_quality','texture_detail','memory_saver','draw_scale','crowd_density','traffic_density','frame_rate','hdr','motion_blur','depth_of_field','vignette','aim_vignette','dark_edges','heat_haze')){if($script:Controls.ContainsKey($key)){$ini[$key]=[string]$script:Controls[$key].SelectedItem.Tag}}
        if($ini.frame_generator -ne 'dlss' -and $ini.frame_generation -in @('3x','4x','5x','6x')){$ini.frame_generation='2x'; Select-Combo $script:Controls.frame_generation '2x'}
        $mfgConfigPath=Join-Path $script:CoreRoot 'RTXMFG-Universal.json'
        if($script:Controls.ContainsKey('useMfgUnlocker') -and [bool]$script:Controls.useMfgUnlocker.IsChecked -and (Test-Path -LiteralPath $mfgConfigPath) -and $ini.frame_generator -eq 'dlss' -and $ini.frame_generation -match '^[2-6]x$') {
            Copy-Item -LiteralPath $mfgConfigPath -Destination (Join-Path $script:ConfigBackupPath "mfg-settings-$stamp.json")
            $mfgConfig=Get-Content -LiteralPath $mfgConfigPath -Raw | ConvertFrom-Json
            $mfgConfig.multiplier=[int]$ini.frame_generation.Substring(0,1)
            $mfgConfig.mode='fixed'
            Save-Json $mfgConfigPath $mfgConfig
        }
        Write-PictureIni $ini; $script:Ini=Read-Ini $script:SettingsPath
        return $true
    } catch { Message ("Échec de lʼapplication : " + $_.Exception.Message) 'Erreur de configuration' 'Error'; return $false }
}

function Message([string]$Text,[string]$Title='Nebula Launcher',[string]$Icon='Information') {
    $image=switch($Icon) {
        'Warning' { [System.Windows.MessageBoxImage]::Warning }
        'Error' { [System.Windows.MessageBoxImage]::Error }
        default { [System.Windows.MessageBoxImage]::Information }
    }
    [void][System.Windows.MessageBox]::Show($script:Window,$Text,$Title,[System.Windows.MessageBoxButton]::OK,$image)
}

function Save-LocalSettings {
    Save-Json $script:LocalConfigPath $script:LocalSettings
}

function Test-ExistingVodkaPipelineCache([string]$CacheDir) {
    if ([string]::IsNullOrWhiteSpace($CacheDir)) { return $false }
    $pipelineIndex = Join-Path $CacheDir 'pipelines\created-pipelines.bin'
    if (-not (Test-Path -LiteralPath $pipelineIndex -PathType Leaf)) { return $false }
    try { return [bool]((Get-Item -LiteralPath $pipelineIndex).Length -gt 0) } catch { return $false }
}

function Invoke-PipelinePrewarm {
    $script:PipelinePrepStatus = 'Préparation VODKA des pipelines prête.'
    if (-not (Test-Path -LiteralPath $script:CorePath) -or -not (Test-Path -LiteralPath $script:GameExe)) { $script:PipelinePrepStatus = 'VODKA ou jeu non configuré; préparation ignorée.'; return }
    $cacheDir = [string]$script:Config.paths.cacheDir
    if ([string]::IsNullOrWhiteSpace($cacheDir)) { $script:PipelinePrepStatus = 'Cache VODKA introuvable; compilation à la demande.'; return }
    try { New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null } catch { $script:PipelinePrepStatus = 'Cache VODKA inaccessible; compilation à la demande.'; return }
    $gameStamp = 'unknown'
    try { $gameStamp = [string](Get-Item -LiteralPath $script:GameExe).LastWriteTimeUtc.Ticks } catch { }
    $coreStamp = 'unknown'
    try { $coreStamp = [string](Get-Item -LiteralPath $script:CorePath).LastWriteTimeUtc.Ticks } catch { }
    $mode = [string]$script:Config.launch.shaderPrepMode
    if ($mode -notin @('full','balanced','fast')) { $mode = 'balanced' }
    $vodkaPrepVersion = [version]'0.0.0'
    [void][version]::TryParse([string]$script:VodkaVersion,[ref]$vodkaPrepVersion)
    $effectiveMode = if ($vodkaPrepVersion -ge [version]'0.7.0') { $mode } else { 'full' }
    $signature = $script:HardwareProfile.GpuName + '|' + $script:HardwareProfile.DriverVersion + '|' + $gameStamp + '|' + $coreStamp + '|' + $effectiveMode
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $key = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($signature)))).Replace('-','').Substring(0,16) } finally { $sha.Dispose() }
    $marker = Join-Path $cacheDir ('.nebula-pipelines-' + $key + '.ready')
    if (Test-Path -LiteralPath $marker) { $script:PipelinePrepStatus = 'Pipelines déjà préparés pour ce GPU, ce pilote et cette version du jeu.'; return }
    if (Test-ExistingVodkaPipelineCache -CacheDir $cacheDir) {
        try { [IO.File]::WriteAllText($marker,('Cache VODKA existant détecté le ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + [Environment]::NewLine),[Text.UTF8Encoding]::new($false)) } catch { }
        $script:PipelinePrepStatus = 'Cache VODKA existant réutilisé; seuls les éléments manquants seront compilés.'
        return
    }
    if ((Get-GameProcess).Count -gt 0) { $script:PipelinePrepStatus = 'Préparation ignorée car le jeu tourne déjà; compilation à la demande.'; return }
    $prepInfo = [pscustomobject]@{
        CorePath=$script:CorePath; CoreRoot=$script:CoreRoot; GameDir=[string]$script:Config.paths.gameDir
        DataDir=[string]$script:Config.paths.dataDir; CacheDir=$cacheDir; Jobs=[int]$script:HardwareProfile.CompileJobs; Mode=$effectiveMode; Version=[string]$vodkaPrepVersion
        LogDir=$script:LogPath; Marker=$marker
    }
    New-Item -ItemType Directory -Path $script:LogPath -Force | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $outLog = Join-Path $script:LogPath ('pipeline-prewarm-' + $stamp + '.stdout.log')
    $errLog = Join-Path $script:LogPath ('pipeline-prewarm-' + $stamp + '.stderr.log')
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Nebula - Préparation des pipelines'
    $form.Width = 560; $form.Height = 170; $form.StartPosition = 'CenterScreen'; $form.FormBorderStyle = 'FixedDialog'
    $form.ControlBox = $false; $form.MaximizeBox = $false; $form.MinimizeBox = $false; $form.TopMost = $true
    $label = New-Object System.Windows.Forms.Label
    $label.Text = 'Préparation VODKA ' + $effectiveMode + ' du cache shaders/pipelines. Le premier passage peut être long; le cache sera réutilisé ensuite.'
    $label.AutoSize = $false; $label.Left = 22; $label.Top = 20; $label.Width = 500; $label.Height = 54
    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Style = 'Marquee'; $bar.MarqueeAnimationSpeed = 24; $bar.Left = 22; $bar.Top = 88; $bar.Width = 500; $bar.Height = 22
    [void]$form.Controls.Add($label); [void]$form.Controls.Add($bar)
    $worker = New-Object System.ComponentModel.BackgroundWorker
    $doWork = {
        param($sender,$eventArgs)
        try {
            if ($prepInfo.Mode -in @('full','balanced','fast') -and [version]$prepInfo.Version -ge [version]'0.7.0') {
                $argsText = 'prepare-shaders "' + $prepInfo.GameDir + '" --prepare-mode ' + $prepInfo.Mode
            } else {
                $argsText = 'prepare-shaders --pipelines --jobs ' + [string]$prepInfo.Jobs + ' "' + $prepInfo.GameDir + '"'
            }
            $psi = New-Object System.Diagnostics.ProcessStartInfo
            $psi.FileName = $prepInfo.CorePath; $psi.Arguments = $argsText; $psi.WorkingDirectory = $prepInfo.CoreRoot
            $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
            $psi.EnvironmentVariables['LARP_DATA_DIR'] = $prepInfo.DataDir
            $psi.EnvironmentVariables['LARP_CACHE_DIR'] = $prepInfo.CacheDir
            $psi.EnvironmentVariables['LARP_GAME_DIR'] = $prepInfo.GameDir
            $proc = [System.Diagnostics.Process]::Start($psi)
            $stdoutTask = $proc.StandardOutput.ReadToEndAsync(); $stderrTask = $proc.StandardError.ReadToEndAsync()
            $proc.WaitForExit()
            $eventArgs.Result = [pscustomobject]@{ExitCode=$proc.ExitCode;Stdout=$stdoutTask.Result;Stderr=$stderrTask.Result;Error=''}
            $proc.Dispose()
        } catch { $eventArgs.Result = [pscustomobject]@{ExitCode=-1;Stdout='';Stderr='';Error=$_.Exception.Message} }
    }.GetNewClosure()
    $completed = {
        param($sender,$eventArgs)
        $result = $eventArgs.Result
        [IO.File]::WriteAllText($outLog,[string]$result.Stdout,[Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText($errLog,([string]$result.Error + [Environment]::NewLine + [string]$result.Stderr),[Text.UTF8Encoding]::new($false))
        if ($result.ExitCode -eq 0) {
            [IO.File]::WriteAllText($prepInfo.Marker,((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + [Environment]::NewLine),[Text.UTF8Encoding]::new($false))
            $script:PipelinePrepStatus = if ($prepInfo.Mode -eq 'fast') { 'Shaders traduits; les pipelines non préparés seront compilés à la demande.' } else { 'Préparation ' + $prepInfo.Mode + ' terminée; cache spécifique au GPU et au pilote.' }
        } else {
            $script:PipelinePrepStatus = 'Précompilation indisponible; VODKA compilera les pipelines à la demande.'
        }
        $form.Close()
    }.GetNewClosure()
    $worker.add_DoWork($doWork); $worker.add_RunWorkerCompleted($completed)
    $shown = { param($sender,$eventArgs) $worker.RunWorkerAsync() }.GetNewClosure()
    $form.add_Shown($shown)
    [System.Windows.Forms.Application]::Run($form)
    $worker.Dispose(); $form.Dispose()
}

function Start-GameDirect {
    if((Get-GameProcess).Count -gt 0){Message 'Le jeu tourne déjà. Ferme la session avant dʼen démarrer une autre.' 'Session en cours' 'Warning';return}
    if(Get-Process -Name 'vodka-launcher' -ErrorAction SilentlyContinue){Message 'Ferme le launcher VODKA avant de démarrer depuis Nebula, pour éviter que les deux interfaces écrivent les mêmes réglages.' 'VODKA est ouvert' 'Warning';return}
    if(-not (Test-Path -LiteralPath $script:CorePath)){Message "Cœur VODKA introuvable : $script:CorePath" 'Préparation impossible' 'Error';return}
    if(-not (Test-Path -LiteralPath $script:GameExe)){Message "Exécutable du jeu introuvable : $script:GameExe" 'Préparation impossible' 'Error';return}
    if(-not (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'D3D12'))){Message 'Runtime Direct3D 12 VODKA manquant. Le lancement est arrêté pour éviter un échec immédiat.' 'Runtime manquant' 'Error';return}
    if(-not (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'shader-replace'))){Message 'Le dossier shader-replace VODKA manque. Réinstalle les fichiers du runtime avant de lancer.' 'Runtime incomplet' 'Error';return}
    if(-not [string]::IsNullOrWhiteSpace([string]$script:LocalSettings.modsDirectory) -and -not (Test-Path -LiteralPath $script:LocalSettings.modsDirectory)){Message 'Le dossier de mods externe nʼexiste plus. Corrige-le dans la page Mods.' 'Pré-vérification' 'Warning';return}
    if($script:Controls.ContainsKey('upscaler') -and (Get-ComboValue $script:Controls.upscaler) -eq 'dlss' -and -not (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'dlss'))){Message 'Runtime DLSS absent du dossier VODKA. Vérifie les runtimes avant de lancer.' 'Runtime DLSS manquant' 'Error';return}
    if($script:Controls.ContainsKey('frame_generator') -and (Get-ComboValue $script:Controls.frame_generator) -eq 'dlss' -and (Get-ComboValue $script:Controls.frame_generation) -ne 'off' -and -not (Test-Path -LiteralPath (Join-Path $script:CoreRoot 'streamline'))){Message 'Streamline est absent. Installe ce runtime ou désactive Frame Generation avant de lancer.' 'Streamline manquant' 'Error';return}
    $frameSelection = if($script:Controls.ContainsKey('frame_generation')){Get-ComboValue $script:Controls.frame_generation}else{'off'}
    $frameGenerator = if($script:Controls.ContainsKey('frame_generator')){Get-ComboValue $script:Controls.frame_generator}else{'dlss'}
    $mfgPath = Join-Path $script:CoreRoot 'mfg\MFGUnlocker.dll'
    $mfgEnabled = $script:Controls.ContainsKey('useMfgUnlocker') -and [bool]$script:Controls.useMfgUnlocker.IsChecked -and (Test-Path -LiteralPath $mfgPath)
    $xeMfgReady = [string]$script:XeMfgStatus -like 'XeMFG prêt*'
    $frameGenSupported = $false
    if ($frameGenerator -eq 'dlss') { $frameGenSupported = [bool]($script:HardwareProfile.IsRtx40 -or $script:HardwareProfile.NativeMfg -or ($script:HardwareProfile.MfgUnlockerAvailable -and $mfgEnabled -and $xeMfgReady)) }
    elseif ($frameGenerator -eq 'fsr') { $frameGenSupported = [bool]$script:HardwareProfile.HasFsr }
    elseif ($frameGenerator -eq 'xess') { $frameGenSupported = [bool]($script:HardwareProfile.HasXeSsfG -and ($script:HardwareProfile.IsNvidiaRtx -or ($script:HardwareProfile.IsRadeonRdna2Plus -and $script:HardwareProfile.SupportsRadeonCore))) }
    if($frameSelection -ne 'off' -and -not $frameGenSupported) {
        Select-Combo $script:Controls.frame_generation 'off'
        Message 'Ce générateur ou ses runtimes ne sont pas confirmés pour cette carte et cette version de VODKA. Nebula le désactive pour éviter un échec au démarrage.' 'Mode graphique compatible' 'Warning'
    } elseif($frameGenerator -eq 'dlss' -and $frameSelection -in @('3x','4x','5x','6x') -and -not ($script:HardwareProfile.NativeMfg -or ($script:HardwareProfile.MfgUnlockerAvailable -and $mfgEnabled -and $xeMfgReady))) {
        Select-Combo $script:Controls.frame_generation '2x'
        Message 'Le mode multi-images choisi nécessite le MFG-Unlocker compatible ou une RTX 50 native. Nebula limite ce PC à 2×.' 'Frame Generation limitée' 'Warning'
    }
    if(-not (Save-CurrentSettings)){return}
    Invoke-PipelinePrewarm
    if($script:Controls.ContainsKey('modsEnabled')) {
        $script:LocalSettings.modsEnabled=[bool]$script:Controls.modsEnabled.IsChecked
        $script:LocalSettings.modsDirectory=[string]$script:Controls.modsDirectory.Text
        Save-LocalSettings
    }

    $ini=Read-Ini $script:SettingsPath
    $launch=$script:Config.launch
    $mfgPath=Join-Path $script:CoreRoot 'mfg\MFGUnlocker.dll'
    $environment=[ordered]@{
        LARP_DATA_DIR=[string]$script:Config.paths.dataDir
        LARP_CACHE_DIR=[string]$script:Config.paths.cacheDir
        LARP_GAME_DIR=[string]$script:Config.paths.gameDir
        LARP_MNK_BINDINGS=[string]$script:Config.paths.bindings
        LARP_DLSS_PATH=(Join-Path $script:CoreRoot 'dlss')
        LARP_STREAMLINE_DIR=(Join-Path $script:CoreRoot 'streamline')
        LARP_FSR_PATH=(Join-Path $script:CoreRoot 'fsr')
        LARP_MFG_UNLOCKER=$(if($launch.useMfgUnlocker -and (Test-Path $mfgPath)){$mfgPath}else{$null})
        LARP_RESOLUTION=$(if($launch.resolution -and $launch.resolution -ne 'default'){[string]$launch.resolution}else{$null})
        LARP_FRAME_RATE=$(if($ini.ContainsKey('frame_rate') -and $ini.frame_rate -ne 'default'){[string]$ini.frame_rate}else{$null})
        LARP_RAY_TRACING=[string]$ini.ray_tracing
        LARP_UPSCALER=[string]$ini.upscaler
        LARP_UPSCALER_SCALE=[string]$ini.upscaler_mode
        LARP_SHARPENING=[string]$ini.upscaler_sharpening
        LARP_MEMORY_SAVER=[string]$ini.memory_saver
        LARP_FRAME_GENERATOR=[string]$ini.frame_generator
        LARP_FRAME_GENERATION=[string]$ini.frame_generation
        LARP_REFLEX=[string]$ini.reflex
        LARP_DLSS_PRESET=$(if($launch.dlssPreset -and $launch.dlssPreset -ne 'default'){[string]$launch.dlssPreset}else{$null})
        LARP_TEXTURE_DETAIL=[string]$ini.texture_detail
        LARP_SUBRENDER_WORKERS=[string]$launch.subrenderWorkers
        # Leave VODKA's adaptive background worker scheduling in control of RAM/VRAM pressure.
        LARP_KEEP_GRAPHICS_PIPELINES=$null
        LARP_ASYNC_COMPUTE=$(if($launch.asyncCompute){'1'}else{'0'})
        LARP_LAZY_PIPELINES=$(if($launch.lazyPipelines){'1'}else{$null})
        LARP_VSYNC=$(if($launch.vsync){'1'}else{'0'})
        LARP_ALLOW_TEARING=$(if($launch.allowTearing){'1'}else{'0'})
        LARP_PERF_OVERLAY=$(if($launch.perfOverlay){if($launch.perfOverlayMode -in @('mini','medium')){[string]$launch.perfOverlayMode}else{'medium'}}else{$null})
        LARP_ULTRAWIDE=$(if($launch.ultrawide){'1'}else{$null})
        LARP_WEATHER_FIX=$(if($launch.weatherFix){'1'}else{$null})
        LARP_DS_TRIGGERS=$(if($launch.dsTriggers){'1'}else{'0'})
        LARP_MODS_DIR=$(if(-not [string]::IsNullOrWhiteSpace([string]$script:LocalSettings.modsDirectory)){[string]$script:LocalSettings.modsDirectory}else{$null})
        LARP_NO_MODS=$(if(-not $script:LocalSettings.modsEnabled){'1'}else{$null})
        LARP_HDR=$(if($ini.hdr -eq 'on'){'1'}else{$null})
        LARP_DEPTH_OF_FIELD=$(if($ini.depth_of_field -eq 'off'){'0'}else{$null})
        LARP_VIGNETTE=$(if($ini.vignette -eq 'off'){'0'}else{$null})
        LARP_AIM_VIGNETTE=$(if($ini.aim_vignette -eq 'off'){'0'}else{$null})
        LARP_DARK_EDGES=$(if($ini.dark_edges -eq 'off'){'0'}else{$null})
        LARP_HEAT_HAZE=$(if($ini.heat_haze -eq 'off'){'0'}else{$null})
    }
    $oldEnvironment=@{}
    foreach($key in $environment.Keys) {
        $oldEnvironment[$key]=[Environment]::GetEnvironmentVariable($key,'Process')
    }
    try {
        foreach($key in $environment.Keys) {
            if($null -eq $environment[$key]){[Environment]::SetEnvironmentVariable($key,$null,'Process')}
            else{[Environment]::SetEnvironmentVariable($key,[string]$environment[$key],'Process')}
        }
        New-Item -ItemType Directory -Path $script:LogPath -Force | Out-Null
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
        $outLog=Join-Path $script:LogPath "vodka-$stamp.stdout.log"
        $errLog=Join-Path $script:LogPath "vodka-$stamp.stderr.log"
        $arguments='run "' + $script:GameExe + '" --execute --console ' + [string]$launch.console
        if($launch.skipIntro){$arguments += ' -- -skipToIIS'}
        $process=Start-Process -FilePath $script:CorePath -ArgumentList $arguments -WorkingDirectory $script:CoreRoot -PassThru -RedirectStandardOutput $outLog -RedirectStandardError $errLog
        Message ("Nebula a démarré le jeu directement avec le cœur VODKA. PID " + $process.Id + [Environment]::NewLine + "Journaux : " + $script:LogPath) 'Lancement direct' 'Information'
        if($launch.autoMinimize){$script:Window.WindowState='Minimized'}
    } catch {
        Message ("Échec du lancement direct : " + $_.Exception.Message) 'Lancement échoué' 'Error'
    } finally {
        foreach($key in $environment.Keys) {
            if($null -eq $oldEnvironment[$key]){[Environment]::SetEnvironmentVariable($key,$null,'Process')}
            else{[Environment]::SetEnvironmentVariable($key,[string]$oldEnvironment[$key],'Process')}
        }
    }
}

function Refresh-Saves {
    if($null -eq $script:SaveList){return}
    $script:SaveList.Items.Clear()
    New-Item -ItemType Directory -Path $script:SaveBackupPath -Force | Out-Null
    foreach($file in (Get-ChildItem -LiteralPath $script:SaveBackupPath -Filter 'GTA6-save-*.zip' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)){
        $it=New-Object System.Windows.Controls.ListBoxItem
        $it.Content=('{0:dd/MM/yyyy HH:mm}  •  {1:N1} Mo' -f $file.LastWriteTime,($file.Length/1MB)); $it.Tag=$file.FullName
        [void]$script:SaveList.Items.Add($it)
    }
}

function Create-SaveBackup([switch]$Quiet) {
    if(-not (Test-Path -LiteralPath $script:SaveRoot)){Message "Dossier absent : $script:SaveRoot" 'Sauvegardes' 'Warning';return}
    if((Get-GameProcess).Count -gt 0){Message 'Ferme le jeu avant de créer une archive pour garantir un point de sauvegarde cohérent.' 'Jeu encore ouvert' 'Warning';return}
    if((Get-ChildItem -LiteralPath $script:SaveRoot -Recurse -File -ErrorAction SilentlyContinue | Measure-Object).Count -eq 0){Message 'Aucune sauvegarde trouvée dans le dossier VODKA.' 'Sauvegardes' 'Warning';return}
    try {
        New-Item -ItemType Directory -Path $script:SaveBackupPath -Force | Out-Null
        $name='GTA6-save-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.zip'
        $target=Join-Path $script:SaveBackupPath $name
        [System.IO.Compression.ZipFile]::CreateFromDirectory($script:SaveRoot,$target,[System.IO.Compression.CompressionLevel]::Optimal,$false)
        Refresh-Saves
        if(-not $Quiet){Message "Point de sauvegarde créé : $name"}
        return $target
    } catch { Message ("Échec de la sauvegarde : " + $_.Exception.Message) 'Sauvegarde échouée' 'Error' }
}

function Restore-SaveBackup {
    if($null -eq $script:SaveList.SelectedItem){Message 'Choisis une archive à restaurer.' 'Restauration' 'Warning';return}
    if((Get-GameProcess).Count -gt 0){Message 'Ferme le jeu avant de restaurer une sauvegarde.' 'Jeu encore ouvert' 'Warning';return}
    $answer=[System.Windows.MessageBox]::Show($script:Window,'La progression actuelle sera remplacée. Nebula va dʼabord créer une copie de sécurité. Continuer ?','Confirmer la restauration','YesNo','Warning')
    if($answer -ne 'Yes'){return}
    $sourceArchive=[string]$script:SaveList.SelectedItem.Tag
    $archive=Create-SaveBackup -Quiet
    if(-not $archive){return}
    try {
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
        $stage=$script:SaveRoot + '.restore-stage-' + $stamp
        $prior=$script:SaveRoot + '.before-restore-' + $stamp
        New-Item -ItemType Directory -Path $stage -Force | Out-Null
        Expand-Archive -LiteralPath $sourceArchive -DestinationPath $stage -Force
        if(Test-Path -LiteralPath $script:SaveRoot){[System.IO.Directory]::Move($script:SaveRoot,$prior)}
        try {[System.IO.Directory]::Move($stage,$script:SaveRoot)}
        catch {if(Test-Path -LiteralPath $prior){[System.IO.Directory]::Move($prior,$script:SaveRoot)};throw}
        Message 'Sauvegarde restaurée. Lʼétat précédent reste dans une archive et un dossier de retour.'
    } catch { Message ("Échec de restauration : " + $_.Exception.Message) 'Restauration échouée' 'Error' }
}

function Page-Saves {
    [void]$script:Stack.Children.Add((Header 'PROGRESSION / RESTORE POINTS' 'Tes sauvegardes, à lʼabri.' 'Archives locales du dossier de progression VODKA.'))
    $card=Panel 22; $body=New-Object System.Windows.Controls.StackPanel
    [void]$body.Children.Add((Txt 'POINTS DE RESTAURATION' 15 '#EEF4FA' 'SemiBold'))
    $script:SaveList=New-Object System.Windows.Controls.ListBox; $script:SaveList.Height=250; $script:SaveList.Margin=[System.Windows.Thickness]::new(0,12,0,12)
    $script:SaveList.Background=Brush '#0A1320'; $script:SaveList.Foreground=Brush '#E1EAF2'; $script:SaveList.BorderBrush=Brush '#2B3C4F'
    [void]$body.Children.Add($script:SaveList)
    $actions=New-Object System.Windows.Controls.WrapPanel
    [void]$actions.Children.Add((Button 'CRÉER UNE SAUVEGARDE' { Create-SaveBackup } $true))
    [void]$actions.Children.Add((Button 'RESTAURER LE POINT CHOISI' { Restore-SaveBackup }))
    [void]$actions.Children.Add((Button 'OUVRIR LES ARCHIVES' { Start-Process explorer.exe $script:SaveBackupPath }))
    [void]$body.Children.Add($actions)
    [void]$body.Children.Add((Txt 'Une restauration est bloquée pendant que le jeu tourne. Avant le remplacement, Nebula crée une archive de sécurité.' 11 '#A8B7C6'))
    [void]$body.Children.Add((Txt ('Source : ' + $script:SaveRoot) 9 '#73869A'))
    $card.Child=$body; [void]$script:Stack.Children.Add($card); Refresh-Saves
}

function Refresh-ModFiles {
    if($null -eq $script:ModsList){return}
    $script:ModsList.Items.Clear()
    if(-not (Test-Path -LiteralPath $script:ModsRoot)){
        $script:ModsList.Items.Add('Aucun dossier mods trouvé; il sera créé à la demande.') | Out-Null
        return
    }
    $files=@(Get-ChildItem -LiteralPath $script:ModsRoot -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @('.dll','.asi') })
    if($files.Count -eq 0){$script:ModsList.Items.Add('Aucun module .dll ou .asi détecté.') | Out-Null;return}
    foreach($file in $files){$script:ModsList.Items.Add(($file.Extension.ToUpperInvariant() + '  •  ' + $file.Name)) | Out-Null}
}

function Update-ZenixStatus {
    if($null -eq $script:ZenixStatusText){return}
    $asi=Join-Path $script:ModsRoot 'Zenix.asi'
    $hook=Join-Path $script:ModsRoot 'ViceHook.dll'
    $data=Join-Path $script:ModsRoot 'Zenix'
    $asiExpected=[string]$script:ZenixAsiSha256
    $hookExpected=[string]$script:ViceHookSha256
    if($asiExpected -notmatch '^[0-9a-fA-F]{64}$' -or $hookExpected -notmatch '^[0-9a-fA-F]{64}$') {
        $script:ZenixStatusText.Text='Le paquet autonome n''est pas inclus dans cette version de Nebula.'
        return
    }
    if((Test-Path -LiteralPath $asi -PathType Leaf) -and (Test-Path -LiteralPath $hook -PathType Leaf) -and (Test-Path -LiteralPath $data -PathType Container)) {
        try {
            if((Get-FileSha256 $asi) -ieq $asiExpected -and (Get-FileSha256 $hook) -ieq $hookExpected) {
                $script:ZenixStatusText.Text='Installé • Zenix 1.3.6 • Zenix.asi et ViceHook vérifiés.'
                return
            }
            $script:ZenixStatusText.Text='Une version différente de Zenix ou ViceHook est présente; Nebula en fera une sauvegarde.'
            return
        } catch { $script:ZenixStatusText.Text='Zenix est présent; la vérification SHA-256 a échoué.'; return }
    }
    $script:ZenixStatusText.Text='Pas encore installé dans le dossier mods de VODKA.'
}

function Install-ZenixStandalone {
    $packageHash=[string]$script:ZenixPackageSha256
    $asiExpected=[string]$script:ZenixAsiSha256
    $hookExpected=[string]$script:ViceHookSha256
    if($packageHash -notmatch '^[0-9a-fA-F]{64}$' -or $asiExpected -notmatch '^[0-9a-fA-F]{64}$' -or $hookExpected -notmatch '^[0-9a-fA-F]{64}$') {
        Message 'Cette compilation Nebula ne contient pas le paquet Zenix autonome.' 'Zenix indisponible' 'Warning'; return
    }
    if(-not [bool]$script:LocalSettings.modsEnabled) {
        Message 'Le chargement des mods est désactivé dans Nebula. Aucun fichier n''a été installé; active-le puis réessaie.' 'Mods désactivés' 'Warning'; return
    }
    $processNames=@([IO.Path]::GetFileNameWithoutExtension($script:CorePath),[IO.Path]::GetFileNameWithoutExtension($script:GameExe)) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique
    foreach($processName in $processNames) {
        if(Get-Process -Name $processName -ErrorAction SilentlyContinue) {
            Message 'Ferme le jeu et VODKA avant d''installer Zenix. Aucun fichier n''a été modifié.' 'Jeu en cours' 'Warning'; return
        }
    }
    if(-not (Test-Path -LiteralPath $script:CoreRoot -PathType Container)) {
        Message 'Le dossier du moteur VODKA sélectionné par Nebula est introuvable.' 'VODKA introuvable' 'Warning'; return
    }
    $package=Join-Path $script:AppDataPath 'mods\ZenixPackage.zip'
    $packageHashFile=Join-Path $script:AppDataPath 'mods\ZenixPackage.sha256'
    if(-not (Test-Path -LiteralPath $package -PathType Leaf) -or -not (Test-Path -LiteralPath $packageHashFile -PathType Leaf)) {
        Message 'Le paquet Zenix intégré est incomplet. Mets à jour Nebula puis réessaie.' 'Paquet Zenix absent' 'Error'; return
    }
    if((Get-FileSha256 $package) -ine $packageHash -or (Get-Content -LiteralPath $packageHashFile -Raw).Trim() -ine $packageHash) {
        Message 'Le contrôle SHA-256 du paquet Zenix a échoué. Aucun fichier du jeu n''a été modifié.' 'Vérification Zenix' 'Error'; return
    }

    $staging=Join-Path $script:AppDataPath ('zenix-staging-' + [guid]::NewGuid().ToString('N'))
    try { Expand-Archive -LiteralPath $package -DestinationPath $staging -Force } catch {
        Message ('Impossible d''ouvrir le paquet Zenix : ' + $_.Exception.Message) 'Paquet Zenix invalide' 'Error'; return
    }
    try {
        $sourceAsi=Join-Path $staging 'mods\Zenix.asi'
        $sourceHook=Join-Path $staging 'mods\ViceHook.dll'
        $sourceData=Join-Path $staging 'mods\Zenix'
        if(-not (Test-Path -LiteralPath $sourceAsi -PathType Leaf) -or -not (Test-Path -LiteralPath $sourceHook -PathType Leaf) -or -not (Test-Path -LiteralPath $sourceData -PathType Container) -or
           (Get-FileSha256 $sourceAsi) -ine $asiExpected -or (Get-FileSha256 $sourceHook) -ine $hookExpected) {
            Message 'Le contenu du paquet Zenix ne correspond pas à ses empreintes. Aucun fichier du jeu n''a été modifié.' 'Paquet Zenix invalide' 'Error'; return
        }
        if(Test-Path -LiteralPath (Join-Path $script:ModsRoot 'Kerosene.asi') -PathType Leaf) {
            Message 'Un ancien Kerosene.asi est encore dans le dossier mods. Mets ce fichier de côté avant installation de Zenix, pour éviter deux menus basés sur la même base.' 'Menu en double' 'Warning'; return
        }

        New-Item -ItemType Directory -Path $script:ModsRoot -Force | Out-Null
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
        $backupRoot=Join-Path $script:CoreRoot ('Nebula-Zenix-backups\' + $stamp)
        $destAsi=Join-Path $script:ModsRoot 'Zenix.asi'
        $destHook=Join-Path $script:ModsRoot 'ViceHook.dll'
        foreach($file in @(@{Source=$sourceAsi;Destination=$destAsi},@{Source=$sourceHook;Destination=$destHook})) {
            $replaceBackup=$null
            if(Test-Path -LiteralPath $file.Destination -PathType Leaf) {
                if((Get-FileSha256 $file.Destination) -ieq (Get-FileSha256 $file.Source)){continue}
                New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
                $replaceBackup=Join-Path $backupRoot ([IO.Path]::GetFileName($file.Destination))
            }
            $stagedFile=$file.Destination + '.new'
            try {
                Copy-Item -LiteralPath $file.Source -Destination $stagedFile -Force
                if($replaceBackup){[IO.File]::Replace($stagedFile,$file.Destination,$replaceBackup)}else{[IO.File]::Move($stagedFile,$file.Destination)}
            } catch {
                if(Test-Path -LiteralPath $stagedFile -PathType Leaf){Remove-Item -LiteralPath $stagedFile -Force -ErrorAction SilentlyContinue}
                throw
            }
        }

        $destData=Join-Path $script:ModsRoot 'Zenix'
        foreach($file in Get-ChildItem -LiteralPath $sourceData -File -Recurse) {
            $relative=$file.FullName.Substring($sourceData.Length).TrimStart('\')
            $target=Join-Path $destData $relative
            if($relative -match '^locales\\[^\\]+\.ini$' -and (Test-Path -LiteralPath $target -PathType Leaf)) {
                # Merge new locale keys, preserving the user's existing translations and comments.
                $known=@{}
                foreach($line in [IO.File]::ReadAllLines($target)) {
                    $equals=$line.IndexOf('=')
                    if($equals -gt 0){$known[$line.Substring(0,$equals).Trim()]=$true}
                }
                $missing=@()
                foreach($line in [IO.File]::ReadAllLines($file.FullName)) {
                    $equals=$line.IndexOf('=')
                    if($equals -le 0){continue}
                    $key=$line.Substring(0,$equals).Trim()
                    if(-not $known.ContainsKey($key)){$missing+=$line;$known[$key]=$true}
                }
                if($missing.Count -gt 0) {
                    $localeBackup=Join-Path $backupRoot ('data\' + $relative)
                    New-Item -ItemType Directory -Path ([IO.Path]::GetDirectoryName($localeBackup)) -Force | Out-Null
                    Copy-Item -LiteralPath $target -Destination $localeBackup -Force
                    [IO.File]::AppendAllText($target,[Environment]::NewLine + [string]::Join([Environment]::NewLine,$missing),[Text.UTF8Encoding]::new($false))
                }
                continue
            }
            if(-not (Test-Path -LiteralPath $target -PathType Leaf)) {
                $parent=[IO.Path]::GetDirectoryName($target)
                New-Item -ItemType Directory -Path $parent -Force | Out-Null
                Copy-Item -LiteralPath $file.FullName -Destination $target
            }
        }

        $legacyPlugin=Join-Path $script:CoreRoot 'menyooStuff\plugins\Zenix.dll'
        $legacyHash='5ef42f50e104ad8843e07ac769c0c4628f29c7c92d8e3bc3d325d5ea36788818'
        if((Test-Path -LiteralPath $legacyPlugin -PathType Leaf) -and (Get-FileSha256 $legacyPlugin) -ieq $legacyHash) {
            New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
            Move-Item -LiteralPath $legacyPlugin -Destination (Join-Path $backupRoot 'Zenix-Menyoo-plugin.dll')
        }

        if((Get-FileSha256 $destAsi) -ine $asiExpected -or (Get-FileSha256 $destHook) -ine $hookExpected) {
            Message 'La vérification après copie a échoué. Les sauvegardes sont conservées.' 'Installation Zenix' 'Error'; return
        }
        Update-ZenixStatus
        Message 'Zenix autonome est installé dans le dossier mods de VODKA. En jeu : F4 au clavier ou R1 + flèche gauche sur la manette; Insert ouvre le panneau de performances Zenix et F10 reste le panneau de réglages VODKA. Au premier lancement Zenix, ViceHook.ini sera sauvegardé et son rechargement clavier Insert désactivé; le combo manette reste actif. Aucun réglage graphique ni fichier Menyoo n''a été modifié.' 'Zenix installé' 'Information'
    } finally {
        if(Test-Path -LiteralPath $staging){Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue}
    }
}
function Page-Mods {
    [void]$script:Stack.Children.Add((Header 'MODS / VODKA MOD LOADER' 'Tes mods, sous contrôle.' 'Nebula installe Zenix comme menu autonome en jeu, indépendant de Menyoo.'))
    $card=Panel 22; $body=New-Object System.Windows.Controls.StackPanel
    [void]$body.Children.Add((Txt 'ZENIX · MODE HISTOIRE' 15 '#EEF4FA' 'SemiBold'))
    $script:ZenixStatusText=Txt '' 11 '#A9B8C6'
    [void]$body.Children.Add($script:ZenixStatusText)
    [void]$body.Children.Add((Txt 'Zenix est un menu de jeu autonome pour le mode histoire, sans Menyoo. Il se charge depuis VODKA\mods. Touche par défaut : F4; manette : R1 + flèche gauche. Les paramètres du jeu restent intacts.' 10 '#A9B8C6'))
    $zenixButtons=New-Object System.Windows.Controls.WrapPanel
    [void]$zenixButtons.Children.Add((Button 'INSTALLER / METTRE À JOUR ZENIX' { Install-ZenixStandalone } $true))
    [void]$zenixButtons.Children.Add((Button 'OUVRIR LE DOSSIER MODS VODKA' {
        New-Item -ItemType Directory -Path $script:ModsRoot -Force | Out-Null
        Start-Process explorer.exe $script:ModsRoot
    }))
    [void]$body.Children.Add($zenixButtons)

    [void]$body.Children.Add((Txt 'DOSSIER MODS VODKA' 15 '#EEF4FA' 'SemiBold'))
    [void]$body.Children.Add((Txt ('VODKA charge les fichiers .dll et .asi depuis : ' + $script:ModsRoot) 10 '#A9B8C6'))
    $script:ModsList=New-Object System.Windows.Controls.ListBox
    $script:ModsList.Height=190; $script:ModsList.Margin=[System.Windows.Thickness]::new(0,10,0,12)
    $script:ModsList.Background=Brush '#0A1320'; $script:ModsList.Foreground=Brush '#E1EAF2'; $script:ModsList.BorderBrush=Brush '#2B3C4F'
    [void]$body.Children.Add($script:ModsList)
    $toggle=ToggleRow 'modsEnabled' 'Autoriser le chargement des mods' 'Désactiver pour lancer le jeu sans le chargeur de mods.' ([bool]$script:LocalSettings.modsEnabled)
    [void]$body.Children.Add($toggle)
    [void]$body.Children.Add((Txt 'Dossier de mods externe optionnel' 12 '#E1E9F1' 'SemiBold'))
    $pathRow=New-Object System.Windows.Controls.WrapPanel
    $pathBox=New-Object System.Windows.Controls.TextBox
    $pathBox.Text=[string]$script:LocalSettings.modsDirectory; $pathBox.Width=540; $pathBox.Height=34
    $pathBox.Margin=[System.Windows.Thickness]::new(0,5,8,8); $pathBox.Padding=[System.Windows.Thickness]::new(8,5,8,5)
    $pathBox.Background=Brush '#0A1421'; $pathBox.Foreground=Brush '#E8F0F7'; $pathBox.BorderBrush=Brush '#34485C'
    $script:Controls['modsDirectory']=$pathBox
    [void]$pathRow.Children.Add($pathBox)
    [void]$pathRow.Children.Add((Button 'CHOISIR…' {
        $dialog=New-Object System.Windows.Forms.FolderBrowserDialog
        $dialog.Description='Choisis un dossier supplémentaire pour les mods VODKA.'
        if($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK){$pathBox.Text=$dialog.SelectedPath}
    }))
    [void]$body.Children.Add($pathRow)
    $buttons=New-Object System.Windows.Controls.WrapPanel
    [void]$buttons.Children.Add((Button 'ACTUALISER LA LISTE' { Refresh-ModFiles }))
    [void]$buttons.Children.Add((Button 'OUVRIR LE DOSSIER MODS' {
        New-Item -ItemType Directory -Path $script:ModsRoot -Force | Out-Null
        Start-Process explorer.exe $script:ModsRoot
    }))
    [void]$buttons.Children.Add((Button 'ENREGISTRER' {
        $script:LocalSettings.modsEnabled=[bool]$script:Controls.modsEnabled.IsChecked
        $script:LocalSettings.modsDirectory=[string]$script:Controls.modsDirectory.Text
        if(-not [string]::IsNullOrWhiteSpace($script:LocalSettings.modsDirectory) -and -not (Test-Path -LiteralPath $script:LocalSettings.modsDirectory)) {
            Message 'Le dossier externe indiqué est introuvable. Vérifie le chemin avant de sauvegarder.' 'Chemin invalide' 'Warning'; return
        }
        Save-LocalSettings; Message 'Options des mods enregistrées pour le prochain lancement.'
    } $true))
    [void]$body.Children.Add($buttons)
    [void]$body.Children.Add((Txt 'Zenix agit uniquement en mode histoire. La DLL Menyoo installée par une ancienne version de Nebula sera sauvegardée uniquement si son empreinte correspond exactement; tes configurations restent intactes.' 11 '#D1A889'))
    $card.Child=$body; [void]$script:Stack.Children.Add($card); Refresh-ModFiles; Update-ZenixStatus
}
function Page-Tools {
    [void]$script:Stack.Children.Add((Header 'TOOLS / RUNTIME' 'Outils & chemins' 'Nebula utilise VODKA directement; tu peux installer manuellement la dernière version vérifiée.'))
    $paths=Panel 20; $p=New-Object System.Windows.Controls.StackPanel
    [void]$p.Children.Add((Txt 'FICHIERS ACTIFS' 15 '#F0F5F9' 'SemiBold'))
    [void]$p.Children.Add((Txt ('MOTEUR VODKA ' + $script:VodkaVersion + ' • ' + $script:CorePath) 10 '#BBC8D6'))
    [void]$p.Children.Add((Txt ('JEU : ' + [string]$script:Config.paths.gameDir) 10 '#BBC8D6'))
    [void]$p.Children.Add((Txt ('PARAMÈTRES : ' + $script:SettingsPath) 10 '#BBC8D6'))
    [void]$p.Children.Add((Txt ('SAUVEGARDES : ' + $script:SaveRoot) 10 '#BBC8D6'))
    [void]$p.Children.Add((Button 'INSTALLER LA DERNIÈRE VERSION VODKA' { Update-NebulaEngine } $true))
    $paths.Child=$p; [void]$script:Stack.Children.Add($paths)
    $health=Panel 20; $h=New-Object System.Windows.Controls.StackPanel
    [void]$h.Children.Add((Txt 'PRÉ-VÉRIFICATION DE LANCEMENT' 14 '#F0F5F9' 'SemiBold'))
    $runtimeChecks = New-Object 'System.Collections.Generic.List[object]'
    [void]$runtimeChecks.Add(@('Cœur VODKA', $script:CorePath))
    [void]$runtimeChecks.Add(@('Exécutable du jeu', $script:GameExe))
    [void]$runtimeChecks.Add(@('Direct3D 12 runtime', (Join-Path $script:CoreRoot 'D3D12')))
    [void]$runtimeChecks.Add(@('Shader replacements', (Join-Path $script:CoreRoot 'shader-replace')))
    if ($script:HardwareProfile.IsNvidiaRtx) {
        [void]$runtimeChecks.Add(@('DLSS runtime', (Join-Path $script:CoreRoot 'dlss')))
        [void]$runtimeChecks.Add(@('Streamline', (Join-Path $script:CoreRoot 'streamline')))
        [void]$runtimeChecks.Add(@('MFG-Unlocker', (Join-Path $script:CoreRoot 'mfg\MFGUnlocker.dll')))
        [void]$runtimeChecks.Add(@('XeMFG (libxess_fg + libxell)', (Join-Path $script:CoreRoot 'mfg\RTXMFG-XeSS\libxess_fg.dll')))
    }
    if ($script:HardwareProfile.HasFsr) { [void]$runtimeChecks.Add(@('FSR runtime', (Join-Path $script:CoreRoot 'fsr'))) }
    if ($script:HardwareProfile.HasXeSsfG -and ($script:HardwareProfile.IsNvidiaRtx -or $script:HardwareProfile.IsRadeonRdna2Plus)) { [void]$runtimeChecks.Add(@('XeSS Frame Generation', (Join-Path $script:CoreRoot 'xess\libxess_fg.dll'))) }
    [void]$runtimeChecks.Add(@('Dossier de progression', $script:SaveRoot))
    foreach($check in $runtimeChecks) {
        $ok=Test-Path -LiteralPath $check[1]
        $state=if($ok){'PRÉSENT'}else{'ABSENT'}
        $color=if($ok){'#6FE0C8'}else{'#FF9D8F'}
        [void]$h.Children.Add((Txt ($state + '  •  ' + $check[0]) 10 $color 'SemiBold'))
    }
    [void]$h.Children.Add((Txt 'Cette vérification contrôle les chemins, pas lʼintégrité du jeu. Elle ne peut pas garantir zéro crash ni un nombre fixe de FPS.' 10 '#A8B7C6'))
    [void]$h.Children.Add((Txt ([string]$script:XeMfgStatus) 10 $(if([string]$script:XeMfgStatus -like 'XeMFG prêt*'){'#6FE0C8'}else{'#A8B7C6'})))
    [void]$h.Children.Add((Button 'OUVRIR LES JOURNAUX' {
        New-Item -ItemType Directory -Path $script:LogPath -Force | Out-Null
        Start-Process explorer.exe $script:LogPath
    }))
    $health.Child=$h; [void]$script:Stack.Children.Add($health)
    $runtime=Panel 20; $r=New-Object System.Windows.Controls.StackPanel
    [void]$r.Children.Add((Txt 'TOUCHES EN JEU' 14 '#F0F5F9' 'SemiBold'))
    [void]$r.Children.Add((Txt 'F9  HUD Nebula FPS / VRAM  •  F10  réglages en jeu  •  Alt+Entrée  plein écran fenêtré' 11 '#C1CEDA'))
    [void]$r.Children.Add((Txt 'Nebula utilise le moteur VODKA installé, conserve les caches, prépare les shaders selon le mode choisi et démarre le jeu directement.' 11 '#A8B7C6'))
    if ($script:HardwareProfile.IsRadeon) { [void]$r.Children.Add((Txt 'AMD Radeon RDNA 2+ : support expérimental dans VODKA 0.7+. Profil FSR, Frame Generation FSR/XeSS 2× facultative; DLSS et Reflex restent indisponibles.' 11 '#FFBD96' 'SemiBold')) }
    $dlss5Note = if ($script:HardwareProfile.IsRtx50) { 'DLSS 5 exige une RTX 50 et une intégration explicite du jeu; un simple ajout de DLL ne suffit pas.' } else { 'DLSS 5 nécessite une RTX 50; sur ce GPU, Nebula utilise les options DLSS réellement disponibles.' }
    [void]$r.Children.Add((Txt $dlss5Note 11 '#FFBD96' 'SemiBold'))
    [void]$r.Children.Add((Button 'LANCER LE JEU DIRECT' { Start-GameDirect } $true))
    $runtime.Child=$r; [void]$script:Stack.Children.Add($runtime)
}

try {
    Read-VodkaConfig
    $script:VodkaVersion = Get-VodkaVersion
    $script:HardwareProfile = Get-HardwareProfile
    Initialize-NewInstallGraphics
    Ensure-XeMfgRuntime -GpuName ([string]$script:HardwareProfile.GpuName)
    New-Item -ItemType Directory -Path $script:AppDataPath -Force | Out-Null
    $parsedVodkaVersion = [version]'0.0.0'
    if ([version]::TryParse([string]$script:VodkaVersion,[ref]$parsedVodkaVersion) -and $parsedVodkaVersion -lt [version]'0.6.3') { Invoke-PipelinePrewarm }
    elseif (Test-ExistingVodkaPipelineCache -CacheDir ([string]$script:Config.paths.cacheDir)) { $script:PipelinePrepStatus = 'Cache VODKA existant détecté; réutilisation active.' }
    else { $script:PipelinePrepStatus = 'Cache VODKA vide; préparation des shaders avant la première session.' }
    [xml]$xaml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Nebula Launcher" Width="1320" Height="860" MinWidth="1080" MinHeight="700"
        WindowStartupLocation="CenterScreen" WindowStyle="None" ResizeMode="CanResizeWithGrip"
        AllowsTransparency="False" Background="#0B1018" FontFamily="Segoe UI">
  <Border CornerRadius="20" BorderBrush="#30394B" BorderThickness="1" Background="#0B1018" SnapsToDevicePixels="True">
    <Grid ClipToBounds="True">
      <Grid.Background>
        <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
          <GradientStop Color="#0B1018" Offset="0"/>
          <GradientStop Color="#111927" Offset="0.52"/>
          <GradientStop Color="#17162A" Offset="1"/>
        </LinearGradientBrush>
      </Grid.Background>
      <Image x:Name="HeroArt" Stretch="UniformToFill" Opacity="0.10" IsHitTestVisible="False" ToolTip="Illustration de fond Nebula"/>
      <Rectangle Fill="#B80B1018" IsHitTestVisible="False"/>
      <Canvas IsHitTestVisible="False" Opacity="0.42" ClipToBounds="True">
        <Ellipse Width="520" Height="260" Canvas.Left="700" Canvas.Top="-140">
          <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#504F70FF" Offset="0"/><GradientStop Color="#004F70FF" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
        </Ellipse>
        <Ellipse Width="430" Height="210" Canvas.Left="1040" Canvas.Top="530">
          <Ellipse.Fill><RadialGradientBrush><GradientStop Color="#4456D9C8" Offset="0"/><GradientStop Color="#0056D9C8" Offset="1"/></RadialGradientBrush></Ellipse.Fill>
        </Ellipse>
      </Canvas>
      <Grid>
        <Grid.RowDefinitions><RowDefinition Height="68"/><RowDefinition Height="*"/><RowDefinition Height="30"/></Grid.RowDefinitions>
        <Border x:Name="HeaderDrag" Grid.Row="0" Background="#DD111722" BorderBrush="#273347" BorderThickness="0,0,0,1">
          <Grid Margin="24,0,18,0">
            <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
              <Border Width="40" Height="40" CornerRadius="13" Background="#20243D" BorderBrush="#6873E8" BorderThickness="1">
                <TextBlock Text="N" Foreground="#9FA8FF" FontSize="20" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Border>
              <StackPanel Margin="12,0,0,0" VerticalAlignment="Center">
                <TextBlock Text="NEBULA" Foreground="#F3F7FB" FontSize="15" FontWeight="Bold"/>
                <TextBlock Text="GTA VI  /  VODKA ENGINE" Foreground="#93A0B4" FontSize="9" FontWeight="SemiBold"/>
              </StackPanel>
              <Border Margin="22,0,0,0" Padding="11,6" CornerRadius="10" Background="#1B2032" BorderBrush="#343D56" BorderThickness="1">
                <TextBlock Text="NEBULA __VERSION__" Foreground="#AEB4FF" FontSize="9" FontWeight="Bold"/>
              </Border>
            </StackPanel>
            <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
              <Button x:Name="MinBtn" Content="—" Width="36" Height="32" Margin="0,0,8,0" Background="#1B2230" Foreground="#D4DBE6" BorderBrush="#344158" BorderThickness="1" FontSize="14"/>
              <Button x:Name="CloseBtn" Content="×" Width="36" Height="32" Background="#382735" Foreground="#F0A5B8" BorderBrush="#604456" BorderThickness="1" FontSize="18"/>
            </StackPanel>
          </Grid>
        </Border>
        <Grid Grid.Row="1">
          <Grid.ColumnDefinitions><ColumnDefinition Width="200"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <Border Grid.Column="0" Background="#D90B111A" BorderBrush="#283347" BorderThickness="0,0,1,0">
            <Grid Margin="12,18,12,16">
              <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
              <StackPanel x:Name="NavStack"/>
              <StackPanel Grid.Row="1">
                <Border CornerRadius="14" Background="#151D2A" BorderBrush="#2A3649" BorderThickness="1" Padding="14" Margin="0,0,0,10">
                  <StackPanel>
                    <TextBlock Text="RACCOURCIS" Foreground="#62D8C8" FontSize="9" FontWeight="Bold"/>
                    <TextBlock Text="F9  HUD FPS / VRAM" Foreground="#D0D9E5" FontSize="11" Margin="0,9,0,0"/>
                    <TextBlock Text="F10  RÉGLAGES EN JEU" Foreground="#D0D9E5" FontSize="11" Margin="0,5,0,0"/>
                    <TextBlock Text="F4  ZENIX • MODE HISTOIRE" Foreground="#D0D9E5" FontSize="11" Margin="0,5,0,0"/>
                  </StackPanel>
                </Border>
                <TextBlock Text="NEBULA  •  VODKA READY" Foreground="#8794A8" FontSize="8" HorizontalAlignment="Center"/>
              </StackPanel>
            </Grid>
          </Border>
          <ContentControl x:Name="PageHost" Grid.Column="1" ClipToBounds="True"/>
        </Grid>
        <Grid Grid.Row="2" Margin="18,0,18,0">
          <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <TextBlock Text="PROFILS LOCAUX  •  SAUVEGARDES  •  OPTIONS SOUS CONTRÔLE" Foreground="#929FB2" FontSize="8" VerticalAlignment="Center"/>
          <TextBlock x:Name="StatusText" Grid.Column="1" Text="VODKA PRÊT" Foreground="#62D8C8" FontSize="8" FontWeight="Bold" VerticalAlignment="Center"/>
        </Grid>
      </Grid>
    </Grid>
  </Border>
</Window>
'@
    $reader=New-Object System.Xml.XmlNodeReader $xaml
    $script:Window=[System.Windows.Markup.XamlReader]::Load($reader)
    $workArea=[System.Windows.SystemParameters]::WorkArea
    $targetWidth=[Math]::Min(1320.0,$workArea.Width)
    $targetHeight=[Math]::Min(860.0,$workArea.Height)
    $script:Window.MinWidth=[Math]::Min(1080.0,$targetWidth)
    $script:Window.MinHeight=[Math]::Min(700.0,$targetHeight)
    $script:Window.Width=$targetWidth
    $script:Window.Height=$targetHeight
    $script:PageHost=$script:Window.FindName('PageHost')
    $heroImage=$script:Window.FindName('HeroArt')
    $heroArtPath=Join-Path $script:AppDataPath 'assets\jason-lucia-robbery.jpg'
    if(Test-Path -LiteralPath $heroArtPath -PathType Leaf) {
        $heroBitmap=New-Object System.Windows.Media.Imaging.BitmapImage
        $heroBitmap.BeginInit(); $heroBitmap.CacheOption=[System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $heroBitmap.UriSource=[Uri]::new($heroArtPath,[UriKind]::Absolute); $heroBitmap.EndInit(); $heroBitmap.Freeze()
        $heroImage.Source=$heroBitmap
        [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($heroImage,[System.Windows.Media.BitmapScalingMode]::LowQuality)
    }
    $navStack=$script:Window.FindName('NavStack')
    $script:Window.FindName('MinBtn').Add_Click({$script:Window.WindowState='Minimized'})
    $script:Window.FindName('CloseBtn').Add_Click({$script:Window.Close()})
    $script:Window.FindName('HeaderDrag').Add_MouseLeftButtonDown({param($sender,$eventArgs) if($eventArgs.LeftButton -eq [System.Windows.Input.MouseButtonState]::Pressed){$script:Window.DragMove()}})
    foreach($entry in @(@('home','ACCUEIL'),@('graphics','GRAPHIQUES'),@('saves','SAUVEGARDES'),@('mods','MODS'),@('tools','OUTILS'))) {
        $name=$entry[0]; $button=Button $entry[1] {}
        $button.HorizontalContentAlignment='Left'; $button.Margin=[System.Windows.Thickness]::new(0,0,0,8); $button.Padding=[System.Windows.Thickness]::new(14,12,10,12)
        $handler={Set-Page $name}.GetNewClosure(); $button.Add_Click($handler)
        $script:NavButtons[$name]=$button; [void]$navStack.Children.Add($button)
    }
    $script:Window.FindName('MinBtn').Template=$script:ModernButtonTemplate
    $script:Window.FindName('CloseBtn').Template=$script:ModernButtonTemplate
    Set-Page 'graphics'
    Set-Page 'home'
    [void]$script:Window.ShowDialog()
} catch {
    try {
        New-Item -ItemType Directory -Path $script:AppDataPath -Force | Out-Null
        $failure=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + [Environment]::NewLine + $_.ToString() + [Environment]::NewLine + $_.ScriptStackTrace + [Environment]::NewLine
        [System.IO.File]::AppendAllText((Join-Path $script:AppDataPath 'startup-errors.log'),$failure,$script:Utf8NoBom)
    } catch { }
    [void][System.Windows.MessageBox]::Show(("Nebula ne peut pas démarrer :" + [Environment]::NewLine + $_.Exception.Message + [Environment]::NewLine + 'Détails : ' + (Join-Path $script:AppDataPath 'startup-errors.log')),'Nebula Launcher','OK','Error')
    exit 1
}

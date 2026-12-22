$ErrorActionPreference = 'Stop'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$utf8Bom = New-Object System.Text.UTF8Encoding($true)
$source = 'F:\AI ELF\dsh-migration'
$artifacts = 'F:\AI ELF\artifacts'
$work = Join-Path $artifacts 'dsh-migration'
$releaseRoot = Join-Path $work 'release'
$name = 'dsh-one-click-migration'
$version = '0.1.0'
$stageName = "$name-$version"
$stage = Join-Path $releaseRoot $stageName
$profile = 'C:\Users\Geetoy\.dsh\profiles\desktop'
$homeDsh = 'C:\Users\Geetoy\.dsh'

function Sha256([string]$Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Write-JsonNoBom([string]$Path, $Value) {
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [IO.File]::WriteAllText($Path, (($Value | ConvertTo-Json -Depth 20) + "`n"), $utf8NoBom)
}

if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null
$pluginsDir = Join-Path $stage 'plugins'
$payloadProfile = Join-Path $stage 'payload\profile'
$payloadHome = Join-Path $stage 'payload\home'
New-Item -ItemType Directory -Force -Path $pluginsDir, $payloadProfile, $payloadHome | Out-Null

# Copy the executable launcher and restore script. Windows PowerShell 5.1 reads non-ASCII scripts correctly only with a BOM.
Copy-Item -LiteralPath (Join-Path $source '一键恢复配置.cmd') -Destination (Join-Path $stage '一键恢复配置.cmd') -Force
[IO.File]::WriteAllText((Join-Path $stage 'Restore-DshSetup.ps1'), [IO.File]::ReadAllText((Join-Path $source 'Restore-DshSetup.ps1')), $utf8Bom)
[IO.File]::WriteAllText((Join-Path $stage '使用说明.txt'), [IO.File]::ReadAllText((Join-Path $source '使用说明.md')), $utf8Bom)

# Transportable bundles: two freshly packed local plugins plus the existing ai-elf tgz.
$bundled = @(
    @{ Name = 'ai-elf'; Version = '0.3.5-aielf.18'; Source = (Join-Path $artifacts 'ai-elf-0.3.5-aielf.18.tgz'); File = 'ai-elf-0.3.5-aielf.18.tgz' },
    @{ Name = 'ai-elf-device-browser'; Version = '0.2.0'; Source = (Join-Path $work 'ai-elf-device-browser-0.2.0.tgz'); File = 'ai-elf-device-browser-0.2.0.tgz' },
    @{ Name = '@local/dsh-scratchpad'; Version = '1.0.0'; Source = (Join-Path $work 'local-dsh-scratchpad-1.0.0.tgz'); File = 'local-dsh-scratchpad-1.0.0.tgz' }
)
foreach ($b in $bundled) {
    if (-not (Test-Path -LiteralPath $b.Source -PathType Leaf)) { throw ('missing bundled plugin: ' + $b.Source) }
    Copy-Item -LiteralPath $b.Source -Destination (Join-Path $pluginsDir $b.File) -Force
}

# Ordered, pinned dependency manifest. Placeholders are replaced with the extracted package folder at restore time.
$registryVersions = [ordered]@{
    'better-dsh-session-deletetool' = '0.8.7'
    'dsh-boot-suite' = '2.16.19'
    'dsh-claude-preset' = '1.0.4'
    'dsh-context' = '0.97.0'
    'dsh-island' = '0.6.5'
    'dsh-mnemon' = '0.5.67'
    'dsh-pet' = '0.4.14'
    'dshmarket' = '1.88.1'
}
$currentPkg = [IO.File]::ReadAllText((Join-Path $profile 'package.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$deps = [ordered]@{
    '@local/dsh-scratchpad' = 'file:__PACKAGE_ROOT__/plugins/local-dsh-scratchpad-1.0.0.tgz'
    'ai-elf' = 'file:__PACKAGE_ROOT__/plugins/ai-elf-0.3.5-aielf.18.tgz'
    'ai-elf-device-browser' = 'file:__PACKAGE_ROOT__/plugins/ai-elf-device-browser-0.2.0.tgz'
}
foreach ($k in $registryVersions.Keys) { $deps[$k] = $registryVersions[$k] }
$currentPkg.dependencies = $deps
Write-JsonNoBom (Join-Path $payloadProfile 'package.template.json') $currentPkg
Copy-Item -LiteralPath (Join-Path $profile 'pnpm-workspace.yaml') -Destination (Join-Path $payloadProfile 'pnpm-workspace.yaml') -Force

# Portable, non-secret profile preferences. The live cordis patch has no credentials (verified before packaging).
Copy-Item -LiteralPath (Join-Path $profile 'cordis.patch.yml') -Destination (Join-Path $payloadProfile 'cordis.patch.yml') -Force
foreach ($n in @('orb-permission.json', 'lasso-capture.json', 'selection-toolbar.json', 'millifraction-coordinates.json', 'orb-avatar.json', 'orb-avatar')) {
    $srcFile = Join-Path $profile $n
    if (-not (Test-Path -LiteralPath $srcFile)) { throw ('missing profile preference: ' + $n) }
    Copy-Item -LiteralPath $srcFile -Destination (Join-Path $payloadProfile $n) -Force
}

# Voice preferences: keep wake/voice settings, strip every secret-like field before writing to the payload.
$voice = [IO.File]::ReadAllText((Join-Path $profile 'orb-voice.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$redactedNames = @()
foreach ($prop in @($voice.PSObject.Properties)) {
    if ($prop.Name -match '(?i)(api.?key|secret|token|password|credential)') {
        $redactedNames += $prop.Name
        $voice.PSObject.Properties[$prop.Name].Value = ''
    }
}
Write-JsonNoBom (Join-Path $payloadProfile 'orb-voice.json') $voice

# Orb overlay/background model choices: point them at the signed-in account provider instead of a machine-local API provider.
$orbModels = [IO.File]::ReadAllText((Join-Path $profile 'orb-agent-models.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
foreach ($slot in @($orbModels.PSObject.Properties)) {
    if ($slot.Value) {
        if ($slot.Value.PSObject.Properties.Name -contains 'provider') { $slot.Value.provider = 'deepseek-account' }
        if ($slot.Value.PSObject.Properties.Name -contains 'model') { $slot.Value.model = 'deepseek-flash' }
        if ($slot.Value.PSObject.Properties.Name -contains 'reasoningEffort') { $slot.Value.reasoningEffort = 'max' }
    }
}
Write-JsonNoBom (Join-Path $payloadProfile 'orb-agent-models.json') $orbModels

# Home-level visual preferences (settings only; usage statistics, histories and memories are intentionally excluded).
$islandSettings = Join-Path $homeDsh 'dsh-island\settings.json'
if (-not (Test-Path -LiteralPath $islandSettings)) { throw 'missing dsh-island settings' }
New-Item -ItemType Directory -Force -Path (Join-Path $payloadHome 'dsh-island') | Out-Null
Copy-Item -LiteralPath $islandSettings -Destination (Join-Path $payloadHome 'dsh-island\settings.json') -Force

$wallpaper = [IO.File]::ReadAllText((Join-Path $homeDsh 'chat-wallpaper.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$videoName = '鲸鱼娘动态壁纸.mp4'
$wallpaper.videoId = '__DSH_HOME__/chat-wallpaper/loops/' + $videoName
Write-JsonNoBom (Join-Path $payloadHome 'chat-wallpaper.json') $wallpaper
$wallpaperVideo = Join-Path $homeDsh ('chat-wallpaper\loops\' + $videoName)
if (-not (Test-Path -LiteralPath $wallpaperVideo)) { throw 'missing custom chat wallpaper video' }
New-Item -ItemType Directory -Force -Path (Join-Path $payloadHome 'chat-wallpaper\loops') | Out-Null
Copy-Item -LiteralPath $wallpaperVideo -Destination (Join-Path $payloadHome ('chat-wallpaper\loops\' + $videoName)) -Force

# Manifest doubles as a human-auditable record of exactly what was synced.
$pluginRows = @()
foreach ($b in $bundled) {
    $dest = Join-Path $pluginsDir $b.File
    $pluginRows += [ordered]@{ name = $b.Name; version = $b.Version; spec = ('file:plugins/' + $b.File); size = (Get-Item -LiteralPath $dest).Length; sha256 = (Sha256 $dest) }
}
foreach ($k in $registryVersions.Keys) {
    $pluginRows += [ordered]@{ name = $k; version = $registryVersions[$k]; spec = $registryVersions[$k]; size = $null; sha256 = $null }
}
$manifest = [ordered]@{
    package = $name
    version = $version
    builtAt = (Get-Date).ToString('o')
    supported = [ordered]@{ os = 'Windows x64'; dshVersion = '0.3.0-rc.4'; bootstrap = 'DSH Desktop installed and signed in once; app closed while restoring' }
    sourceDevice = [ordered]@{ host = $env:COMPUTERNAME; profile = 'desktop'; dshVersion = '0.3.0-rc.4' }
    restore = [ordered]@{ launcher = '一键恢复配置.cmd'; entry = 'Restore-DshSetup.ps1'; target = '%USERPROFILE%\.dsh\profiles\desktop'; backup = '%USERPROFILE%\.dsh\migration-backups\pre-restore-*' }
    plugins = $pluginRows
    synced = @('cordis.patch.yml','theme(dark)','default model/reasoning','default agent preset','permissions','Computer Use switch','plugin list and versions','custom avatar','lasso/selection preferences','dsh-island position/scale','custom chat wallpaper','voice/wake preferences','orb overlay/background account-model choice')
    scrubbedFields = $redactedNames
    excluded = @('DeepSeek login credentials/tokens','API keys/passwords/TTS keys','mesh pairing state and device IDs','audit logs','sessions and transcripts','attachments and generated files','Documents/Memories','workspace paths','caches/runtimes/logs','update-check history')
}
Write-JsonNoBom (Join-Path $stage 'manifest.json') $manifest

# Human-readable checksums for every payload file except the checksum list itself.
$sumLines = @()
foreach ($f in @(Get-ChildItem -LiteralPath $stage -Recurse -File -Force | Where-Object { $_.Name -ne 'SHA256SUMS.txt' } | Sort-Object FullName)) {
    $rel = $f.FullName.Substring($stage.Length + 1).Replace('\', '/')
    $sumLines += ((Sha256 $f.FullName) + '  ' + $rel)
}
[IO.File]::WriteAllText((Join-Path $stage 'SHA256SUMS.txt'), (($sumLines -join "`n") + "`n"), $utf8NoBom)

# ZIP with UTF-8 entry names (the wallpaper filename is Chinese), fixed timestamps, and a single top-level folder.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zipPath = Join-Path $work ($stageName + '.zip')
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
[IO.Compression.ZipFile]::CreateFromDirectory($stage, $zipPath, [IO.Compression.CompressionLevel]::Optimal, $true, [Text.Encoding]::UTF8)
Write-Host ('stage=' + $stage)
Write-Host ('zip=' + $zipPath)
Write-Host ('zipBytes=' + (Get-Item -LiteralPath $zipPath).Length)
Write-Host ('zipSHA256=' + (Sha256 $zipPath))
Write-Host ('plugins=' + $pluginRows.Count)
Write-Host ('scrubbedFields=' + ($redactedNames -join ', '))

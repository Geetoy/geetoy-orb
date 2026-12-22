param(
    [string]$TargetDshHome = '',
    [string]$DshRoot = '',
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-Step([string]$Message) { Write-Host "[迁移] $Message" -ForegroundColor Cyan }
function Write-Ok([string]$Message) { Write-Host "[完成] $Message" -ForegroundColor Green }
function Fail([string]$Message) { Write-Host "[失败] $Message" -ForegroundColor Red; exit 1 }
function Read-JsonFile([string]$Path) {
    return ([IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) | ConvertFrom-Json)
}
function Normalize-PathForSpec([string]$Path) { return $Path.Replace('\', '/') }
function Test-DshRoot([string]$Root) {
    if ([string]::IsNullOrWhiteSpace($Root)) { return $false }
    $node = Join-Path $Root 'resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
    $pnpm = Join-Path $Root 'resources\runtime\primary-runtime\dependencies\pnpm\bin\pnpm.cjs'
    return ((Test-Path -LiteralPath $node -PathType Leaf) -and (Test-Path -LiteralPath $pnpm -PathType Leaf))
}
function Find-DshRoot([string]$Hint) {
    $candidates = New-Object System.Collections.Generic.List[string]
    $add = { param($p) if (-not [string]::IsNullOrWhiteSpace($p)) { $candidates.Add($p) } }
    & $add $Hint
    if ($env:DSH_DESKTOP_ROOT) { & $add $env:DSH_DESKTOP_ROOT }
    if ($env:DSH_NODE_EXECUTABLE) { & $add (Split-Path -Parent $env:DSH_NODE_EXECUTABLE) }
    # A currently running Desktop still tells us where it is installed. The
    # default-profile check above prevents modifying a live profile.
    foreach ($proc in @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -eq 'DeepSeek Harness' })) {
        try { if ($proc.Path) { & $add (Split-Path -Parent $proc.Path) } } catch { }
    }
    $localPrograms = Join-Path $env:LOCALAPPDATA 'Programs'
    if (Test-Path -LiteralPath $localPrograms) {
        foreach ($dir in @(Get-ChildItem -LiteralPath $localPrograms -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'deepseek|harness' })) {
            & $add $dir.FullName
        }
    }
    & $add (Join-Path $env:LOCALAPPDATA 'Programs\DeepSeek Harness')
    & $add (Join-Path $env:ProgramFiles 'DeepSeek Harness')
    if (${env:ProgramFiles(x86)}) { & $add (Join-Path ${env:ProgramFiles(x86)} 'DeepSeek Harness') }
    foreach ($drive in @('C', 'D', 'E', 'F', 'G', 'H')) {
        & $add ($drive + ':\DeepSeek Harness')
    }
    # Start-menu shortcuts catch custom install folders chosen in the installer.
    $shell = $null
    try { $shell = New-Object -ComObject WScript.Shell } catch { }
    foreach ($menu in @((Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'), (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'))) {
        if (Test-Path -LiteralPath $menu) {
            foreach ($lnk in @(Get-ChildItem -LiteralPath $menu -Filter '*DeepSeek*.lnk' -Recurse -ErrorAction SilentlyContinue)) {
                try { if ($shell) { $target = $shell.CreateShortcut($lnk.FullName).TargetPath; if ($target) { & $add (Split-Path -Parent $target) } } } catch { }
            }
        }
    }
    foreach ($candidate in $candidates) {
        try {
            $full = [IO.Path]::GetFullPath($candidate.TrimEnd('\', '/'))
            if ((Test-DshRoot $full) -and ($script:seenCandidates -notcontains $full)) {
                $script:seenCandidates += $full
                return $full
            }
        } catch { }
    }
    return $null
}

$script:seenCandidates = @()
$packageRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not (Test-Path -LiteralPath (Join-Path $packageRoot 'manifest.json'))) {
    Fail '找不到迁移包内容。请先把压缩包完整解压，再运行解压目录里的“一键恢复配置.cmd”。'
}
$manifest = Read-JsonFile (Join-Path $packageRoot 'manifest.json')

if ([string]::IsNullOrWhiteSpace($TargetDshHome)) {
    $TargetDshHome = Join-Path $env:USERPROFILE '.dsh'
}
$targetHome = [IO.Path]::GetFullPath($TargetDshHome)
$defaultHome = [IO.Path]::GetFullPath((Join-Path $env:USERPROFILE '.dsh'))
$isDefaultHome = [string]::Equals($targetHome.TrimEnd('\'), $defaultHome.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)
$profileDir = Join-Path $targetHome 'profiles\desktop'

# Never modify a live profile. Do not kill DSH automatically either.
if ($isDefaultHome) {
    $running = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -eq 'DeepSeek Harness' })
    if ($running.Count -gt 0) {
        Fail '检测到 DeepSeek Harness 正在运行。请先保存当前工作，完全退出 DSH Desktop，然后再次双击“一键恢复配置.cmd”。'
    }
}

$dshRoot = Find-DshRoot $DshRoot
if (-not $dshRoot) {
    Write-Host '没有自动找到 DeepSeek Harness Desktop 的安装目录。' -ForegroundColor Yellow
    Write-Host '请右键桌面上的 DSH 快捷方式 →“打开文件所在的位置”，把它上层的安装目录复制到下面。'
    Write-Host '例如：E:\DeepSeek Harness'
    $entered = Read-Host '请输入安装目录（可直接留空取消）'
    if ($entered) { $dshRoot = Find-DshRoot $entered }
}
if (-not $dshRoot) { Fail '没有找到 DSH 自带运行时。请确认本机已安装 DeepSeek Harness Desktop，或右键本脚本用 -DshRoot 指定安装目录。' }

$nodeExe = Join-Path $dshRoot 'resources\runtime\primary-runtime\dependencies\node\bin\node.exe'
$pnpmCjs = Join-Path $dshRoot 'resources\runtime\primary-runtime\dependencies\pnpm\bin\pnpm.cjs'
Write-Step ("DSH 安装目录：" + $dshRoot)
Write-Step ("目标配置目录：" + $profileDir)

if (-not (Test-Path -LiteralPath $profileDir -PathType Container)) {
    Fail '目标电脑还没有 DSH 的 desktop 配置档案。请先安装并启动一次 DeepSeek Harness Desktop，完成登录，然后退出 DSH 再运行迁移包。'
}
$targetPackagePath = Join-Path $profileDir 'package.json'
if (-not (Test-Path -LiteralPath $targetPackagePath -PathType Leaf)) {
    Fail '目标 desktop 配置档案里没有 package.json。请先启动一次 DSH Desktop 让它完成初始化，再完全退出后重试。'
}

$existingPackage = Read-JsonFile $targetPackagePath
$existingCustom = @()
if ($existingPackage.dependencies) {
    $existingCustom = @($existingPackage.dependencies.PSObject.Properties | Where-Object { $_.Name -notlike '@deepseek-ai/*' })
}
if (($existingCustom.Count -gt 0) -and (-not $Force)) {
    Write-Host ("目标配置已经装有 " + $existingCustom.Count + " 个额外插件。迁移会先备份现有配置，再替换成迁移包清单，可能改变你在这台电脑上已有的设置。") -ForegroundColor Yellow
    $answer = Read-Host '继续迁移吗？输入 Y 回车继续，其他任意输入取消'
    if ($answer -notin @('Y', 'y')) { Write-Host '已取消，没有修改目标配置。'; exit 0 }
}

# Back up every existing piece that this migration may overwrite/replace.
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $targetHome 'migration-backups'
$backupDir = Join-Path $backupRoot ('pre-restore-' + $stamp)
New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
$backupTargets = @('profiles\desktop\package.json', 'profiles\desktop\pnpm-workspace.yaml', 'profiles\desktop\pnpm-lock.yaml', 'profiles\desktop\cordis.patch.yml')
foreach ($rel in $backupTargets) {
    $source = Join-Path $targetHome $rel
    if (Test-Path -LiteralPath $source -PathType Leaf) {
        $dest = Join-Path $backupDir $rel
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
        Copy-Item -LiteralPath $source -Destination $dest -Force
    }
}
Write-Step ("已备份现有配置到：" + $backupDir)

try {
    # 1) Restore the dependency manifest, replacing this-PC paths by bundled tgz files.
    $templatePath = Join-Path $packageRoot 'payload\profile\package.template.json'
    $packageText = [IO.File]::ReadAllText($templatePath, [Text.Encoding]::UTF8)
    $packageText = $packageText.Replace('__PACKAGE_ROOT__', (Normalize-PathForSpec $packageRoot)).TrimStart([char]0xFEFF)
    [IO.File]::WriteAllText($targetPackagePath, $packageText, $Utf8NoBom)
    Copy-Item -LiteralPath (Join-Path $packageRoot 'payload\profile\pnpm-workspace.yaml') -Destination (Join-Path $profileDir 'pnpm-workspace.yaml') -Force
    $lockPath = Join-Path $profileDir 'pnpm-lock.yaml'
    if (Test-Path -LiteralPath $lockPath) { Remove-Item -LiteralPath $lockPath -Force }

    Write-Step '正在安装预配置的全部插件（首次下载约需几分钟，请保持网络连接，不要关闭黑窗口）…'
    Push-Location -LiteralPath $profileDir
    try {
        & $nodeExe $pnpmCjs install --reporter=append-only
        $pnpmExit = $LASTEXITCODE
    } finally {
        Pop-Location
    }
    if ($pnpmExit -ne 0) { throw ("插件依赖安装失败，pnpm 退出码 " + $pnpmExit) }

    # 2) Restore curated, portable settings and user-facing assets. Credentials,
    #    login tokens, chats, memory databases and machine identifiers are not in this payload.
    $profilePayload = Join-Path $packageRoot 'payload\profile'
    foreach ($item in @(Get-ChildItem -LiteralPath $profilePayload -Force | Where-Object { $_.Name -notin @('package.template.json', 'pnpm-workspace.yaml') })) {
        Copy-Item -LiteralPath $item.FullName -Destination (Join-Path $profileDir $item.Name) -Recurse -Force
    }
    $homePayload = Join-Path $packageRoot 'payload\home'
    if (Test-Path -LiteralPath $homePayload) {
        foreach ($item in @(Get-ChildItem -LiteralPath $homePayload -Force)) {
            $dest = Join-Path $targetHome $item.Name
            Copy-Item -LiteralPath $item.FullName -Destination $dest -Recurse -Force
        }
    }
    # The wallpaper preference contains an absolute video path; point it at this PC's DSH home.
    $wallpaperJsonPath = Join-Path $targetHome 'chat-wallpaper.json'
    if (Test-Path -LiteralPath $wallpaperJsonPath) {
        $wallpaper = [IO.File]::ReadAllText($wallpaperJsonPath, [Text.Encoding]::UTF8).Replace('__DSH_HOME__', (Normalize-PathForSpec $targetHome))
        [IO.File]::WriteAllText($wallpaperJsonPath, $wallpaper, $Utf8NoBom)
    }

    # 3) Verify that every declared dependency has a real installed package.
    $installed = Read-JsonFile $targetPackagePath
    $missing = @()
    foreach ($dep in $installed.dependencies.PSObject.Properties) {
        $depDir = Join-Path $profileDir ('node_modules\' + ($dep.Name.Replace('/', '\')))
        if (-not (Test-Path -LiteralPath (Join-Path $depDir 'package.json') -PathType Leaf)) { $missing += $dep.Name }
    }
    if ($missing.Count -gt 0) { throw ("以下插件没有安装完整：" + ($missing -join ', ')) }
    $requiredSettings = @('cordis.patch.yml', 'orb-voice.json', 'lasso-capture.json', 'orb-avatar', 'selection-toolbar.json')
    $missingSettings = @()
    foreach ($name in $requiredSettings) {
        if (-not (Test-Path -LiteralPath (Join-Path $profileDir $name))) { $missingSettings += $name }
    }
    if ($missingSettings.Count -gt 0) { throw ("以下设置文件没有恢复成功：" + ($missingSettings -join ', ')) }
    if (-not (Test-Path -LiteralPath (Join-Path $targetHome 'dsh-island\settings.json'))) { throw 'dsh-island 配置文件没有恢复成功。' }
    if (-not (Test-Path -LiteralPath (Join-Path $targetHome 'chat-wallpaper\loops\鲸鱼娘动态壁纸.mp4'))) { throw '聊天动态壁纸文件没有恢复成功。' }
} catch {
    Write-Host ("迁移中断：" + $_.Exception.Message) -ForegroundColor Red
    Write-Host ("原配置备份在：" + $backupDir) -ForegroundColor Yellow
    Write-Host '请把以上错误信息保留；需要回滚时可从该备份目录取回原文件。' -ForegroundColor Yellow
    exit 1
}

$report = @{
    package = $manifest.package
    version = $manifest.version
    restoredAt = (Get-Date).ToString('o')
    targetDshHome = $targetHome
    dshRoot = $dshRoot
    backupDir = $backupDir
    plugins = @($installed.dependencies.PSObject.Properties | ForEach-Object { $_.Name })
} | ConvertTo-Json -Depth 5
$reportPath = Join-Path $backupDir 'restore-report.json'
[IO.File]::WriteAllText($reportPath, $report, $Utf8NoBom)

Write-Ok '插件、主题、默认模型、权限、预设和界面偏好已恢复到这台电脑。'
Write-Ok '现在可以重新打开 DeepSeek Harness Desktop，并用你的 DeepSeek 账号登录（登录凭据不会随迁移包复制）。'
Write-Host ('迁移记录：' + $reportPath)
exit 0

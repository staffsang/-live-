param(
    [switch]$RestoreOnly,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$TargetPaths
)

$ErrorActionPreference = 'Stop'

# ==============================================================================
# IM@S Live 特效字幕启动器 (方案 B：PotPlayer 独立隔离配置)
# 功能：
#   1. 拖拽字体文件夹或字体文件(.ttf/.otf/.ttc)到 .bat -> 免管理员批量安装字体
#   2. 双击或拖拽视频到 .bat -> 备份原有 PotPlayer 配置 -> 临时启用 VSFilterMod
#      并关闭内置字幕 -> 启动 PotPlayer -> 退出后自动还原原有配置
# ==============================================================================

$BackupDir = Join-Path $env:TEMP 'IMAS_Live_PotPlayer_Backup'
$PendingFile = Join-Path $BackupDir 'pending_restore.json'
$VsfilterDownloadUrl = 'https://github.com/hoshinohikari/VSFilterMod/releases/download/r5.2/VSFilterMod_bin.rar'
$ClsidAutoLoad = '{9852A670-F845-491B-9BE6-EBD841B8A613}'
$ClsidManual = '{93A22E7A-5091-45EF-BA61-6DA26156A5D0}'

$MediaTypeGuids = @(
    '{00000000-0000-0000-0000-000000000000}',
    '{00000000-0000-0000-0000-000000000000}',
    '{73646976-0000-0010-8000-00AA00389B71}',
    '{32595559-0000-0010-8000-00AA00389B71}',
    '{73646976-0000-0010-8000-00AA00389B71}',
    '{32315659-0000-0010-8000-00AA00389B71}',
    '{73646976-0000-0010-8000-00AA00389B71}',
    '{30323449-0000-0010-8000-00AA00389B71}',
    '{73646976-0000-0010-8000-00AA00389B71}',
    '{56555949-0000-0010-8000-00AA00389B71}',
    '{73646976-0000-0010-8000-00AA00389B71}',
    '{E436EB7E-524F-11CE-9F53-0020AF0BA770}',
    '{73646976-0000-0010-8000-00AA00389B71}',
    '{E436EB7B-524F-11CE-9F53-0020AF0BA770}',
    '{73646976-0000-0010-8000-00AA00389B71}',
    '{E436EB7C-524F-11CE-9F53-0020AF0BA770}',
    '{73646976-0000-0010-8000-00AA00389B71}',
    '{E436EB7D-524F-11CE-9F53-0020AF0BA770}',
    '{73747874-0000-0010-8000-00AA00389B71}',
    '{E436EB8E-524F-11CE-9F53-0020AF0BA770}'
)

function Write-Info($msg) { Write-Host "[信息] $msg" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "[完成] $msg" -ForegroundColor Green }
function Write-Warn($msg) { Write-Host "[注意] $msg" -ForegroundColor Yellow }
function Write-Err($msg)  { Write-Host "[错误] $msg" -ForegroundColor Red }

function Restore-PotPlayerState {
    if (-not (Test-Path $PendingFile)) {
        return $false
    }

    Write-Info '检测到未还原的 PotPlayer 隔离配置备份，正在恢复原状...'
    $state = Get-Content -Path $PendingFile -Raw -Encoding UTF8 | ConvertFrom-Json

    if ($state.Mode -eq 'INI') {
        if ($state.IniBackupPath -and (Test-Path $state.IniBackupPath)) {
            Copy-Item -Path $state.IniBackupPath -Destination $state.IniPath -Force
            Remove-Item -Path $state.IniBackupPath -Force -ErrorAction SilentlyContinue
        }
    }
    elseif ($state.Mode -eq 'Registry') {
        $regOverrideNative = $state.RegOverrideNative
        $regSettingsNative = $state.RegSettingsNative
        $regOverridePs = "Registry::$regOverrideNative"
        $regSettingsPs = "Registry::$regSettingsNative"

        if (Test-Path $regOverridePs) {
            Remove-Item -Path $regOverridePs -Recurse -Force -ErrorAction SilentlyContinue
        }
        if ($state.HadOverride -and $state.OverrideBackupFile -and (Test-Path $state.OverrideBackupFile)) {
            & reg.exe import $state.OverrideBackupFile | Out-Null
            Remove-Item -Path $state.OverrideBackupFile -Force -ErrorAction SilentlyContinue
        }

        if ($state.CaptionExisted) {
            if (-not (Test-Path $regSettingsPs)) {
                New-Item -Path $regSettingsPs -Force | Out-Null
            }
            Set-ItemProperty -Path $regSettingsPs -Name 'CaptionVisible' -Value ([int]$state.OriginalCaptionVisible) -Type DWord
        }
        else {
            if (Test-Path $regSettingsPs) {
                Remove-ItemProperty -Path $regSettingsPs -Name 'CaptionVisible' -ErrorAction SilentlyContinue
            }
        }
    }

    Remove-Item -Path $PendingFile -Force -ErrorAction SilentlyContinue
    Write-Ok '已完整还原你原有的 PotPlayer 配置。'
    return $true
}

function Install-UserFonts([string[]]$Paths) {
    $fontFiles = New-Object System.Collections.Generic.List[System.IO.FileInfo]
    $fontExts = @('.ttf', '.otf', '.ttc')

    foreach ($p in $Paths) {
        if (-not (Test-Path $p)) { continue }
        $item = Get-Item $p
        if ($item.PSIsContainer) {
            Get-ChildItem -Path $item.FullName -Recurse -File | Where-Object {
                $fontExts -contains $_.Extension.ToLowerInvariant()
            } | ForEach-Object { $fontFiles.Add($_) }
        }
        elseif ($fontExts -contains $item.Extension.ToLowerInvariant()) {
            $fontFiles.Add($item)
        }
    }

    if ($fontFiles.Count -eq 0) {
        return $false
    }

    $userFontDir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
    if (-not (Test-Path $userFontDir)) {
        New-Item -Path $userFontDir -ItemType Directory -Force | Out-Null
    }
    $regFontPath = 'HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts'
    if (-not (Test-Path $regFontPath)) {
        New-Item -Path $regFontPath -Force | Out-Null
    }

    $count = 0
    foreach ($f in $fontFiles) {
        $dest = Join-Path $userFontDir $f.Name
        Copy-Item -Path $f.FullName -Destination $dest -Force
        $suffix = if ($f.Extension.ToLowerInvariant() -eq '.otf') { ' (OpenType)' } else { ' (TrueType)' }
        $fontRegName = "$($f.BaseName)$suffix"
        Set-ItemProperty -Path $regFontPath -Name $fontRegName -Value $dest -Type String
        $count++
        Write-Host "  + 已安装字体: $($f.Name)"
    }

    Write-Ok "共安装 $count 个字体到当前用户字体库（无需重启，重新打开播放器即可生效）。"
    return $true
}

function Find-PotPlayer {
    $candidates = @(
        @{ Arch = 64; Reg = 'HKCU:\Software\DAUM\PotPlayer64'; ExeName = 'PotPlayerMini64.exe'; ConfigKey = 'PotPlayerMini64' },
        @{ Arch = 64; Reg = 'HKLM:\SOFTWARE\DAUM\PotPlayer64'; ExeName = 'PotPlayerMini64.exe'; ConfigKey = 'PotPlayerMini64' },
        @{ Arch = 32; Reg = 'HKCU:\Software\DAUM\PotPlayer';   ExeName = 'PotPlayerMini.exe';   ConfigKey = 'PotPlayerMini' },
        @{ Arch = 32; Reg = 'HKLM:\SOFTWARE\DAUM\PotPlayer';   ExeName = 'PotPlayerMini.exe';   ConfigKey = 'PotPlayerMini' },
        @{ Arch = 32; Reg = 'HKLM:\SOFTWARE\WOW6432Node\DAUM\PotPlayer'; ExeName = 'PotPlayerMini.exe'; ConfigKey = 'PotPlayerMini' }
    )

    foreach ($c in $candidates) {
        if (Test-Path $c.Reg) {
            $props = Get-ItemProperty $c.Reg -ErrorAction SilentlyContinue
            $exePath = $props.ProgramPath
            $folder = $props.ProgramFolder
            if ($exePath -and (Test-Path $exePath)) {
                return @{
                    Arch       = $c.Arch
                    ExePath    = $exePath
                    Folder     = (Split-Path $exePath -Parent)
                    ProcessName = [System.IO.Path]::GetFileNameWithoutExtension($exePath)
                    ConfigKey  = $c.ConfigKey
                }
            }
            if ($folder -and (Test-Path (Join-Path $folder $c.ExeName))) {
                $full = Join-Path $folder $c.ExeName
                return @{
                    Arch       = $c.Arch
                    ExePath    = $full
                    Folder     = $folder
                    ProcessName = [System.IO.Path]::GetFileNameWithoutExtension($full)
                    ConfigKey  = $c.ConfigKey
                }
            }
        }
    }

    $fallbackPaths = @(
        @{ Arch = 64; Path = "$env:ProgramFiles\DAUM\PotPlayer\PotPlayerMini64.exe"; ConfigKey = 'PotPlayerMini64' },
        @{ Arch = 32; Path = "${env:ProgramFiles(x86)}\DAUM\PotPlayer\PotPlayerMini.exe"; ConfigKey = 'PotPlayerMini' },
        @{ Arch = 32; Path = "$env:ProgramFiles\DAUM\PotPlayer\PotPlayerMini.exe"; ConfigKey = 'PotPlayerMini' }
    )
    foreach ($f in $fallbackPaths) {
        if ($f.Path -and (Test-Path $f.Path)) {
            return @{
                Arch       = $f.Arch
                ExePath    = $f.Path
                Folder     = (Split-Path $f.Path -Parent)
                ProcessName = [System.IO.Path]::GetFileNameWithoutExtension($f.Path)
                ConfigKey  = $f.ConfigKey
            }
        }
    }
    return $null
}

function Test-ComRegistered([string]$Clsid, [int]$Arch) {
    $paths = @(
        "Registry::HKEY_CLASSES_ROOT\CLSID\$Clsid\InprocServer32",
        "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\CLSID\$Clsid\InprocServer32"
    )
    if ($Arch -eq 32) {
        $paths += "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\WOW6432Node\CLSID\$Clsid\InprocServer32"
    }
    foreach ($p in $paths) {
        if (Test-Path $p) {
            $dll = (Get-ItemProperty $p -ErrorAction SilentlyContinue).'(default)'
            if ($dll -and (Test-Path $dll)) {
                return $dll
            }
        }
    }
    return $null
}

function Ensure-VSFilterMod([hashtable]$PotInfo) {
    $registeredDll = Test-ComRegistered -Clsid $ClsidAutoLoad -Arch $PotInfo.Arch
    $targetDll = Join-Path $PotInfo.Folder 'VSFilterMod.dll'

    if ($registeredDll -and (Test-Path $targetDll)) {
        return $targetDll
    }
    if ($registeredDll -and (Test-Path $registeredDll)) {
        return $registeredDll
    }

    $archTag = if ($PotInfo.Arch -eq 64) { 'x64' } else { 'x86' }
    $localCandidates = @(
        (Join-Path $PSScriptRoot 'VSFilterMod.dll'),
        (Join-Path $PSScriptRoot "$archTag\VSFilterMod.dll"),
        (Join-Path $PSScriptRoot "VSFilterMod\$archTag\VSFilterMod.dll")
    )
    $sourceDll = $localCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1

    if (-not $sourceDll -and -not (Test-Path $targetDll)) {
        Write-Warn "未检测到 VSFilterMod.dll，尝试从 GitHub Release 自动下载 ($archTag)..."
        $tmpDlDir = Join-Path $BackupDir 'dl'
        if (-not (Test-Path $tmpDlDir)) { New-Item -Path $tmpDlDir -ItemType Directory -Force | Out-Null }
        $rarFile = Join-Path $tmpDlDir 'VSFilterMod_bin.rar'
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest -Uri $VsfilterDownloadUrl -OutFile $rarFile -UseBasicParsing
            $extractDir = Join-Path $tmpDlDir 'extracted'
            New-Item -Path $extractDir -ItemType Directory -Force | Out-Null

            $extracted = $false
            $sevenZip = @("$env:ProgramFiles\7-Zip\7z.exe", "${env:ProgramFiles(x86)}\7-Zip\7z.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
            $winRar = @("$env:ProgramFiles\WinRAR\UnRAR.exe", "${env:ProgramFiles(x86)}\WinRAR\UnRAR.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1

            if ($sevenZip) {
                & $sevenZip x $rarFile "-o$extractDir" -y | Out-Null
                $extracted = $true
            }
            elseif ($winRar) {
                & $winRar x -y $rarFile "$extractDir\" | Out-Null
                $extracted = $true
            }
            elseif (Get-Command tar.exe -ErrorAction SilentlyContinue) {
                & tar.exe -xf $rarFile -C $extractDir 2>$null
                if ($LASTEXITCODE -eq 0) { $extracted = $true }
            }

            if ($extracted) {
                $found = Get-ChildItem -Path $extractDir -Filter 'VSFilterMod.dll' -Recurse | Where-Object {
                    $_.FullName -match $archTag
                } | Select-Object -First 1
                if ($found) { $sourceDll = $found.FullName }
            }
        }
        catch {
            Write-Warn "自动下载或解压失败：$($_.Exception.Message)"
        }
    }

    if (-not (Test-Path $targetDll)) {
        if (-not $sourceDll) {
            throw "未能自动获取 $archTag 版本的 VSFilterMod.dll。请手动从 https://github.com/hoshinohikari/VSFilterMod/releases/tag/r5.2 下载对应版本并放到本脚本同目录或 PotPlayer 安装目录后重试。"
        }
    }

    Write-Info '首次使用需要复制并注册 VSFilterMod.dll（将请求管理员权限，仅此一次）...'
    $regsvrExe = if ($PotInfo.Arch -eq 32 -and [Environment]::Is64BitOperatingSystem) {
        "$env:WINDIR\SysWOW64\regsvr32.exe"
    }
    else {
        "$env:WINDIR\System32\regsvr32.exe"
    }

    $elevCmd = if ((Test-Path $targetDll) -or (-not $sourceDll)) {
        "`"$regsvrExe`" /s `"$targetDll`""
    }
    else {
        "Copy-Item -Path `"$sourceDll`" -Destination `"$targetDll`" -Force; `"$regsvrExe`" /s `"$targetDll`""
    }

    $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $elevCmd) -Verb RunAs -Wait -PassThru
    if ($proc.ExitCode -ne 0) {
        throw "管理员注册 VSFilterMod.dll 失败（退出码：$($proc.ExitCode)）。"
    }

    Write-Ok "VSFilterMod.dll 注册完成：$targetDll"
    return $targetDll
}

function Write-FilterOverrideEntry([string]$BaseRegPs, [string]$Slot, [string]$DllPath, [string]$Name, [string]$Clsid, [int]$Merit) {
    $slotPath = Join-Path $BaseRegPs $Slot
    New-Item -Path $slotPath -Force | Out-Null
    Set-ItemProperty -Path $slotPath -Name 'Type' -Value 1 -Type DWord
    Set-ItemProperty -Path $slotPath -Name 'Disabled' -Value 0 -Type DWord
    Set-ItemProperty -Path $slotPath -Name 'Path' -Value $DllPath -Type String
    Set-ItemProperty -Path $slotPath -Name 'Name' -Value $Name -Type String
    Set-ItemProperty -Path $slotPath -Name 'CLSID' -Value $Clsid -Type String
    for ($i = 0; $i -lt $MediaTypeGuids.Count; $i++) {
        $propName = ('mod{0:D4}' -f $i)
        Set-ItemProperty -Path $slotPath -Name $propName -Value $MediaTypeGuids[$i] -Type String
    }
    Set-ItemProperty -Path $slotPath -Name 'FilterType' -Value 0 -Type DWord
    Set-ItemProperty -Path $slotPath -Name 'Merit' -Value $Merit -Type DWord
    Set-ItemProperty -Path $slotPath -Name 'MeritHi' -Value 0 -Type DWord
}

# ==============================================================================
# 主流程
# ==============================================================================
if (-not (Test-Path $BackupDir)) {
    New-Item -Path $BackupDir -ItemType Directory -Force | Out-Null
}

# 1. 启动先检查是否有上次崩溃残留的未恢复配置
$restored = Restore-PotPlayerState
if ($RestoreOnly) {
    if (-not $restored) {
        Write-Info '当前没有待还原的配置备份。'
    }
    exit 0
}

# 2. 若拖入了字体文件或字体文件夹，优先执行字体批量安装
$videoArgs = @()
if ($TargetPaths -and $TargetPaths.Count -gt 0) {
    $installedFonts = Install-UserFonts -Paths $TargetPaths
    if ($installedFonts) {
        $nonFontTargets = $TargetPaths | Where-Object {
            if (-not (Test-Path $_)) { return $false }
            $it = Get-Item $_
            if ($it.PSIsContainer) { return $false }
            return (@('.ttf', '.otf', '.ttc') -notcontains $it.Extension.ToLowerInvariant())
        }
        if (-not $nonFontTargets) {
            exit 0
        }
        $videoArgs = @($nonFontTargets)
    }
    else {
        $videoArgs = @($TargetPaths)
    }
}

# 3. 检测 PotPlayer 安装
$pot = Find-PotPlayer
if (-not $pot) {
    throw '未检测到已安装的 PotPlayer。请先安装 PotPlayer（https://potplayer.daum.net/）后再运行本启动器。'
}
Write-Info "检测到 PotPlayer ($($pot.Arch)位)：$($pot.ExePath)"

# 4. 确保当前没有运行中的 PotPlayer（避免退出时覆盖配置）
$running = Get-Process -Name $pot.ProcessName -ErrorAction SilentlyContinue
if ($running) {
    Write-Warn "检测到 PotPlayer 正在运行。为防止配置冲突并确保退出后能完整还原，请先关闭 PotPlayer。"
    $ans = Read-Host '输入 Y 自动关闭当前 PotPlayer 并继续，或直接回车取消'
    if ($ans -match '^[Yy]$') {
        $running | Stop-Process -Force
        Start-Sleep -Milliseconds 600
    }
    else {
        Write-Info '已取消启动。'
        exit 0
    }
}

# 5. 确保 VSFilterMod.dll 就位并已注册
$dllPath = Ensure-VSFilterMod -PotInfo $pot

# 6. 方案 B：备份原有配置 -> 写入临时隔离配置 -> 启动 PotPlayer -> 退出后还原
$iniPath = Join-Path $pot.Folder "$($pot.ConfigKey).ini"
$isIniMode = Test-Path $iniPath

try {
    if ($isIniMode) {
        $iniBackup = Join-Path $BackupDir "$($pot.ConfigKey).ini.bak"
        Copy-Item -Path $iniPath -Destination $iniBackup -Force
        @{
            Mode          = 'INI'
            IniPath       = $iniPath
            IniBackupPath = $iniBackup
        } | ConvertTo-Json | Set-Content -Path $PendingFile -Encoding UTF8

        $iniContent = Get-Content -Path $iniPath -Raw -Encoding Unicode
        if ($iniContent -match '(?m)^CaptionVisible=') {
            $iniContent = [regex]::Replace($iniContent, '(?m)^CaptionVisible=.*', 'CaptionVisible=0')
            Set-Content -Path $iniPath -Value $iniContent -Encoding Unicode
        }
        Write-Warn '检测到你的 PotPlayer 处于便携 INI 模式：已临时关闭内置字幕并备份 INI；若 INI 中尚未添加过 VSFilterMod，首次请在 PotPlayer 内按一次教程挂载外部滤镜。'
    }
    else {
        $regRootNative = "HKEY_CURRENT_USER\Software\DAUM\$($pot.ConfigKey)"
        $regOverrideNative = "$regRootNative\Override"
        $regSettingsNative = "$regRootNative\Settings"
        $regOverridePs = "Registry::$regOverrideNative"
        $regSettingsPs = "Registry::$regSettingsNative"

        $hadOverride = Test-Path $regOverridePs
        $overrideBak = Join-Path $BackupDir 'override_backup.reg'
        if ($hadOverride) {
            & reg.exe export $regOverrideNative $overrideBak /y | Out-Null
        }

        $captionExisted = $false
        $origCaption = 1
        if (Test-Path $regSettingsPs) {
            $prop = Get-ItemProperty -Path $regSettingsPs -Name 'CaptionVisible' -ErrorAction SilentlyContinue
            if ($null -ne $prop) {
                $captionExisted = $true
                $origCaption = [int]$prop.CaptionVisible
            }
        }

        @{
            Mode                   = 'Registry'
            RegOverrideNative      = $regOverrideNative
            RegSettingsNative      = $regSettingsNative
            HadOverride            = $hadOverride
            OverrideBackupFile     = $overrideBak
            CaptionExisted         = $captionExisted
            OriginalCaptionVisible = $origCaption
        } | ConvertTo-Json | Set-Content -Path $PendingFile -Encoding UTF8

        if (Test-Path $regOverridePs) {
            Remove-Item -Path $regOverridePs -Recurse -Force
        }
        Write-FilterOverrideEntry -BaseRegPs $regOverridePs -Slot '0000' -DllPath $dllPath -Name 'DirectVobSub (auto-loading version)' -Clsid $ClsidAutoLoad -Merit 8388610
        Write-FilterOverrideEntry -BaseRegPs $regOverridePs -Slot '0001' -DllPath $dllPath -Name 'DirectVobSub' -Clsid $ClsidManual -Merit 2097152

        $endSlot = Join-Path $regOverridePs '0002'
        New-Item -Path $endSlot -Force | Out-Null
        Set-ItemProperty -Path $endSlot -Name 'Type' -Value ([uint32]4294967294) -Type DWord

        if (-not (Test-Path $regSettingsPs)) {
            New-Item -Path $regSettingsPs -Force | Out-Null
        }
        Set-ItemProperty -Path $regSettingsPs -Name 'CaptionVisible' -Value 0 -Type DWord
        Write-Ok '已进入 Live 特效字幕隔离模式（原有配置已安全备份）。'
    }

    Write-Info '正在启动 PotPlayer，关闭播放器窗口后将自动恢复原有配置...'
    if ($videoArgs.Count -gt 0) {
        $quotedArgs = $videoArgs | ForEach-Object { "`"$_`"" }
        $p = Start-Process -FilePath $pot.ExePath -ArgumentList $quotedArgs -PassThru
    }
    else {
        $p = Start-Process -FilePath $pot.ExePath -PassThru
    }
    $p | Wait-Process
}
finally {
    Restore-PotPlayerState | Out-Null
}

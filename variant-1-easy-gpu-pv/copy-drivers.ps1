# =============================================================================
# Вариант 1: Easy-GPU-PV — Копирование GPU-драйверов в гостевую ВМ
# =============================================================================
# Копирует драйверы GPU с хоста в запущенную гостевую ВМ через PowerShell Direct.
# Версии драйверов на хосте и в ВМ должны совпадать.
# =============================================================================

#Requires -RunAsAdministrator

param(
    [Parameter(Mandatory = $true)]
    [string]$VMName,

    [string]$GuestDriveLetter = "C",
    [string]$HostDriverPath   = "$env:SystemRoot\System32\DriverStore\FileRepository"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step {
    param([string]$Message)
    Write-Host "`n==> $Message" -ForegroundColor Cyan
}
function Write-Success {
    param([string]$Message)
    Write-Host "    [OK] $Message" -ForegroundColor Green
}
function Write-Warn {
    param([string]$Message)
    Write-Host "    [WARN] $Message" -ForegroundColor Yellow
}

# ---------------------------------------------------------------------------
# 1. Проверяем, что ВМ запущена
# ---------------------------------------------------------------------------
Write-Step "Проверка состояния ВМ '$VMName'..."
$vm = Get-VM -Name $VMName -ErrorAction Stop
if ($vm.State -ne "Running") {
    throw "ВМ '$VMName' должна быть запущена. Текущее состояние: $($vm.State)"
}
Write-Success "ВМ запущена."

# ---------------------------------------------------------------------------
# 2. Находим папки драйверов GPU на хосте
# ---------------------------------------------------------------------------
Write-Step "Поиск GPU-драйверов на хосте в '$HostDriverPath'..."

$gpuDriverPatterns = @("nv_*", "iigd_*", "amdkm*", "nvlddmkm*")
$driverFolders = @()

foreach ($pattern in $gpuDriverPatterns) {
    $found = Get-ChildItem -Path $HostDriverPath -Directory -Filter $pattern -ErrorAction SilentlyContinue
    $driverFolders += $found
}

if ($driverFolders.Count -eq 0) {
    throw "GPU-драйверы не найдены в '$HostDriverPath'. Убедитесь, что драйвер GPU установлен на хосте."
}

Write-Success "Найдено папок драйверов: $($driverFolders.Count)"
$driverFolders | ForEach-Object { Write-Host "    - $($_.FullName)" -ForegroundColor Gray }

# ---------------------------------------------------------------------------
# 3. Копируем драйверы в ВМ через PowerShell Direct (Copy-VMFile)
# ---------------------------------------------------------------------------
Write-Step "Копирование драйверов в ВМ (это может занять несколько минут)..."

$destBase = "${GuestDriveLetter}:\Windows\System32\DriverStore\FileRepository"

foreach ($folder in $driverFolders) {
    $files = Get-ChildItem -Path $folder.FullName -Recurse -File
    foreach ($file in $files) {
        $relativePath = $file.FullName.Substring($HostDriverPath.Length).TrimStart('\')
        $destPath = Join-Path $destBase $relativePath

        try {
            Copy-VMFile -Name $VMName -SourcePath $file.FullName `
                        -DestinationPath $destPath `
                        -CreateFullPath -FileSource Host
        } catch {
            Write-Warn "Не удалось скопировать: $($file.FullName) -> $destPath : $_"
        }
    }
    Write-Success "Скопирована папка: $($folder.Name)"
}

# ---------------------------------------------------------------------------
# 4. Копируем системные DLL, необходимые для GPU-P
# ---------------------------------------------------------------------------
Write-Step "Копирование системных DLL для GPU-P..."

$gpuDlls = @(
    "nvapi64.dll",
    "nvwgf2umx.dll",
    "nvcuda.dll",
    "nvEncodeAPI64.dll",
    "nvml.dll"
)

$sysDir = "$env:SystemRoot\System32"
$destSysDir = "${GuestDriveLetter}:\Windows\System32"

foreach ($dll in $gpuDlls) {
    $src = Join-Path $sysDir $dll
    if (Test-Path $src) {
        $dest = Join-Path $destSysDir $dll
        try {
            Copy-VMFile -Name $VMName -SourcePath $src `
                        -DestinationPath $dest `
                        -CreateFullPath -FileSource Host
            Write-Success "Скопирован: $dll"
        } catch {
            Write-Warn "Не удалось скопировать $dll : $_"
        }
    }
}

Write-Host "`n[ГОТОВО] Драйверы скопированы в ВМ '$VMName'." -ForegroundColor Green
Write-Host "Перезагрузите ВМ и проверьте GPU в Диспетчере устройств." -ForegroundColor Green

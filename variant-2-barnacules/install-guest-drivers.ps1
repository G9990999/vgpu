# =============================================================================
# Вариант 2: Barnacules — Установка драйверов в гостевой ОС
# =============================================================================
# Запускается ВНУТРИ гостевой ВМ (не на хосте) для регистрации GPU-P драйверов.
# Требует: драйверы уже скопированы в ВМ через ShareGPUWithHyperVClient.ps1
# =============================================================================

#Requires -RunAsAdministrator

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step {
    param([string]$Message)
    Write-Host "`n>> $Message" -ForegroundColor Cyan
}
function Write-Success {
    param([string]$Message)
    Write-Host "   [+] $Message" -ForegroundColor Green
}
function Write-Warn {
    param([string]$Message)
    Write-Host "   [!] $Message" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Magenta
Write-Host "  install-guest-drivers.ps1 — Установка GPU-P драйверов" -ForegroundColor Magenta
Write-Host "  (запускать ВНУТРИ гостевой ВМ)" -ForegroundColor Magenta
Write-Host "==========================================================" -ForegroundColor Magenta

# ---------------------------------------------------------------------------
# 1. Проверяем, что запущены в гостевой среде
# ---------------------------------------------------------------------------
Write-Step "Проверка окружения..."
$isVM = (Get-WmiObject Win32_ComputerSystem).Model
Write-Host "   Модель системы: $isVM" -ForegroundColor Gray
if ($isVM -notmatch "Virtual") {
    Write-Warn "Этот скрипт предназначен для запуска в гостевой ВМ. Продолжение..."
}

# ---------------------------------------------------------------------------
# 2. Ищем папку DriverStore с скопированными GPU-драйверами
# ---------------------------------------------------------------------------
Write-Step "Поиск GPU-драйверов в DriverStore..."
$driverStorePath = "$env:SystemRoot\System32\DriverStore\FileRepository"

$patterns = @("nv_*", "amdkm*", "iigd_*")
$driverFolders = @()
foreach ($p in $patterns) {
    $found = Get-ChildItem $driverStorePath -Directory -Filter $p -ErrorAction SilentlyContinue
    $driverFolders += $found
}

if ($driverFolders.Count -eq 0) {
    Write-Host "[ОШИБКА] GPU-драйверы не найдены в '$driverStorePath'." -ForegroundColor Red
    Write-Host "Убедитесь, что ShareGPUWithHyperVClient.ps1 был запущен на хосте." -ForegroundColor Red
    exit 1
}

Write-Success "Найдено папок драйверов: $($driverFolders.Count)"
$driverFolders | ForEach-Object { Write-Host "    - $($_.Name)" -ForegroundColor Gray }

# ---------------------------------------------------------------------------
# 3. Устанавливаем (регистрируем) драйверы через pnputil
# ---------------------------------------------------------------------------
Write-Step "Установка GPU-драйверов через pnputil..."

$installedCount = 0
foreach ($folder in $driverFolders) {
    $infFiles = Get-ChildItem $folder.FullName -Filter "*.inf" -ErrorAction SilentlyContinue
    foreach ($inf in $infFiles) {
        Write-Host "   Установка: $($inf.Name)" -ForegroundColor Gray
        $result = & pnputil.exe /add-driver $inf.FullName /install 2>&1
        if ($LASTEXITCODE -eq 0) {
            Write-Success "Установлен: $($inf.Name)"
            $installedCount++
        } else {
            Write-Warn "Предупреждение при установке $($inf.Name): $result"
        }
    }
}

if ($installedCount -eq 0) {
    Write-Warn "Ни один .inf файл драйвера не установлен. Проверьте DriverStore вручную."
} else {
    Write-Success "Успешно установлено драйверов: $installedCount"
}

# ---------------------------------------------------------------------------
# 4. Проверяем обнаружение GPU
# ---------------------------------------------------------------------------
Write-Step "Проверка обнаружения GPU..."
Start-Sleep -Seconds 2

$gpuDevices = Get-PnpDevice -Class Display -ErrorAction SilentlyContinue
if ($gpuDevices) {
    Write-Success "Обнаружены GPU-устройства:"
    $gpuDevices | Format-Table FriendlyName, Status, InstanceId -AutoSize
} else {
    Write-Warn "GPU-устройства не обнаружены. Может потребоваться перезагрузка."
}

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "  Готово! Рекомендуется перезагрузить ВМ." -ForegroundColor Green
Write-Host "  После перезагрузки проверьте Диспетчер устройств." -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green

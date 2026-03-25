# =============================================================================
# Вариант 1: Easy-GPU-PV — Конфигурация ВМ для GPU Partitioning
# =============================================================================
# Применяет или изменяет параметры GPU-P для существующей ВМ.
# Можно запускать повторно для изменения распределения ресурсов GPU.
# =============================================================================

#Requires -RunAsAdministrator

param(
    [Parameter(Mandatory = $true)]
    [string]$VMName,

    # Доля ресурсов GPU (0.0 - 1.0). По умолчанию: 50% всех ресурсов.
    [ValidateRange(0.05, 1.0)]
    [double]$GPUResourceFraction = 0.5,

    # Размер Low MMIO в ГБ (обычно 1)
    [int]$LowMMIOGB = 1,

    # Размер High MMIO в ГБ (обычно 32)
    [int]$HighMMIOGB = 32,

    # Показать текущие настройки и выйти
    [switch]$ShowCurrent
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step { param([string]$M); Write-Host "`n==> $M" -ForegroundColor Cyan }
function Write-Success { param([string]$M); Write-Host "    [OK] $M" -ForegroundColor Green }
function Write-Info { param([string]$M); Write-Host "    [i] $M" -ForegroundColor Gray }

# ---------------------------------------------------------------------------
# Показать текущие настройки
# ---------------------------------------------------------------------------
Write-Step "Получение текущих настроек ВМ '$VMName'..."
$vm = Get-VM -Name $VMName -ErrorAction Stop

$gpuAdapter = Get-VMGpuPartitionAdapter -VMName $VMName -ErrorAction SilentlyContinue
if ($null -ne $gpuAdapter) {
    Write-Info "Текущие параметры GPU Partition Adapter:"
    $gpuAdapter | Format-List
} else {
    Write-Info "GPU Partition Adapter ещё не настроен."
}

Write-Info "MMIO: Low=$([math]::Round($vm.LowMemoryMappedIoSpace/1GB,1))GB, High=$([math]::Round($vm.HighMemoryMappedIoSpace/1GB,1))GB"

if ($ShowCurrent) { exit 0 }

# ---------------------------------------------------------------------------
# Проверяем, что ВМ остановлена перед изменением GPU-P настроек
# ---------------------------------------------------------------------------
if ($vm.State -ne "Off") {
    throw "ВМ '$VMName' должна быть остановлена для изменения GPU-P настроек. Состояние: $($vm.State)"
}

# ---------------------------------------------------------------------------
# Вычисляем значения разделения на основе GPUResourceFraction
# ---------------------------------------------------------------------------
# Максимальное значение счётчика (100% ресурсов) = 100000000
$maxValue = 100000000
$allocValue = [int64]($maxValue * $GPUResourceFraction)
$minValue   = [int64]($allocValue * 0.8)   # Минимум = 80% от выделенного

Write-Step "Применение настроек GPU Partitioning (доля: $([int]($GPUResourceFraction * 100))%)..."

$gpuParams = @{
    VMName                 = $VMName
    MinPartitionVRAM       = $minValue
    MaxPartitionVRAM       = $allocValue
    OptimalPartitionVRAM   = $allocValue
    MinPartitionEncode     = $minValue
    MaxPartitionEncode     = $allocValue
    OptimalPartitionEncode = $allocValue
    MinPartitionDecode     = $minValue
    MaxPartitionDecode     = $allocValue
    OptimalPartitionDecode = $allocValue
    MinPartitionCompute    = $minValue
    MaxPartitionCompute    = $allocValue
    OptimalPartitionCompute= $allocValue
}

Set-VMGpuPartitionAdapter @gpuParams
Write-Success "GPU Partition Adapter настроен."

# ---------------------------------------------------------------------------
# Настройка MMIO
# ---------------------------------------------------------------------------
Write-Step "Настройка MMIO..."
Set-VM -VMName $VMName -LowMemoryMappedIoSpace  ($LowMMIOGB  * 1GB)
Set-VM -VMName $VMName -HighMemoryMappedIoSpace ($HighMMIOGB * 1GB)
Write-Success "MMIO настроен: Low=${LowMMIOGB}GB, High=${HighMMIOGB}GB"

Write-Host "`n[ГОТОВО] Параметры GPU-P обновлены для ВМ '$VMName'." -ForegroundColor Green
Write-Host "Запустите ВМ командой: Start-VM -Name '$VMName'" -ForegroundColor Green

# =============================================================================
# Вариант 1: Easy-GPU-PV — Главный скрипт установки GPU Partitioning
# =============================================================================
# Автоматизирует настройку GPU-P (GPU Partitioning) через Hyper-V на Windows 11.
# Основан на проекте Easy-GPU-PV: https://github.com/jamesstringerparsec/Easy-GPU-PV
# =============================================================================

#Requires -RunAsAdministrator

param(
    [string]$VMName        = "GPU-PV-VM",
    [int64]$VMMemoryGB     = 4,
    [int]$VMProcessorCount = 4,
    [string]$VMDiskPath    = "$env:USERPROFILE\VMs\$VMName.vhdx",
    [int64]$VMDiskSizeGB   = 60,
    [string]$ISOPath       = "",        # Путь к ISO с Windows 11, если нужно создать новую ВМ
    [switch]$SkipVMCreate  = $false     # Пропустить создание ВМ (если ВМ уже существует)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ---------------------------------------------------------------------------
# Вспомогательные функции
# ---------------------------------------------------------------------------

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

function Assert-HyperV {
    Write-Step "Проверка компонента Hyper-V..."
    $feature = Get-WindowsOptionalFeature -Online -FeatureName "Microsoft-Hyper-V-All" -ErrorAction SilentlyContinue
    if ($null -eq $feature -or $feature.State -ne "Enabled") {
        Write-Warn "Hyper-V не включён. Включение..."
        Enable-WindowsOptionalFeature -Online -FeatureName "Microsoft-Hyper-V-All" -All -NoRestart
        Write-Warn "ТРЕБУЕТСЯ ПЕРЕЗАГРУЗКА. Перезагрузите систему и запустите скрипт повторно."
        exit 1
    }
    Write-Success "Hyper-V активен."
}

function Get-PhysicalGPU {
    Write-Step "Обнаружение физического GPU..."
    $gpus = Get-PnpDevice -Class Display | Where-Object { $_.Status -eq "OK" -and $_.InstanceId -notmatch "ROOT" }
    if ($gpus.Count -eq 0) {
        throw "Физический GPU не найден или не поддерживается разделением."
    }
    $gpu = $gpus[0]
    Write-Success "Найден GPU: $($gpu.FriendlyName)"
    return $gpu
}

function New-GPUPVVM {
    param([string]$Name, [int64]$MemoryGB, [int]$CPUCount, [string]$DiskPath, [int64]$DiskSizeGB)

    Write-Step "Создание Hyper-V ВМ '$Name'..."

    $vmDir = Split-Path $DiskPath -Parent
    if (-not (Test-Path $vmDir)) {
        New-Item -ItemType Directory -Path $vmDir -Force | Out-Null
    }

    # Создать VHDX
    if (-not (Test-Path $DiskPath)) {
        New-VHD -Path $DiskPath -SizeBytes ($DiskSizeGB * 1GB) -Dynamic | Out-Null
        Write-Success "Создан диск: $DiskPath ($DiskSizeGB GB)"
    } else {
        Write-Warn "Диск уже существует: $DiskPath"
    }

    # Создать ВМ поколения 2 (требуется для GPU-P)
    $existingVM = Get-VM -Name $Name -ErrorAction SilentlyContinue
    if ($null -ne $existingVM) {
        Write-Warn "ВМ '$Name' уже существует. Пропуск создания."
        return $existingVM
    }

    $vm = New-VM -Name $Name -Generation 2 `
                 -MemoryStartupBytes ($MemoryGB * 1GB) `
                 -VHDPath $DiskPath `
                 -SwitchName (Get-VMSwitch | Select-Object -First 1 -ExpandProperty Name)

    Set-VMProcessor -VM $vm -Count $CPUCount
    Set-VMMemory -VM $vm -DynamicMemoryEnabled $false

    # Отключить Secure Boot для совместимости
    Set-VMFirmware -VM $vm -EnableSecureBoot Off

    Write-Success "ВМ '$Name' создана."
    return $vm
}

function Enable-GPUPartitioning {
    param([Microsoft.HyperV.PowerShell.VirtualMachine]$VM)

    Write-Step "Настройка GPU Partitioning для ВМ '$($VM.Name)'..."

    # Параметры разделения GPU (рекомендованные значения)
    $gpuParams = @{
        MinPartitionVRAM       = 80000000
        MaxPartitionVRAM       = 100000000
        OptimalPartitionVRAM   = 100000000
        MinPartitionEncode     = 80000000
        MaxPartitionEncode     = 100000000
        OptimalPartitionEncode = 100000000
        MinPartitionDecode     = 80000000
        MaxPartitionDecode     = 100000000
        OptimalPartitionDecode = 100000000
        MinPartitionCompute    = 80000000
        MaxPartitionCompute    = 100000000
        OptimalPartitionCompute= 100000000
    }

    Set-VMGpuPartitionAdapter -VMName $VM.Name @gpuParams
    Write-Success "GPU Partitioning настроен."

    # Включить Low MMIO (для корректного отображения видеопамяти)
    Set-VM -VMName $VM.Name -LowMemoryMappedIoSpace 1GB
    Set-VM -VMName $VM.Name -HighMemoryMappedIoSpace 32GB
    Write-Success "MMIO настроен (Low: 1GB, High: 32GB)."
}

function Copy-GPUDrivers {
    param(
        [Microsoft.HyperV.PowerShell.VirtualMachine]$VM,
        [string]$DriverScript
    )
    Write-Step "Копирование GPU-драйверов в ВМ..."
    if (Test-Path $DriverScript) {
        & $DriverScript -VMName $VM.Name
        Write-Success "Драйверы скопированы."
    } else {
        Write-Warn "Скрипт копирования драйверов не найден: $DriverScript"
        Write-Warn "Запустите copy-drivers.ps1 вручную после установки ОС в ВМ."
    }
}

# ---------------------------------------------------------------------------
# Основной поток
# ---------------------------------------------------------------------------

Write-Host "`n############################################################" -ForegroundColor Magenta
Write-Host "  Easy-GPU-PV: Настройка GPU Partitioning для Windows 11" -ForegroundColor Magenta
Write-Host "############################################################`n" -ForegroundColor Magenta

Assert-HyperV
$gpu = Get-PhysicalGPU

if (-not $SkipVMCreate) {
    if ([string]::IsNullOrEmpty($ISOPath)) {
        Write-Warn "Параметр -ISOPath не задан. ВМ будет создана без загрузочного ISO."
        Write-Warn "Вручную подключите ISO Windows 11 и установите ОС перед копированием драйверов."
    }
    $vm = New-GPUPVVM -Name $VMName -MemoryGB $VMMemoryGB -CPUCount $VMProcessorCount `
                       -DiskPath $VMDiskPath -DiskSizeGB $VMDiskSizeGB
} else {
    $vm = Get-VM -Name $VMName -ErrorAction Stop
    Write-Success "Используется существующая ВМ: $VMName"
}

Enable-GPUPartitioning -VM $vm

$driverScript = Join-Path $PSScriptRoot "copy-drivers.ps1"
Copy-GPUDrivers -VM $vm -DriverScript $driverScript

Write-Host "`n############################################################" -ForegroundColor Green
Write-Host "  Готово! Следующие шаги:" -ForegroundColor Green
Write-Host "  1. Установите Windows 11 в ВМ (если ещё не установлена)" -ForegroundColor Green
Write-Host "  2. Запустите copy-drivers.ps1 для копирования драйверов" -ForegroundColor Green
Write-Host "  3. Запустите ВМ: Start-VM -Name '$VMName'" -ForegroundColor Green
Write-Host "  4. Проверьте GPU в ВМ через Диспетчер устройств" -ForegroundColor Green
Write-Host "############################################################`n" -ForegroundColor Green

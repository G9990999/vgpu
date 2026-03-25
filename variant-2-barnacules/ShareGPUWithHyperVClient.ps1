# =============================================================================
# Вариант 2: Barnacules — ShareGPUWithHyperVClient.ps1
# =============================================================================
# Настраивает GPU Partitioning (GPU-P) для одной или всех Hyper-V ВМ.
# Основан на скрипте Barnacules: https://github.com/Barnacules/ShareGPUWithHyperVClient
#
# Использование:
#   .\ShareGPUWithHyperVClient.ps1                     # Все ВМ
#   .\ShareGPUWithHyperVClient.ps1 -VMName "MyVM"      # Конкретная ВМ
#   .\ShareGPUWithHyperVClient.ps1 -ListVMs            # Список всех ВМ
# =============================================================================

#Requires -RunAsAdministrator

param(
    [string]$VMName  = "",       # Имя ВМ. Если пусто — обрабатываются все ВМ.
    [switch]$ListVMs = $false    # Показать список ВМ и выйти.
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ---------------------------------------------------------------------------
# Вспомогательные функции
# ---------------------------------------------------------------------------

function Write-Banner {
    Write-Host ""
    Write-Host "==========================================================" -ForegroundColor Magenta
    Write-Host "  ShareGPUWithHyperVClient — GPU-P для Hyper-V (Windows 11)" -ForegroundColor Magenta
    Write-Host "  Вариант 2: Barnacules" -ForegroundColor Magenta
    Write-Host "==========================================================" -ForegroundColor Magenta
    Write-Host ""
}

function Write-Step {
    param([string]$Message)
    Write-Host ">> $Message" -ForegroundColor Cyan
}

function Write-Success {
    param([string]$Message)
    Write-Host "   [+] $Message" -ForegroundColor Green
}

function Write-Warn {
    param([string]$Message)
    Write-Host "   [!] $Message" -ForegroundColor Yellow
}

function Get-AllVMs {
    $vms = Get-VM | Where-Object { $_.State -eq "Off" }
    return $vms
}

function Show-VMList {
    Write-Step "Список Hyper-V ВМ на этом хосте:"
    $allVMs = Get-VM
    $allVMs | Format-Table Name, State, Generation, MemoryAssigned -AutoSize
}

function Enable-GPUPForVM {
    param([Microsoft.HyperV.PowerShell.VirtualMachine]$VM)

    Write-Step "Настройка GPU-P для ВМ: '$($VM.Name)'"

    if ($VM.State -ne "Off") {
        Write-Warn "ВМ '$($VM.Name)' не остановлена (состояние: $($VM.State)). Пропуск."
        return $false
    }

    # Проверить поколение ВМ (GPU-P требует Gen 2)
    if ($VM.Generation -ne 2) {
        Write-Warn "ВМ '$($VM.Name)' — поколение $($VM.Generation). GPU-P поддерживается только для Gen 2. Пропуск."
        return $false
    }

    try {
        # Добавить/обновить GPU Partition Adapter
        $existingAdapter = Get-VMGpuPartitionAdapter -VMName $VM.Name -ErrorAction SilentlyContinue
        if ($null -eq $existingAdapter) {
            Add-VMGpuPartitionAdapter -VMName $VM.Name
            Write-Success "GPU Partition Adapter добавлен."
        }

        # Применить параметры (значения рекомендованы Barnacules)
        Set-VMGpuPartitionAdapter -VMName $VM.Name `
            -MinPartitionVRAM        80000000 `
            -MaxPartitionVRAM       100000000 `
            -OptimalPartitionVRAM   100000000 `
            -MinPartitionEncode      80000000 `
            -MaxPartitionEncode     100000000 `
            -OptimalPartitionEncode 100000000 `
            -MinPartitionDecode      80000000 `
            -MaxPartitionDecode     100000000 `
            -OptimalPartitionDecode 100000000 `
            -MinPartitionCompute     80000000 `
            -MaxPartitionCompute    100000000 `
            -OptimalPartitionCompute 100000000

        # Настроить MMIO
        Set-VM -VMName $VM.Name -LowMemoryMappedIoSpace  1GB
        Set-VM -VMName $VM.Name -HighMemoryMappedIoSpace 32GB

        # Отключить автоматические контрольные точки (снимки мешают GPU-P)
        Set-VM -VMName $VM.Name -AutomaticCheckpointsEnabled $false

        Write-Success "GPU-P настроен для '$($VM.Name)'."
        return $true
    } catch {
        Write-Warn "Ошибка при настройке '$($VM.Name)': $_"
        return $false
    }
}

function Copy-DriversToVM {
    param([string]$VMName)

    Write-Step "Копирование GPU-драйверов в '$VMName'..."

    $driverStorePath = "$env:SystemRoot\System32\DriverStore\FileRepository"

    # Найти папки с NVIDIA или AMD драйверами
    $nvidiaDrivers = Get-ChildItem $driverStorePath -Directory -Filter "nv_*"   -ErrorAction SilentlyContinue
    $amdDrivers    = Get-ChildItem $driverStorePath -Directory -Filter "amdkm*" -ErrorAction SilentlyContinue
    $intelDrivers  = Get-ChildItem $driverStorePath -Directory -Filter "iigd_*" -ErrorAction SilentlyContinue

    $allDriverFolders = @($nvidiaDrivers) + @($amdDrivers) + @($intelDrivers)

    if ($allDriverFolders.Count -eq 0) {
        Write-Warn "Драйверы GPU не найдены в DriverStore. Пропуск копирования."
        return
    }

    $destBase = "C:\Windows\System32\DriverStore\FileRepository"

    foreach ($folder in $allDriverFolders) {
        $files = Get-ChildItem $folder.FullName -Recurse -File
        foreach ($file in $files) {
            $rel  = $file.FullName.Substring($driverStorePath.Length + 1)
            $dest = Join-Path $destBase $rel
            try {
                Copy-VMFile -Name $VMName -SourcePath $file.FullName `
                            -DestinationPath $dest -CreateFullPath -FileSource Host
            } catch {
                # Тихо пропускаем отдельные файлы (могут быть заняты)
            }
        }
        Write-Success "Скопирована папка драйверов: $($folder.Name)"
    }
}

# ---------------------------------------------------------------------------
# Основной поток
# ---------------------------------------------------------------------------

Write-Banner

# Показать список ВМ
if ($ListVMs) {
    Show-VMList
    exit 0
}

# Проверка Hyper-V
$hvFeature = Get-WindowsOptionalFeature -Online -FeatureName "Microsoft-Hyper-V" -ErrorAction SilentlyContinue
if ($null -eq $hvFeature -or $hvFeature.State -ne "Enabled") {
    Write-Host "[ОШИБКА] Hyper-V не включён. Включите его через 'Компоненты Windows' и перезагрузитесь." -ForegroundColor Red
    exit 1
}

# Определить список ВМ для обработки
if ([string]::IsNullOrEmpty($VMName)) {
    Write-Step "Режим: все остановленные ВМ"
    $targetVMs = Get-AllVMs
    if ($targetVMs.Count -eq 0) {
        Write-Warn "Нет остановленных ВМ для настройки. Остановите ВМ перед запуском скрипта."
        exit 0
    }
} else {
    Write-Step "Режим: ВМ '$VMName'"
    $targetVM = Get-VM -Name $VMName -ErrorAction Stop
    $targetVMs = @($targetVM)
}

# Применить GPU-P к каждой ВМ
$successCount = 0
foreach ($vm in $targetVMs) {
    $ok = Enable-GPUPForVM -VM $vm
    if ($ok) {
        Copy-DriversToVM -VMName $vm.Name
        $successCount++
    }
}

Write-Host ""
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "  Итог: Настроено ВМ: $successCount / $($targetVMs.Count)" -ForegroundColor Green
Write-Host ""
Write-Host "  Следующие шаги:" -ForegroundColor Green
Write-Host "  1. Запустите ВМ: Start-VM -Name '<имя ВМ>'" -ForegroundColor Green
Write-Host "  2. В гостевой ОС запустите install-guest-drivers.ps1" -ForegroundColor Green
Write-Host "  3. Проверьте GPU в Диспетчере устройств гостевой ОС" -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green

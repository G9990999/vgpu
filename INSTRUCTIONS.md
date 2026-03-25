# Инструкция по установке, настройке и тестированию GPU Partitioning (GPU-P) на Windows 11

## Содержание

1. [Обзор технологии](#1-обзор-технологии)
2. [Системные требования](#2-системные-требования)
3. [Подготовка хоста](#3-подготовка-хоста)
4. [Вариант 1: Easy-GPU-PV](#4-вариант-1-easy-gpu-pv)
5. [Вариант 2: Barnacules](#5-вариант-2-barnacules)
6. [Тестирование GPU в гостевой ОС](#6-тестирование-gpu-в-гостевой-ос)
7. [Устранение неполадок](#7-устранение-неполадок)
8. [Сравнение вариантов](#8-сравнение-вариантов)

---

## 1. Обзор технологии

**GPU Partitioning (GPU-P)** — бесплатная альтернатива NVIDIA vGPU для Windows 10/11 и Windows Server.

- Использует механизм паравиртуализации (аналогично WSL2)
- Гостевая ВМ видит **Microsoft Remote Display Adapter**, который проксирует команды к физическому GPU
- Не требует лицензионного сервера и проприетарных драйверов NVIDIA vGPU
- Поддерживает графику, кодирование/декодирование видео и вычисления (CUDA — **не поддерживается**)

---

## 2. Системные требования

### Хостовая система
| Компонент | Требование |
|-----------|-----------|
| ОС | Windows 10/11 (версии 1903+) или Windows Server 2019/2022 |
| Гипервизор | Hyper-V (включён) |
| GPU | NVIDIA, AMD или Intel (с поддержкой GPU-P) |
| Драйвер GPU | Последняя версия WHQL |
| PowerShell | 5.1 или выше |
| ОЗУ | Минимум 8 ГБ (рекомендуется 16+ ГБ) |

### Гостевая система
| Компонент | Требование |
|-----------|-----------|
| ОС | Windows 10/11 (версии 1903+) |
| Поколение ВМ | Gen 2 (обязательно) |
| Версия драйвера GPU | **Должна совпадать с хостом** |

> **Важно:** Версии драйверов на хосте и в гостевой ОС должны быть **идентичными**. Несовпадение версий является наиболее частой причиной ошибок.

---

## 3. Подготовка хоста

### Шаг 1. Включите Hyper-V

Откройте PowerShell от имени администратора:

```powershell
Enable-WindowsOptionalFeature -Online -FeatureName "Microsoft-Hyper-V-All" -All
```

Перезагрузите систему.

### Шаг 2. Установите актуальные драйверы GPU

Загрузите и установите **WHQL-сертифицированный** драйвер GPU с официального сайта:
- NVIDIA: https://www.nvidia.com/drivers
- AMD: https://www.amd.com/drivers
- Intel: https://www.intel.com/content/www/us/en/download-center/

Запомните **точный номер версии** — он понадобится при установке ОС в гостевую ВМ.

### Шаг 3. Создайте виртуальный коммутатор (если не создан)

```powershell
New-VMSwitch -Name "ExternalSwitch" -NetAdapterName "Ethernet" -AllowManagementOS $true
```

Замените `"Ethernet"` на имя вашего сетевого адаптера.

### Шаг 4. Проверьте разрешение политики PowerShell

```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
```

---

## 4. Вариант 1: Easy-GPU-PV

**Папка:** `variant-1-easy-gpu-pv/`

### 4.1. Создание новой ВМ с GPU-P

```powershell
cd variant-1-easy-gpu-pv

# Создать ВМ, настроить GPU-P и скопировать драйверы
.\setup-easy-gpu-pv.ps1 -VMName "MyGPUVM" `
                         -VMMemoryGB 4 `
                         -VMProcessorCount 4 `
                         -VMDiskSizeGB 60 `
                         -ISOPath "C:\ISOs\Windows11.iso"
```

### 4.2. Настройка существующей ВМ

Если ВМ уже создана (и остановлена):

```powershell
.\setup-easy-gpu-pv.ps1 -VMName "MyGPUVM" -SkipVMCreate
```

### 4.3. Изменение параметров GPU-P

Для настройки доли ресурсов GPU (от 5% до 100%):

```powershell
.\configure-vm.ps1 -VMName "MyGPUVM" -GPUResourceFraction 0.75
```

Для просмотра текущих настроек:

```powershell
.\configure-vm.ps1 -VMName "MyGPUVM" -ShowCurrent
```

### 4.4. Копирование драйверов вручную

Если копирование драйверов не произошло автоматически:

```powershell
.\copy-drivers.ps1 -VMName "MyGPUVM"
```

---

## 5. Вариант 2: Barnacules

**Папка:** `variant-2-barnacules/`

### 5.1. Просмотр доступных ВМ

```powershell
cd variant-2-barnacules
.\ShareGPUWithHyperVClient.ps1 -ListVMs
```

### 5.2. Настройка GPU-P для всех остановленных ВМ

```powershell
.\ShareGPUWithHyperVClient.ps1
```

### 5.3. Настройка GPU-P для конкретной ВМ

```powershell
.\ShareGPUWithHyperVClient.ps1 -VMName "MyGPUVM"
```

### 5.4. Установка драйверов в гостевой ОС

После запуска ВМ выполните **внутри гостевой ОС** (PowerShell от администратора):

```powershell
.\install-guest-drivers.ps1
```

После завершения — перезагрузите гостевую ОС.

---

## 6. Тестирование GPU в гостевой ОС

### 6.1. Проверка через Диспетчер устройств

1. Запустите ВМ: `Start-VM -Name "MyGPUVM"`
2. Подключитесь через Hyper-V Manager или VMConnect
3. Откройте **Диспетчер устройств** (`devmgmt.msc`)
4. В разделе **Видеоадаптеры** должен появиться:
   - `Microsoft Remote Display Adapter` (успех GPU-P)
   - Или название вашего GPU (если драйверы установлены полностью)

### 6.2. Проверка через PowerShell (внутри гостевой ОС)

```powershell
# Проверить наличие GPU-устройств
Get-PnpDevice -Class Display | Format-Table FriendlyName, Status

# Проверить адаптеры отображения
Get-WmiObject Win32_VideoController | Select-Object Name, AdapterRAM, Status
```

### 6.3. Тест производительности (GPU benchmark)

Рекомендуемые бесплатные инструменты:

| Инструмент | Что тестирует | Ссылка |
|-----------|--------------|--------|
| GPU-Z | Информация о GPU, VRAM | https://www.techpowerup.com/gpuz/ |
| FurMark | Стресс-тест GPU | https://geeks3d.com/furmark/ |
| 3DMark (TimeSpy Free) | 3D-производительность | https://benchmarks.ul.com/3dmark |
| DXDiag | Диагностика DirectX | `dxdiag` в строке Run |

```powershell
# Запуск диагностики DirectX
Start-Process dxdiag
```

### 6.4. Тест кодирования видео (NVENC/AMF)

```powershell
# Проверить поддержку аппаратного кодирования (через ffmpeg, если установлен)
ffmpeg -encoders 2>&1 | Select-String "nvenc|amf|qsv"
```

---

## 7. Устранение неполадок

### Проблема: GPU не отображается в Диспетчере устройств

**Решение:**
1. Убедитесь, что версии драйверов на хосте и в ВМ **совпадают**
2. Убедитесь, что ВМ поколения **Gen 2**
3. Убедитесь, что GPU Partition Adapter добавлен:
   ```powershell
   Get-VMGpuPartitionAdapter -VMName "MyGPUVM"
   ```
4. Проверьте MMIO:
   ```powershell
   Get-VM -Name "MyGPUVM" | Select-Object LowMemoryMappedIoSpace, HighMemoryMappedIoSpace
   ```

### Проблема: Ошибка "The virtual machine does not support GPU partitioning"

**Решение:** Эта ошибка означает, что ВМ поколения 1 (Gen 1). Создайте новую ВМ поколения 2.

### Проблема: Синий экран (BSOD) в гостевой ОС после установки драйверов

**Решение:**
1. Версии драйверов не совпадают — переустановите идентичные версии
2. Загрузитесь в безопасном режиме и удалите несовместимый драйвер

### Проблема: Ошибка "Access is denied" при запуске скриптов

**Решение:**
```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
# Или для постоянного изменения:
Set-ExecutionPolicy RemoteSigned -Scope LocalMachine
```

### Проблема: Copy-VMFile не работает

**Решение:** Убедитесь, что в гостевой ОС работает служба Integration Services:
```powershell
# На хосте
Get-VMIntegrationService -VMName "MyGPUVM"
Enable-VMIntegrationService -VMName "MyGPUVM" -Name "Guest Service Interface"
```

---

## 8. Сравнение вариантов

| Характеристика | Вариант 1 (Easy-GPU-PV) | Вариант 2 (Barnacules) |
|---------------|------------------------|------------------------|
| **Сложность настройки** | Средняя | Низкая |
| **Гибкость** | Высокая (много параметров) | Средняя |
| **Создание ВМ** | Автоматически | Вручную (ВМ должна существовать) |
| **Несколько ВМ** | По одной | Все сразу |
| **Настройка доли GPU** | Параметр `GPUResourceFraction` | Фиксированные значения |
| **Установка драйверов в госте** | Автоматически через Copy-VMFile | Отдельный скрипт в госте |
| **Рекомендуется для** | Новые установки, точная настройка | Быстрый старт, несколько ВМ |

### Когда использовать Вариант 1:
- Создаёте новую ВМ с нуля
- Нужна точная настройка доли GPU
- Хотите автоматизировать весь процесс

### Когда использовать Вариант 2:
- ВМ уже существует и нужно быстро включить GPU-P
- Нужно настроить несколько ВМ за один раз
- Предпочитаете более простое решение

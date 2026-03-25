# Вариант 1: Easy-GPU-PV

Этот вариант использует проект **Easy-GPU-PV** — наиболее популярный открытый инструмент для автоматизации GPU Partitioning (GPU-P) в Windows 10/11 и Windows Server.

## Описание

Easy-GPU-PV автоматизирует:
- Копирование драйверов из хоста в гостевую ВМ
- Настройку реестра для GPU-P
- Конфигурацию параметров MMIO
- Создание и запуск Hyper-V ВМ с поддержкой GPU-P

## Требования

- Хост: Windows 10/11 (версии 1903+) или Windows Server 2019/2022
- Гость: Windows 10/11 (версии 1903+)
- Версии драйверов GPU на хосте и в гостевой ОС должны совпадать
- Hyper-V должен быть включён на хосте
- PowerShell 5.1 или выше

## Файлы

| Файл | Описание |
|------|----------|
| `setup-easy-gpu-pv.ps1` | Главный скрипт установки и настройки |
| `copy-drivers.ps1` | Скрипт копирования драйверов в ВМ |
| `configure-vm.ps1` | Скрипт конфигурации ВМ для GPU-P |

## Быстрый старт

1. Откройте PowerShell от имени администратора на хосте
2. Запустите главный скрипт:

```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
.\setup-easy-gpu-pv.ps1
```

3. Следуйте инструкциям в `../INSTRUCTIONS.md`

## Ссылки

- Оригинальный проект: https://github.com/jamesstringerparsec/Easy-GPU-PV
- Документация по GPU-P: https://docs.microsoft.com/en-us/windows-server/virtualization/hyper-v/gpu-partitioning

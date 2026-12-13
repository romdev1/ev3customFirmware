# LEGO MINDSTORMS EV3 — Кастомная прошивка (`V1.10M`)

[![Build EV3 1.10E Firmware](https://github.com/romdev1/ev3customFirmware/actions/workflows/build-firmware.yml/badge.svg)](https://github.com/romdev1/ev3customFirmware/actions/workflows/build-firmware.yml)

[English](README.md) | **Русский** | [Suomi](README.fi.md)

Улучшенная кастомная прошивка на базе **LEGO MINDSTORMS EV3 1.10E** (форк [`romdev1/ev3sources`](https://github.com/romdev1/ev3sources)) с быстрым открытием виртуальной USB-флешки в Windows, снятыми ограничениями скорости I2C-датчиков, ускоренной загрузкой блока, отображением напряжения батареи в реальном времени и полной совместимостью с **BrickCode (WebHID и UF2)**, Microsoft MakeCode и официальным ПО LEGO EV3.

---

## Что добавлено и исправлено в кастомной прошивке (`V1.10M`)

| Возможность | Подробности |
|---|---|
| **Мгновенное открытие USB-флешки EV3** | Устранена проблема с 30–60-секундным зависанием Проводника Windows на стоковой 1.10E: `sys/init` загружает `d_usbdev.ko` с параметрами `stall=0 removable=1` (убирает таймауты SCSI из-за bulk-stall на контроллере TI MUSB), ждёт готовности `/dev/nbd0` и заранее снижает уровень `printk`. В `uf2d` добавлен пакетный обмен NBD по 64 КБ, предрасчёт FAT16-таблицы в RAM, кэш файловых дескрипторов, исправлены ошибки FAT16 (`dmesg.txt`, `FAT[0]=0xFFF8`, метка тома с пробелами), а запись метаданных Windows больше не вызывает ложных переподключений USB. |
| **Сняты ограничения скорости I2C (`d_iic.ko` + `libc_input.so`)** | Убран программный лимит частоты опроса (`MIN_IIC_REPEAT_TIME`: `10 мс → 1 мс`, `IIC_TIMER_RESOLUTION`: `2 мс → 1 мс`, мгновенный запуск транзакций с `Time=0`). Частота шины по умолчанию поднята с 10 кГц до **100 кГц**, при этом автоопределение датчиков идёт на безопасных **10 кГц**, а для старых LEGO NXT `Sonar` и `Temp.` автоматически сохраняется **10 кГц**. Доступно управление скоростью **1–500 кГц** в рантайме (см. ниже). |
| **Ускоренная загрузка EV3** | Инициализация Bluetooth (`hciattach` + `sdptool`), драйвера Wi-Fi (`rtl8192cu.ko`), `rc.local` и прогрев кэша вынесены в фон (`ev3init.sh` + `sys/init`), что экономит ~7–10 секунд до появления меню и USB. В `c_bt.c` добавлен безопасный повтор `hci_open_dev(0)` до появления `hci0`, поэтому Bluetooth работает без гонок. |
| **Напряжение батареи на экране и маркировка прошивки** | В верхней статус-строке экрана (рядом со значками USB и батареи) постоянно выводится живое напряжение `X.XXV` (`c_ui.c`). В `Brick Info` отображается версия `Brick FW: V1.10M` и живая строка `общее/среднее на банку` (`X.XXV/X.XX`, ÷6 для 6×AA) в `Brick OS build:` *(аппаратно на плате EV3 один общий канал АЦП `Cell123456` на все 6 батареек последовательно)*. В `info_uf2.txt` добавлена пометка `(EV3-MOD 1.10M)` при сохранении `Board-ID: LEGO-EV3-v0` и `BYTECODE_VERSION 1.10`. |
| **100% совместимость с BrickCode WebHID и ABI** | Интерфейс 0 HID (`f_rudolf`, `VID 0x0694`, `PID 0x0005`, `buflen=1024`) в `d_usbdev.ko` не изменён, а все существующие структуры и ioctl `/dev/lms_iic` (`IIC_SET_CONN`, `IIC_READ_TYPE_INFO`, `IIC_SETUP`, `IIC_SET`) сохраняют точный ARMv5 ABI для нативных ELF-программ BrickCode. |

### Управление скоростью I2C в рантайме (`1–500 кГц`)
Скорость шины I2C можно менять на лету без перезагрузки блока:
- **Глобально по умолчанию (sysfs):**
  ```sh
  echo 400 > /sys/module/d_iic/parameters/IicSpeed
  ```
- **По портам через запись в `/dev/lms_iic`** (`0–3` = порты датчиков 1–4, `*` = все порты, `0` кГц = вернуть авто-режим):
  ```sh
  echo "S0 400" > /dev/lms_iic   # Порт 1 -> 400 кГц
  echo "S* 100" > /dev/lms_iic   # Все порты -> 100 кГц
  echo "S0 0"   > /dev/lms_iic   # Вернуть авто-режим на порту 1
  ```
- **По портам через ioctl:** `IIC_SET_SPEED` (`_IOWR('i', 7, IICSPEED)`) и `IIC_GET_SPEED` (`_IOWR('i', 8, IICSPEED)`) на `/dev/lms_iic` (определены в `lms2012/lms2012/source/lms2012.h`).

---

## Быстрый старт: сборка через Docker

Прилагаемый `Dockerfile` устанавливает **оригинальный кросс-компилятор LEGO EV3** (`Sourcery G++ Lite 2009q1-203`, GCC 4.3.3, glibc 2.8) и подготавливает заголовки ядра EV3 Linux 2.6.33-rc4 с точными CRC символов `Module.symvers`, извлекаемыми напрямую из `uImage` (`lms2012/open_first/scripts/extract_symvers.py`). Благодаря этому и userspace, и модуль ядра `d_iic.ko` на 100% совместимы по ABI и `vermagic` с блоком EV3.

### 1. Сборка Docker-образа с тулчейном (один раз)
```bash
docker build -t ev3-110e-builder .
```

### 2. Компиляция userspace и `d_iic.ko` (`libc_*.so`, `lms2012`, `uf2d`, `d_iic.ko`)
```bash
# Linux / macOS
docker run --rm -v "$(pwd):/workspace" ev3-110e-builder all

# Windows PowerShell
docker run --rm -v "${PWD}:/workspace" ev3-110e-builder all
```

### 3. Сборка полного 16 МБ образа прошивки (`.bin`)
```bash
# Linux / macOS
docker run --rm -v "$(pwd):/workspace" ev3-110e-builder firmware

# Windows PowerShell
docker run --rm -v "${PWD}:/workspace" ev3-110e-builder firmware
```
Готовый образ прошивки размером `16 384 000` байт сохраняется по пути:
```
lms2012/open_first/EV3-1.10E-custom.bin
```

### Автоматическая сборка в GitHub Actions
При каждом пуше в `main`, pull request или ручном запуске (`Actions → Build EV3 1.10E Firmware → Run workflow`) автоматически собирается и проверяется 16 МБ образ прошивки, а `EV3-1.10E-custom.bin` и его контрольная сумма `.sha256` загружаются в артефакты сборки. При пуше тега версии (например, `git tag v1.10M && git push origin v1.10M`) автоматически создаётся **GitHub Release** с прикреплённым бинарным образом.

---

## Базовая архитектура (1.09 → 1.10E → `V1.10M`)

| Компонент | База 1.10E | Изменения в кастомной `V1.10M` |
|---|---|---|
| ВМ `lms2012` и `libc_input.so` | `VERS 1.10`, `EDUCATIONVERS`, `BYTECODE_VERSION 1.10` | `MIN_IIC_REPEAT_TIME = 1`, добавлены ioctl `IIC_SET_SPEED` / `IIC_GET_SPEED`. |
| `libc_com.so` | `EDUCATIONVERS` (строки Apple MFi) | Повтор `hci_open_dev(0)` в `c_bt.c` для фонового старта Bluetooth без гонок. |
| `libc_ui.so` | Исправление `dLcdDrawBitmap()` | Маркировка `V1.10M`, живое напряжение в статус-строке (`X.XXV`) и в `Brick Info` (`X.XXV/X.XX`). |
| `uf2d` (`lms2012/uf2d/`) | Восстановленный FAT16 / UF2 NBD-демон на `/dev/nbd0` | Батчинг NBD 64 КБ, кэш FAT16 и fd, исправления FAT16, фильтрация не-UF2 записей, метка `EV3-MOD 1.10M`. |
| `d_iic.ko` (`lms2012/d_iic/`) | Собирается в Docker/CI из исходников с точными CRC `uImage` | Таймер 1 мс, мгновенные `Time=0`, 100 кГц по умолчанию (10 кГц для автоопределения и NXT Sonar/Temp), управление 1–500 кГц в рантайме. |
| `d_usbdev.ko` | Готовый 1.10E композитный HID + Mass Storage драйвер | Загружается с `stall=0 removable=1` в `sys/init`; интерфейс 0 (HID) не затронут. |
| `uBoot`, `uImage`, `rootfs_overlay` | U-Boot 1.10E, Linux 2.6.33-rc4 (`NBD=y`, `MUSB_PIO_ONLY=y`), `rtl8192cu.ko` | Фоновый запуск Bluetooth/Wi-Fi в `ev3init.sh`; ожидание `nbd0` и ранний `printk` в `sys/init`. |

---

## Лицензия и благодарности

- Оригинальная прошивка `lms2012`: Copyright (C) 2010–2013 The LEGO Group, распространяется под лицензией **GPL-2.0-or-later** (см. [LICENSE](LICENSE)).
- Восстановленные изменения 1.10E и доработки кастомной прошивки `V1.10M` (`uf2d`, `d_iic`, `c_ui`, `c_bt`, скрипты запуска, `Makefile`, `Dockerfile`) распространяются под той же лицензией **GPL-2.0-or-later**.
- LEGO® и MINDSTORMS® являются товарными знаками The LEGO Group; проект является независимой разработкой сообщества и не аффилирован с The LEGO Group.

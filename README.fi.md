# LEGO MINDSTORMS EV3 — Mukautettu laiteohjelmisto (`V1.10M`)

[![Build EV3 1.10E Firmware](https://github.com/romdev1/ev3customFirmware/actions/workflows/build-firmware.yml/badge.svg)](https://github.com/romdev1/ev3customFirmware/actions/workflows/build-firmware.yml)

[English](README.md) | [Русский](README.ru.md) | **Suomi**

Paranneltu mukautettu laiteohjelmisto, joka perustuu **LEGO MINDSTORMS EV3 1.10E** -versioon (haara repositoriosta [`romdev1/ev3sources`](https://github.com/romdev1/ev3sources)). Keskittyy virtuaalisen USB UF2 -aseman välittömään avautumiseen Windowsissa, korkeampiin I2C-anturinopeuksiin, nopeampaan käynnistymiseen, reaaliaikaiseen akun jännitenäyttöön sekä 100 % yhteensopivuuteen **BrickCoden (WebHID ja UF2)**, Microsoft MakeCoden ja virallisen LEGO EV3 -ohjelmiston kanssa.

---

## Mukautetun laiteohjelmiston ominaisuudet (`V1.10M`)

| Ominaisuus | Lisätiedot |
|---|---|
| **Välitön EV3 USB-aseman avautuminen** | Korjaa 1.10E:n ~30–60 sekunnin jumiutumisen Windowsin Resurssienhallinnassa: `sys/init` lataa `d_usbdev.ko`-moduulin parametreilla `stall=0 removable=1` (poistaa TI MUSB bulk-stall SCSI -aikakatkaisut Windows 10/11:ssä), odottaa `/dev/nbd0`-laitteen valmistumista ja rajoittaa `printk`-tulostuksen ennen USB-latausta. `uf2d` lisää 64 kt:n NBD-eräsiirron, RAM-välimuistetun FAT16-taulukon, tiedostokahvavälimuistin, FAT16-korjaukset (`dmesg.txt`, `FAT[0]=0xFFF8`, levyn nimi) sekä ohittaa Windowsin ei-UF2-metadatakirjoitukset estäen turhat USB-uudelleenyhdistykset. |
| **Avatut I2C-anturinopeudet (`d_iic.ko` + `libc_input.so`)** | Poistaa 10 ms:n kyselyrajoituksen (`MIN_IIC_REPEAT_TIME`: `10 ms → 1 ms`, `IIC_TIMER_RESOLUTION`: `2 ms → 1 ms`, välittömät `Time=0` -siirrot). Nostaa I2C-väylän oletuskellotaajuuden 10 kHz:stä **100 kHz:iin**, mutta tunnistaa anturit turvallisesti **10 kHz:llä** ja säilyttää **10 kHz** vanhoille LEGO NXT `Sonar`- ja `Temp.`-antureille. Tukee ajonaikaista **1–500 kHz** nopeudensäätöä (katso alta). |
| **Nopeampi EV3-käynnistys** | Siirtää hitaan Bluetoothin (`hciattach` + `sdptool`), Wi-Fin (`rtl8192cu.ko`), `rc.local`-skriptin ja välimuistin lämmityksen taustalle (`ev3init.sh` + `sys/init`), säästäen ~7–10 sekuntia ennen valikon ja USB:n käynnistymistä. `c_bt.c` yrittää `hci_open_dev(0)`-kutsua uudelleen kunnes `hci0` on valmis. |
| **Reaaliaikainen jännite ja versiotunniste** | Näyttää akun jännitteen (`X.XXV`) pysyvästi yläpalkissa (`c_ui.c`). `Brick Info` näyttää `Brick FW: V1.10M` sekä reaaliaikaisen kokonais-/kennojännitteen (`X.XXV/X.XX`, ÷6 kuudelle AA-paristolle) kohdassa `Brick OS build:` *(EV3-laitteistossa on yksi yhteinen `Cell123456`-ADC-kanava kaikille 6 sarjaan kytketylle paristolle)*. `info_uf2.txt` sisältää merkinnän `(EV3-MOD 1.10M)` säilyttäen `Board-ID: LEGO-EV3-v0` ja `BYTECODE_VERSION 1.10`. |
| **100 % BrickCode WebHID- ja ABI-yhteensopivuus** | `d_usbdev.ko`-ajurin liittymä 0 HID (`f_rudolf`, `VID 0x0694`, `PID 0x0005`, `buflen=1024`) on koskematon, ja kaikki olemassa olevat `/dev/lms_iic`-rakenteet ja ioctl-kutsut (`IIC_SET_CONN`, `IIC_READ_TYPE_INFO`, `IIC_SETUP`, `IIC_SET`) säilyttävät tarkan ARMv5 ABI -yhteensopivuuden BrickCoden ELF-ohjelmien kanssa. |

### Ajonaikainen I2C-nopeuden säätö (`1–500 kHz`)
- **Yleinen oletus (sysfs):**
  ```sh
  echo 400 > /sys/module/d_iic/parameters/IicSpeed
  ```
- **Porttikohtainen tekstikomento `/dev/lms_iic`-laitteelle** (`0–3` = anturiportit 1–4, `*` = kaikki portit, `0` kHz = automaattitila):
  ```sh
  echo "S0 400" > /dev/lms_iic   # Portti 1 -> 400 kHz
  echo "S* 100" > /dev/lms_iic   # Kaikki portit -> 100 kHz
  echo "S0 0"   > /dev/lms_iic   # Automaattitila porttiin 1
  ```
- **Porttikohtainen ioctl:** `IIC_SET_SPEED` (`_IOWR('i', 7, IICSPEED)`) ja `IIC_GET_SPEED` (`_IOWR('i', 8, IICSPEED)`) tiedostossa `lms2012/lms2012/source/lms2012.h`.

---

## Pika-aloitus: kääntäminen Dockerilla

Mukana tuleva `Dockerfile` asentaa **alkuperäisen LEGO EV3 -ristikääntäjän** (`Sourcery G++ Lite 2009q1-203`, GCC 4.3.3, glibc 2.8) sekä EV3 Linux 2.6.33-rc4 -ytimen otsikkotiedostot tarkoilla `uImage`-tiedostosta puretuilla `Module.symvers` CRC -arvoilla (`lms2012/open_first/scripts/extract_symvers.py`), joten sekä käyttäjätilan binäärit että `d_iic.ko` ovat 100 % yhteensopivia EV3-keskusyksikön kanssa.

### 1. Rakenna Docker-käännöskuva (kerran)
```bash
docker build -t ev3-110e-builder .
```

### 2. Käännä käyttäjätila ja `d_iic.ko` (`libc_*.so`, `lms2012`, `uf2d`, `d_iic.ko`)
```bash
# Linux / macOS
docker run --rm -v "$(pwd):/workspace" ev3-110e-builder all

# Windows PowerShell
docker run --rm -v "${PWD}:/workspace" ev3-110e-builder all
```

### 3. Rakenna täydellinen 16 Mt:n asennettava laiteohjelmistokuva (`.bin`)
```bash
# Linux / macOS
docker run --rm -v "$(pwd):/workspace" ev3-110e-builder firmware

# Windows PowerShell
docker run --rm -v "${PWD}:/workspace" ev3-110e-builder firmware
```
Valmis `16 384 000` tavun tiedosto tallentuu polkuun:
```
lms2012/open_first/EV3-1.10E-custom.bin
```

### Automaattinen kääntäminen (GitHub Actions)
Jokainen `main`-haaraan tehty push, pull request tai manuaalinen käynnistys (`Actions → Build EV3 1.10E Firmware → Run workflow`) kääntää ja tarkistaa automaattisesti 16 Mt:n laiteohjelmistokuvan ja lataa `EV3-1.10E-custom.bin`-tiedoston sekä `.sha256`-tarkistussumman artefaktiksi. Versiotagin (esim. `git tag v1.10M && git push origin v1.10M`) lähettäminen luo automaattisesti **GitHub Release** -julkaisun.

---

## Perusrakenne (1.09 → 1.10E → `V1.10M`)

| Komponentti | 1.10E-pohja | Muutokset versiossa `V1.10M` |
|---|---|---|
| `lms2012`-VM ja `libc_input.so` | `VERS 1.10`, `EDUCATIONVERS`, `BYTECODE_VERSION 1.10` | `MIN_IIC_REPEAT_TIME = 1`, uudet `IIC_SET_SPEED` / `IIC_GET_SPEED` ioctl-kutsut. |
| `libc_com.so` | `EDUCATIONVERS` Apple MFi -merkkijonot | `hci_open_dev(0)`-uudelleenyritys `c_bt.c`:ssä taustalla käynnistyvää Bluetoothia varten. |
| `libc_ui.so` | Korjattu `dLcdDrawBitmap()` | `V1.10M`-versiotunniste, reaaliaikainen jännite yläpalkissa (`X.XXV`) ja `Brick Info` -näkymässä (`X.XXV/X.XX`). |
| `uf2d` (`lms2012/uf2d/`) | Rekonstruoitu FAT16 / UF2 NBD -palvelin (`/dev/nbd0`) | 64 kt:n NBD-eräsiirto, RAM FAT16 -välimuisti, fd-välimuisti, FAT16-korjaukset, ei-UF2-suodatus, `EV3-MOD 1.10M`. |
| `d_iic.ko` (`lms2012/d_iic/`) | Käännetään Dockerissa/CI:ssä tarkoilla `uImage` CRC:illä | 1 ms hrtimer, viiveetön `Time=0`, 100 kHz oletus (10 kHz tunnistus ja NXT Sonar/Temp), ajonaikainen 1–500 kHz. |
| `d_usbdev.ko` | Valmis 1.10E yhdistelmä-HID + Mass Storage -ajuri | Ladataan parametreilla `stall=0 removable=1` tiedostossa `sys/init`; liittymä 0 (HID) muuttumaton. |
| `uBoot`, `uImage`, `rootfs_overlay` | 1.10E U-Boot, Linux 2.6.33-rc4 (`NBD=y`, `MUSB_PIO_ONLY=y`), `rtl8192cu.ko` | Taustalla käynnistyvä Bluetooth/Wi-Fi (`ev3init.sh`); `nbd0`-odotus ja aikainen `printk` (`sys/init`). |

---

## Lisenssi ja tekijät

- Alkuperäinen `lms2012`-laiteohjelmisto: Copyright (C) 2010–2013 The LEGO Group, lisensoitu **GPL-2.0-or-later**-lisenssillä (katso [LICENSE](LICENSE)).
- 1.10E-rekonstruktio ja `V1.10M`-muutokset (`uf2d`, `d_iic`, `c_ui`, `c_bt`, käynnistysskriptit, `Makefile`, `Dockerfile`) julkaistaan samalla **GPL-2.0-or-later**-lisenssillä.
- LEGO® ja MINDSTORMS® ovat The LEGO Groupin tavaramerkkejä; tämä yhteisöprojekti ei ole The LEGO Groupin virallinen tuote.

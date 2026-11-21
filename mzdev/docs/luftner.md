# MemExt Lüftner na reálném HW (kamarádův MZ-800, 2026-11-21)

Autor má doma MemExt PEHU a tam RomWBW běží. U kamaráda je MemExt Lüftner a start se zasekne. Je podezření, že
Lüftner sám nefunguje správně.

## Sestava

- MZ-800 kamaráda, MemExt Lüftner 512 KB, Unicard mk3b, **firmware MZ800 v0.35** (build 2026-11-20, `UNICARD_0.35`
  ve flash odpovídá místnímu `..\unicard-mk3b\unicard.app`, tedy i `APPbuild800/APP.map`). U autora při testu
  2026-11-07 byla v0.23.
- Síť: karta na **192.168.2.110** (v `set.shtml` hlásí IP 192.168.1.111, síť ji ale vidí na .110).
  - **Snímek obrazovky:** `http://192.168.2.110/vga.bmp` (800×600, 4 bity).
  - **SD karta přes HTTP** jen pro čtení: `http://192.168.2.110/SD/...`.
  - **FTP:** přihlášení je v kopii konfigurace `..\SD_mk3b_Martin_261121\unicard\network.cfg` (`FTP_NAME`,
    `FTP_PASSWORD`; heslo nevypisovat). Nástroj `mzdev/tools/ucftp.py put|get|ls` ho čte sám. Server nemá `SIZE`.
  - **Shell:** telnet port 23 (`REV`, `BOOT` = reset MZ, `RDSTAT` …), např.
    `python ..\unicard-mk4\tools\ucsh.py --host 192.168.2.110 REV`.
- **ST-LINK/V2** v Unikartě je připojený k notebooku: `STM32_Programmer_CLI -c port=SWD mode=HOTPLUG -r32 ADR N`
  čte paměť firmwaru za běhu (stav repozitáře Unikarty apod.).
- Na SD: `/mz800-ldr.mzf` a `/romwbw/MZ800_std.rom` jsou **shodné** s buildem z 2026-11-07 (md5 ověřeno),
  `/romwbw/ucrd16.img`, `/romwbw/dsk/boot720.dsk` a `blank720.dsk` (FD0, FD1).

## Pozorování

- **Obrazovka zavaděče** (`mzdev/work/luftner/vga1.bmp`):

  ```
  R??WBW LOADER FOR SHARP MZ-800
  MEMEXT: LUFTNER 512K
  LOADING MZ800_STD.ROM .
  ```

  - Detekce Lüftneru funguje, načte se **jen jedna 32K banka** (jedna tečka), pak stojí. Obraz se dál nemění.
  - Znaky 2 a 3 prvního řádku (`$D001`, `$D002`) jsou přepsané něčím jiným. Původ zatím neznámý.
- **Stav firmwaru přes ST-LINK** (`MZFrepo` na 0x2000ED28, 452 B, výpis `mzdev/work/luftner/mzfrepo1.txt`):
  - soubor otevřený pro čtení, `size` = 0x60000, **`offset` = 0x8045**: Z80 přečetl celou 1. banku a 69 bajtů 2.;
  - buffer (`addr` 0x8000) i předčtení (0x9000) jsou připravené, firmware tedy nečeká na SD. **Z80 přestal číst**.
  - Smyčka `INIR` je na $C07F (společná banka, Lüftner 4K banky $78–$7F), zapisuje do stránky 0 = 4K banka 8.
    Zapsalo se $0000–$0044, pak se procesor někam ztratil.
- **Hypotézy:**
  1. Lüftner nedekóduje banky tak, jak to modeluje emulátor (alias bank, jiný význam bitů dat, jiné stránky).
     Detekce zkouší jen banky $20/$22 a stránky 4/5, takže alias by neodhalila.
  2. Firmware 0.35 (souborová cache, SD 24 MHz) proti 0.23 u autora. Méně pravděpodobné: stav firmwaru je
     v pořádku a čtení vázne na straně Z80.

## Diagnostika MXDIAG

- **Zdroj:** `mzdev/tools/mxdiag/mxdiag.asm` (TASM, sdílí `Source/MZ800/mzcommon.asm`).
  - **Překlad:** ve složce nástroje `tasm -t80 -g3 mxdiag.asm mxdiag.mzf mxdiag.lst` (`TASMTABS` = `Tools/tasm32`).
  - **Test v emulátoru:** `python mzdev/tests/emu/run_mxdiag.py` (PEHU, Lüftner, Lüftner s náhodnou mapou).
- **Spuštění:** MZF na $2000, z Unicard Manageru. Běží v režimu MZ-700, výsledek je na obrazovce (stačí
  `vga.bmp`). Obsah MemExt zničí, na konci stojí (reset).
- **Testy:**
  - **A, identita bank:** do každé banky na offset 0/1 číslo banky a jeho doplněk, pak kontrola.
    - `X` v mřížce = banka čte něco jiného;
    - pod ní až 8 dvojic `BB=RR` (banka = co přečetla, tedy číslo banky, se kterou se překrývá).
  - **B, dekódování stránek:** každá stránka CPU (ne 2, 4, D–F) zvlášť na testovací banku, zápis oknem a čtení
    stránkou i obráceně.
  - **D, mapa zavaděče RomWBW při 2. bance** (jen Lüftner): stránky 0–7 na banky 8–15 a 8–C na $78–$7C najednou,
    vzorek 256 B na stránku.
  - **C, data:** vyplní všechny banky vzorkem podle adresy a banky, pak kontrola. Přeskočí se, když A našel
    chybu (alias by mohl přepsat kód testu).
  - **F, flash Lüftneru:** prvních 8 bajtů bank $80 a $FF.
- **Bezpečnost:**
  - kód, data a zásobník jsou ve stránce 2, nejdřív se zkopírují do známé banky (PEHU 8K banka 1, Lüftner 4K
    banka 2);
  - testy B a D zapisují jen do mezery $xE00–$xEFF, test A jen na offset 0/1. Alias banky programu proto kód
    nepřepíše.
- **Na SD karty kamaráda** nahrán jako `/mxdiag.mzf` (2026-11-21).

## Výsledky

(doplnit)

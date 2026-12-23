# MemExt Lüftner na reálném HW (Mikešův MZ-800, 2026-11-21)

Autor má doma MemExt PEHU a tam RomWBW běží. U kamaráda (Mikeš) je MemExt Lüftner a start se zasekne. Je
podezření, že Lüftner sám nefunguje správně.

**Výsledek v kostce:** na desce MemExt Lüftner nebyl zapojený pin A18 RAM 628512 (pin 1 IC5). Fungovalo jen 256 KB
(banka b = b+40h). Po zapojení A18 prošla diagnostika MXDIAG s celými 512 KB a RomWBW běží beze změny kódu. Šlo
o první běh RomWBW s Lüftnerem na reálném HW, do té doby se Lüftner zkoušel jen v emulátoru.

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

## Schéma

`Doc/MemExt4_DMA.pdf` („Sharp MZ - DMA + INH5 + memext“; deska nese i Z80-DMA na portu 6Bh a obvody pro INH5).

- **Mapovací registry:** dva **74F219** (IC3, IC7, RAM 16×4). Adresa registru = CPU A12–A15 (stránka), data
  D0–D3 a D4–D7 při `OUT (E7h)` (zápis dekóduje GAL16V8 IC12). Výstupy (pull-up 4k7) přes **74LS157** (IC8) na
  linky **B12–B18**.
- **B12–B18 = A12–A18** RAM **628512** (IC5, 512 KB) a flash **AM29F040** (IC2, 512 KB). Bit 7 dat vybírá RAM
  nebo flash (signály `RRCS`/`NRRCS` přes 74LS02).
- **74F219 nemá reset**, mapa po zapnutí je tedy náhodná (souhlasí s modelem emulátoru).
- **Bit 6 dat = B18 = A18 RAM (pin 1 IC5).**

## Výsledky

### MXDIAG 1 (2026-11-21, `mzdev/work/luftner/mxdiag1.bmp`)

```
MXDIAG 1 - MEMEXT TEST
MEMEXT: LUFTNER 512K
A: BANK ID
XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX      (banky 00-1F)
XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX      (20-3F)
................................      (40-5F)
................................      (60-7F)
ERR=40
00=40 01=41 02=42 03=43 04=44 05=45 06=46 07=47
B: 0. 1. 3. 5. 6. 7. 8. 9. A. B. C.
D: 0. 1X 3. 1X 3X B                   (pak zaseknuto, DONE chybí)
```

- **Bit 6 čísla banky (B18 → A18 RAM) nefunguje:** banka b a b+40h jsou stejná paměť. Použitelných je jen
  **256 KB**. Podezřelá místa: bit 6 v IC7 (DI/DO), kanál 74LS157, spoj k pinu 1 IC5, případně osazená
  menší RAM.
- **Test B tím nic nedokazuje:** testovací banky 40h+p se kryjí s identitou.
- **Test D selhal a program se rozsypal**, přestože se banky 8–15 a $78–$7C (= $38–$3C) nekryjí. Podezření na
  další vadu registrů stránek, ověří MXDIAG 2.
- **Pro RomWBW:** obraz 384 KB se do 256 KB nevejde. Zavaděč by navíc banky $80+n (4K banky 8n…) od 32K banky 7
  přepsal do společné banky $78–$7F (= $38–$3F). Zaseknutí už u 2. banky ukazuje na další chybu.

### MXDIAG 2 (nahrán 2026-11-21, `/mxdiag.mzf`)

- **Test A** jen jako souhrn (ERR a první 3 dvojice).
- **Test P (registry stránek, jen Lüftner):**
  - do bank 0–3F na +$E00 značky b a ¬b;
  - všechny stránky 0,1,3–C na banku $10+p;
  - pak každá stránka postupně na všech 64 bank: počet chyb, první `banka=přečteno`;
  - `!q` = po zápisu do registru p už stránka q neukazuje svou banku.
- **Test C** při přesně 64 chybách A (jen alias bitu 6) proběhne přes 64 bank.

Výsledek (`mzdev/work/luftner/mxdiag2.bmp`):

```
A: ERR=40 00=40 01=41 02=42
P: PAGE REGS, BANKS 00-3F
0:00 1:00 3:00 4:00 5:00 6:00 7:00 8:00 9:00 A:00 B:00 C:00   (každá na svém řádku)
C: DATA  (64 bank) ERR=00
F80: FF FF FF FF FF FF FF FF
FFF: 21 90 CD 22 32 11 21 03
DONE.
```

- **Registry všech stránek** (0, 1, 3–C) fungují pro banky 00–3F a navzájem se neovlivňují.
- **Data:** 256 KB bez chyby.
- **Flash funguje:** banka 80 je prázdná, banka FF má kód Z80.
- **Jediná dosud zjištěná vada je bit 6** (A18 RAM, banka b = b+40h). Test D v MXDIAG 1 a zavaděč ale zapisovaly
  banky $78–$7C (bit 6 = 1) a selhaly, to bit 6 samotný nevysvětluje. Další krok: MXDIAG 3.

### MXDIAG 3 (nahrán 2026-11-21)

- **Test P přes banky 40–7F:** značky v bankách 40–7F, základní mapa stránek $50+p. Zkouší zápis registrů s bitem
  6 = 1 jako u společné banky zavaděče.

Výsledek (`mzdev/work/luftner/mxdiag3.bmp`): A stejně (`ERR=40`), **P všechny stránky 00**, C 64 bank bez chyby, F
stejně, DONE.

## Závěr (2026-11-21)

- **MemExt Lüftner kamaráda má vadný bit 6 čísla banky** (linka B18 = A18 RAM 628512, pin 1 IC5). Banka b a
  b+40h jsou stejná paměť, A18 je pořád 1 (stav při pull-upu 4k7, tedy nejspíš přerušená cesta z IC7 / 74LS157,
  nebo nezapojený pin 1 IC5). **Použitelných je 256 KB.**
- **Vše ostatní funguje:** registry všech stránek (0, 1, 3–C) s bankami 00–7F, data 256 KB, flash.
- **RomWBW potřebuje 512 KB** (obraz 384 KB v bankách $80–$8B, společná banka $8F = 4K banky $78–$7F). Na této
  desce nepoběží, dokud se A18 neopraví.
- **Neobjasněné:** zavaděč se zasekl už u 2. 32K banky (offset 0x8045) a MXDIAG 1 v testu D. Podle alias A18 by
  zavaděč přepsal svůj kód až u 8. banky (fyzicky $78–$7F). Ověřit opakovaným spuštěním zavaděče (stejný offset přes
  ST-LINK?). Po opravě A18 to může zmizet.
- **Vylepšení zavaděčů** (hotovo 2026-12-24, viz „Kontrola MemExt v zavaděčích“): detekovat alias banek ($00 proti $40 u Lüftneru, u PEHU obdobně) a místo zaseknutí
  vypsat „MEMEXT ... 256K - ROMWBW NEEDS 512K“.

## Po opravě (2026-11-21)

- **Příčina: chybějící spoj na plošném spoji (chyba návrhu desky).** Linka A18 k pinu 1 IC5 nebyla propojená.
  - **Ve schématu** je spoj nakreslený tak, že se čáry jen dotýkají, ale nejsou elektricky spojené (chybí uzel /
    spojení netů). Plošný spoj se z toho vygeneroval bez této cesty.
  - **DRC na nic nepřišlo:** kontroluje desku proti netlistu ze schématu, a tam spoj chyběl taky.
  - **Nalezeno:** Mikeš podle doporučení (změřit, zda A18 na pinu 1 IC5 někdy klesne do 0) proměřil cestu
    šlusmetrem (zkoušečkou vodivosti) a zjistil, že spoj chybí.
  - **Oprava:** propojit spoj na desce (drátová propojka). Nic jiného nebylo potřeba.
  - **Pro další kusy této desky:** stejná vada je na všech deskách vyrobených z tohoto návrhu. Proměřit A18
    (pin 1 IC5) proti výstupu 74LS157 (IC8), případně spustit MXDIAG (`A: ERR=40`, `00=40 01=41 …` = tato vada).
    Ve schématu/návrhu desky spoj opravit (doplnit uzel), aby to nové desky neměly.
- **MXDIAG 3 po opravě** (`mzdev/work/luftner/fix2.bmp`): **A: ERR=00** (128 bank odlišných), P všechny stránky
  00, C přes 128 bank (512 KB) ERR=00, flash stejně, DONE. **MemExt je v pořádku.**
- **RomWBW po opravě běží** (autor potvrdil 2026-11-21): `mz800-ldr.mzf` z Unicard Manageru načte celý
  `MZ800_std.rom` a RomWBW nastartuje. Beze změny kódu, stejné soubory na SD jako před opravou (build z 2026-11-07),
  firmware Unikarty v0.35.
- **Neobjasněné zaseknutí** u 2. banky a v testu D MXDIAG 1 bylo nejspíš stejnou vadou (nezapojený A18,
  plovoucí vstup se mohl chovat nestabilně, ne jako trvalá 1). Dál se neověřovalo.
- **RomWBW tedy funguje s oběma MemExt na reálném HW:** PEHU (autor) i Lüftner (kamarád).

## Kontrola MemExt v zavaděčích (2026-12-24)

Zavaděče (Unicard `mz800-ldr.mzf` i disketový IPL) po detekci typu volají `MX_CHECK` (`Source/MZ800/mzcommon.asm`):

- **Co zkouší:** banka 0 a banky 1, 2, 4 … $20 (PEHU, 8K banky) nebo $40 (Lüftner, 4K banky) musí být různá paměť.
  Tím se ověří každý bit čísla RAM banky, tedy linky A13–A18 (PEHU) nebo A12–A18 (Lüftner). Používá první bajt
  každé banky přes stránku 4, původní obsah vrací (v obráceném pořadí, správně i při aliasu).
- **Při vadě** zavaděč nezačne načítat a vypíše místo `MEMEXT: LUFTNER 512K`:

  ```
  MEMEXT: LUFTNER 256K (A18 BAD)
  ERROR: ROMWBW NEEDS 512K MEMEXT
  STOPPED.
  ```

  Velikost je paměť pod vadnou linkou (A18 → 256K, A15 → 32K …). Když vadu nejde přiřadit bitu:
  `MEMEXT: ... (FAULTY BANKS)`.
- **Mikešova deska před opravou** by tedy hned ukázala `LUFTNER 256K (A18 BAD)`.
- **Nezkouší** bit 7 (u Lüftneru flash), zkraty mezi datovými bity ani celý obsah RAM. Na to je MXDIAG.
- **Test:** `python mzdev/tests/emu/run_mxfault.py`. Emulátor vadný MemExt neumí, proto test sestaví zavaděč se
  simulovanou vadou (`#DEFINE MX_FAULT_OR $40` nebo `MX_FAULT_AND $BF` před `#INCLUDE "mzfldr.asm"`, platí jen pro
  mapování v `MX_CHECK`) a ověří hlášku, zastavení a obnovení bajtů. Případy: Lüftner A18 trvale 1 / 0, Lüftner
  A15, PEHU A18, PEHU A13. Normální build `MX_FAULT_*` nedefinuje.
- MXDIAG vypisuje typ teď bez „512K“ (`MEMEXT: LUFTNER`), velikost neověřuje.
- **Ověřeno v emulátoru (2026-12-24, commit b6e1f212):** `run_memext`, `run_loader` (PEHU i Lüftner až po `DIR`),
  `run_ipl`, `run_mxdiag` a `run_mxfault` (všech 5 vad) ALL OK. Velikosti: hlavní část Unicard zavaděče končí na
  $C47B (limit $CF00), IPL má $75F B (limit $F00), MXDIAG končí na $2885 (limit $2E00).
- **Sestavení zavaděčů:** `Source/MZ800/Build.cmd` (přestaví i `Binary/MZ800_std.rom`). Z PowerShellu přes
  `cmd /c ".\Build.cmd"`, jinak cmd soubor nenajde (viz `vyvoj.md`, `NoDefaultCurrentDirectoryInExePath`).

## Co zůstává

- **Ověřit nový zavaděč na reálném MZ-800** (PEHU nebo opravený Lüftner): po načtení z Manageru musí dál ukázat
  `MEMEXT: ... 512K`, 12 teček a `Boot [H=Help]:`. Chybová větev jde ověřit jen s vadnou deskou (nebo
  simulací v emulátoru, `run_mxfault.py`).
- **Nahrát nový `Binary/mz800-ldr.mzf`** na SD Unikarty (u autora i u Mikeše, Mikešova karta 192.168.2.110,
  `ucftp.py put`), zatím se nenahrával.
- **MXDIAG** (`mzdev/tools/mxdiag`) je hotový nástroj pro kontrolu MemExt na libovolném MZ-800, stačí nahrát
  `mxdiag.mzf` na SD a spustit z Manageru. Výsledek v pořádku: `A: ERR=00`, P všechny 00, `C: ... ERR=00`, `DONE.`
- **Schéma** je v repu jako `Doc/MemExt4_DMA.pdf` (commit 9c2cf617).

## Průběh opravy (2026-11-21, časy UTC)

1. **20:17** zavaděč na Mikešově MZ stojí po 1. tečce (`vga1.bmp`). Přes ST-LINK `MZFrepo.offset` = 0x8045, soubory na
   SD md5 shodné s buildem z 2026-11-07. Strana Unikarty v pořádku, Z80 přestal volat `IN`.
2. **20:29** MXDIAG 1 nahrán přes FTP (`ucftp.py`, kontrola stažením přes HTTP `/SD/`).
3. **20:39** výsledek MXDIAG 1: `ERR=40`, banky 00–3F čtou 40–7F, test D `X` u stránek 1 a 3, pak pád.
4. **20:42** MXDIAG 2: registry stránek s bankami 00–3F v pořádku, 256 KB dat bez chyby, flash OK.
5. **20:45** MXDIAG 3: registry i s bankami 40–7F (bit 6 = 1) v pořádku. Závěr: vadná jen linka B18 = A18 RAM.
   Doporučení: změřit pin 1 IC5, jestli A18 někdy klesne do 0 (studený spoj, přerušená cesta, kanál 74LS157 IC8,
   výstup 74F219 IC7, případně jiná RAM).
6. **21:08** Mikeš proměřil šlusmetrem cestu A18: **chyběl spoj na desce** (ve schématu se čáry jen dotýkají bez
   propojení, proto to neodhalilo ani DRC). Spoj na desce propojil.
   Unicard Manager 3.0 beta 1 (fw 0.35) po startu ukazuje ikonku „L“ (pozná Lüftner), připojeno
   R:ucrd16, Q:mzfloader, A:boot720, B:blank720 (`fix1.bmp`).
7. **21:09** MXDIAG 3 po opravě: vše `ERR=00`, 128 bank, `DONE.` (`fix2.bmp`).
8. **22:27** autor potvrdil: RomWBW na Mikešově MZ-800 běží.

**Proč vadu emulátor ani detekce v zavaděči neodhalily:**
- Emulátor modeluje bezvadný Lüftner.
- `MX_DETECT` zkouší jen banky $20/$22 a stránky 4/5, alias $00/$40 nevidí, proto hlásil `LUFTNER 512K`.
- Nezapojený vstup A18 se choval převážně jako 1 (MXDIAG: b = b+40h), ale plovoucí vstup asi ne vždy stejně. To
  nejspíš vysvětluje zaseknutí zavaděče už u 2. banky a pád testu D, ač čistý alias by vadil až u 8. banky. Neověřeno,
  po opravě zmizelo.
- Přepsané znaky `$D001`/`$D002` („R??WBW“) na obrazovce zavaděče se nevysvětlily; po opravě se už neobjevily.

## Poznámky k nástrojům

- **ST-LINK:** `"C:/Program Files/STMicroelectronics/STM32Cube/STM32CubeProgrammer/bin/STM32_Programmer_CLI.exe"
  -c port=SWD mode=HOTPLUG -r32 0x2000ED28 452` = struktura `MZFrepo` firmwaru v0.35 (adresy z
  `..\unicard-mk3b\APPbuild800\APP.map`, platí jen pro tento build). Pole `offset` (pozice ve čteném souboru) bylo na
  0x2000EEA0. Při jiném firmwaru adresy znovu najít v jeho `APP.map`.
- **Na dálku:** obrazovka přes `vga.bmp`, reset MZ přes telnet `BOOT`. Klávesy na MZ zmáčknout nejde, spuštění
  programu z Manageru musí udělat člověk u stroje.
- **MXDIAG při vývoji:**
  - test P je jen pro Lüftner: u PEHU sdílí stránka 3 registr se stránkou 2 (8K banky po dvojicích stránek), kde
    běží program, a test se zasekl;
  - test zapisuje jen do mezery $xE00–$xEFF a na offset 0/1, aby alias banky nepřepsal vlastní kód;
  - TASM: dlouhé `JR` hlásí „Range of relative branch exceeded“, nahradit `JP`;
  - emulátor s náhodnou mapou Lüftneru po zapnutí (`luftner_force_init=False`) MZF často nenahraje
    („MZF body load failed“), `run_mxdiag.py` to bere jen jako informaci. Na reálném stroji Manager běží normálně.
- **FTP Unikarty mk3b:** chybí příkaz `SIZE` (502), `NLST` ignoruje cestu (nejdřív `CWD`). Heslo jen z
  `network.cfg`, nikdy ho nevypisovat.
- **Důkazy** v `mzdev/work/luftner/` (v gitu přidané přes `git add -f`, jinak je `mzdev/work/` ignorované): `vga1`, `mxdiag1–3`, `fix1–2` (.bmp/.png),
  `mzfrepo1.txt` (výpis ST-LINK), `sd-ldr.mzf`, `sd-rom.rom` (kopie ze SD), `run_mxdiag.log`.

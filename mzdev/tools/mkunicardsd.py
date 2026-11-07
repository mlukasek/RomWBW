"""Put together the Unicard SD card files for the tests on a real MZ-800 (standard library only).

    python mzdev/tools/mkunicardsd.py [DEST]      # default: UnicardSD in the repository root

Copy the contents of DEST onto the SD card, keeping the folders (see mzdev/docs/test-hw.md, "SD karta"):
    mz800-ldr.mzf                   the RomWBW loader, start it from the Unicard Manager
    romwbw/MZ800_std.rom            the RomWBW image (384 KB, with drive A:)
    romwbw/ucrd16.img               Unicard RAM disk, 16 MB: hd1k_cpm3 + hd1k_zpm3 (boot loader: 3 and 3.1)
    unicard/ramdisc.cfg             path of that image, without a line end (the Unicard firmware takes the whole
                                    file as the path); replaces your own one, back it up first
    unicard/mzfloader.cfg.romwbw    rename to mzfloader.cfg to make Q + reset start RomWBW instead of the Manager
                                    (back up the original, it holds /unicard/mgr800.mzf)
Run Build.cmd MZ800 std and Source\\BuildMZ800.cmd first. DEST is made again from scratch.
"""
import os
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BIN = os.path.join(ROOT, 'Binary')
RAMDISK = '/romwbw/ucrd16.img'
README = """RomWBW for the SHARP MZ-800: files for the Unicard SD card.

Copy everything onto the SD card, keeping the folders. Before that, back up the card's own
/unicard/ramdisc.cfg: the one here points the Unicard RAM disk to /romwbw/ucrd16.img.

mz800-ldr.mzf                 RomWBW loader, start it from the Unicard Manager
romwbw/MZ800_std.rom          RomWBW image
romwbw/ucrd16.img             Unicard RAM disk 16 MB: CP/M 3 (boot loader: 3) and ZPM3 (3.1)
unicard/ramdisc.cfg           path of the RAM disk image (no line end), read when the Unicard starts
unicard/mzfloader.cfg.romwbw  rename to mzfloader.cfg: Q + reset starts RomWBW instead of the Manager

Do not boot Lamac's CP/M with this RAM disk: it formats its first 4 KB (the boot area of CP/M 3).
More: mzdev/docs/test-hw.md in the MZ-RomWBW repository (branch mz800).
"""


def main():
    dest = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, 'UnicardSD'))
    if os.path.isdir(dest):
        shutil.rmtree(dest)
    for sub in ('romwbw', 'unicard'):
        os.makedirs(os.path.join(dest, sub))
    shutil.copy(os.path.join(BIN, 'mz800-ldr.mzf'), dest)
    shutil.copy(os.path.join(BIN, 'MZ800_std.rom'), os.path.join(dest, 'romwbw'))
    with open(os.path.join(dest, 'romwbw', 'ucrd16.img'), 'wb') as f:
        for name in ('hd1k_cpm3.img', 'hd1k_zpm3.img'):
            with open(os.path.join(BIN, name), 'rb') as src:
                shutil.copyfileobj(src, f)
    with open(os.path.join(dest, 'unicard', 'ramdisc.cfg'), 'wb') as f:
        f.write(RAMDISK.encode('ascii'))                      # no line end
    with open(os.path.join(dest, 'unicard', 'mzfloader.cfg.romwbw'), 'wb') as f:
        f.write(b'/mz800-ldr.mzf' + bytes([13]))              # CR terminated, as /unicard/mzfloader.cfg
    with open(os.path.join(dest, 'README.txt'), 'w', newline='\r\n') as f:
        f.write(README)
    for base, _, files in os.walk(dest):
        for name in sorted(files):
            path = os.path.join(base, name)
            print('%10d  %s' % (os.path.getsize(path), os.path.relpath(path, dest).replace(os.sep, '/')))


if __name__ == '__main__':
    main()

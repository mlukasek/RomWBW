"""The MemExt check of the loaders (MX_CHECK in Source/MZ800/mzcommon.asm) with a faulty MemExt.

The emulator has no faulty MemExt, so the loader is assembled again with a simulated dead bank bit
(#DEFINE MX_FAULT_OR / MX_FAULT_AND, applied to the banks MX_CHECK maps). Like the Luftner of 2026-11-21 with its
unconnected A18 (mzdev/docs/luftner.md): the loader must report the bad address line and the memory below it, then
stop, instead of hanging while loading. The first bytes of the banks it used for the check must be restored.

    python mzdev/tests/emu/run_mxfault.py
"""
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', '..', 'tools', 'emu'))
from mzemu import Emu, ROOT, WORK  # noqa: E402
from run_loader import text700  # noqa: E402

SRC = os.path.join(ROOT, 'Source', 'MZ800')
TASM = os.path.join(ROOT, 'Tools', 'tasm32', 'tasm.exe')
OUT = os.path.join(WORK, 'mxfault')

# (MemExt, #DEFINE, value, expected report line)
CASES = [
    ('LUFTNER', 'MX_FAULT_OR', '$40', 'MEMEXT: LUFTNER 256K (A18 BAD)'),   # A18 stuck at 1 (the real fault)
    ('LUFTNER', 'MX_FAULT_AND', '$BF', 'MEMEXT: LUFTNER 256K (A18 BAD)'),  # A18 stuck at 0
    ('LUFTNER', 'MX_FAULT_OR', '$08', 'MEMEXT: LUFTNER 32K (A15 BAD)'),
    ('PEHU', 'MX_FAULT_OR', '$20', 'MEMEXT: PEHU 256K (A18 BAD)'),
    ('PEHU', 'MX_FAULT_AND', '$FE', 'MEMEXT: PEHU 8K (A13 BAD)'),
]

failures = []


def check(cond, msg):
    print(('ok    ' if cond else 'FAIL  ') + msg)
    if not cond:
        failures.append(msg)


def build(name, value):
    """The Unicard loader with the simulated fault, in mzdev/work/mxfault. TASM runs in Source/MZ800 for the
    includes."""
    os.makedirs(OUT, exist_ok=True)
    base = os.path.join(OUT, 'ldr_%s_%s' % (name[9:].lower(), value[1:].lower()))
    with open(base + '.asm', 'w', newline='\r\n') as f:
        f.write('#DEFINE %s %s\n#INCLUDE "mzfldr.asm"\n' % (name, value))
    env = dict(os.environ, TASMTABS=os.path.dirname(TASM))
    r = subprocess.run([TASM, '-t80', '-g3', base + '.asm', base + '.mzf', base + '.lst'], cwd=SRC, env=env,
                       capture_output=True, text=True)
    if 'Number of errors = 0' not in r.stdout:
        print(r.stdout)
        raise SystemExit('assembly failed: %s' % base)
    return base + '.mzf'


def run(memext, name, value, expect):
    print('--- MemExt %s, %s %s' % (memext, name, value))
    mzf = build(name, value)
    sd = os.path.join(OUT, 'sd')
    os.makedirs(sd, exist_ok=True)
    shutil.copy(mzf, os.path.join(sd, 'mz800-ldr.mzf'))
    size = 8192 if memext == 'PEHU' else 4096
    with Emu(memext=memext, unicard_sd=sd, fill='RANDOM') as emu:
        exec_addr = emu.load_mzf(os.path.join(sd, 'mz800-ldr.mzf'))
        before = [emu.memext_read(b * size, 1) for b in range(512 * 1024 // size)]
        emu.set_pc(exec_addr)
        emu.run(30)
        lines = [l.rstrip() for l in text700(emu)]
        after = [emu.memext_read(b * size, 1) for b in range(512 * 1024 // size)]
    print('\n'.join(l for l in lines if l))
    screen = '\n'.join(lines)
    check(expect in lines, 'reports "%s"' % expect)
    check('ERROR: ROMWBW NEEDS 512K MEMEXT' in screen and 'STOPPED.' in screen, 'stops with ROMWBW NEEDS 512K')
    check('LOADING' not in screen, 'does not start loading')
    # the main part runs at $C000 (bank $C / 8K bank 6) and was copied there after the first read
    code = 0xC000 // size
    changed = [b for b in range(len(before)) if before[b] != after[b] and b != code]
    check(not changed, 'first bytes of the banks restored%s' % (' (changed: %s)' % changed if changed else ''))


if __name__ == '__main__':
    for case in CASES:
        run(*case)
    print('FAILED: %d' % len(failures) if failures else 'ALL OK')
    sys.exit(1 if failures else 0)

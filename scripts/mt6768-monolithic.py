#!/usr/bin/env python3
"""Convierte .config GKI + kernel_device_modules en monolitico para x6831 (MT6768)."""
import re
import sys

TEST = re.compile(r'(KUNIT|_TEST|TEST_|SELFTEST|TORTURE|BENCHMARK|SAMPLE|DUMMY|'
                  r'_KTF|FPGA|EMULATION|PKVM)')

OVERRIDES = {sym: 'n' for sym in (
    'CONFIG_DEVICE_MODULES_MMC_MTK',
    'CONFIG_BATTERY_MT6357',
    'CONFIG_BATTERY_MT6359P',
    'CONFIG_GAUGE_MT6375',
    'CONFIG_GAUGE_MT6379',
    'CONFIG_REGULATOR_MTK_VMM_ISP71',
    'CONFIG_DEVICE_MODULES_SCSI_UFS_MEDIATEK',
    'CONFIG_SCSI_UFS_MEDIATEK_DBG',
    'CONFIG_MTK_PUMP_EXPRESS_40_SUPPORT',
    'CONFIG_MTK_PUMP_EXPRESS_45_SUPPORT',
    'CONFIG_MTK_PUMP_EXPRESS_50_SUPPORT',
    'CONFIG_MTK_PUMP_EXPRESS_50_PLUS_SUPPORT',
    'CONFIG_BATTERY_MM8013',
    'CONFIG_DEVICE_MODULES_SND_SOC_MT6660',
    'CONFIG_SND_SOC_FS16XX',
)}

OTHER_SOC = re.compile(r'MT(2712|6761|6765|6779|6781|6785|6789|6833|6853|6855|6873|'
                       r'6877|6879|6885|6886|6893|6895|6897|6899|6983|6985|6989|'
                       r'6991|67[0-9][0-9]_?32|8[0-9]{3})(?![0-9])')

FAMILY_DROP = (
    (re.compile(r'^CONFIG_DRM_PANEL_'),
     re.compile(r'BRIDGE|ORIENTATION_QUIRKS|MIPI|SIMPLE|ILI7807')),
    (re.compile(r'^CONFIG_TOUCHSCREEN_'),
     re.compile(r'ILITEK')),
    (re.compile(r'MT6(357|359|363|366|368|373|375|377|379|681|685|338)(?![0-9])'), None),
    (re.compile(r'^CONFIG_MTK_CCU'), None),
)

def family_drop(sym):
    for match, keep in FAMILY_DROP:
        if match.search(sym) and not (keep and keep.search(sym)):
            return True
    return False

def main():
    path = sys.argv[1]
    out, stats = [], {'y': 0, 'test': 0, 'soc': 0}
    for line in open(path):
        m = re.match(r'^(CONFIG_[A-Za-z0-9_]+)=m$', line.rstrip('\n'))
        if not m:
            if line.startswith('# CONFIG_DEVICE_MODULES_ALLOW_BUILTIN is not set'):
                line = 'CONFIG_DEVICE_MODULES_ALLOW_BUILTIN=y\n'
            out.append(line)
            continue
        sym = m.group(1)
        if OVERRIDES.get(sym) == 'n':
            out.append('# %s is not set\n' % sym)
            continue
        if family_drop(sym):
            out.append('# %s is not set\n' % sym)
            stats['soc'] += 1
            continue
        if TEST.search(sym):
            out.append('# %s is not set\n' % sym)
            stats['test'] += 1
        elif OTHER_SOC.search(sym):
            out.append('# %s is not set\n' % sym)
            stats['soc'] += 1
        else:
            out.append('%s=y\n' % sym)
            stats['y'] += 1
    open(path, 'w').writelines(out)
    print('monolithic: %(y)d m->y, %(test)d test and %(soc)d other-SoC drivers dropped' % stats)

if __name__ == '__main__':
    main()

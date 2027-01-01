"""Exercise the staged installer or a built module ZIP in a temporary ROM tree."""
import os
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

from fontTools.ttLib import TTCollection, TTFont, newTable
from fontTools.ttLib.tables._f_v_a_r import Axis


PAIRS = {
    'NotoSerifHebrew': 'serif', 'NotoSerifThai': 'serif',
    'NotoSansGujarati': None, 'NotoSansOriya': None,
    'NotoSansLao': None, 'NotoSerifLao': 'serif',
}
OEM = '''<fonts-modification>
<family name="google-sans"><font>GoogleSans-Regular.ttf</font>
<font style="italic">GoogleSans-Italic.ttf</font></family>
<family name="google-sans-flex"><font>GoogleSansFlex-Regular.ttf</font>
<font>GoogleSansFlexRegular.ttf</font><font>VendorVF-Italic.otf</font></family>
<family name="product"><font>ProductSans.ttf</font><font>Vendor-Italic.otf</font></family>
<family name="inter"><font>InterVariable.ttf</font><font>InterVariable-Italic.ttf</font></family>
<family name="clock"><font>GoogleSansClock.ttf</font><font>GoogleSansTimer.ttf</font></family>
<family name="lock-clock"><font>GoogleSansDial.ttf</font></family>
<family name="indexed"><font index="1">GoogleSansIndexed.ttf</font></family>
<family name="collection"><font>GoogleSansSet.ttc</font><font>GoogleSansSetPeer.ttf</font></family>
</fonts-modification>'''


VENDOR_NAMES = ('fonts_base.xml', 'fonts_ule.xml', 'flyme_font_fallback.xml', 'flyme_fallback.xml')
PRIMARY = "<family\n lang = 'zh-Hans' vendor='保留'>"
VENDOR = ("""<?xml version="1.0"?>
<familyset version="23">
<!-- ignore <family lang="zh-Hans"><font>fake.ttf</font></family>
     and <family lang="zh-Hans"> -->
<vendor key="opaque"><family lang="zh-Hans"><font>nested.ttf</font></family></vendor>
<family lang="zh-Hans" fallbackFor="serif"><font>serif.ttf</font></family>
<family lang="zh-Hans"><font fallbackFor='serif'>serif.ttf</font></family>
<family lang="zh-Hans" variant="compact"><font>compact.ttf</font></family>
""" + PRIMARY + """
<font index="2" weight="400"><!-- OEM face -->NotoSansCJK-Regular.ttc<axis tag="wght" stylevalue="400"/></font>
<font weight="700">OEM-Bold.ttf</font></family>
<family lang="zh-Hans"><font>second.ttf</font></family>
<family><font>NotoSansGujarati-Regular.ttf</font><font weight="700">NotoSansGujarati-Bold.ttf</font></family>
<alias name="vendor" to="sans-serif"/></familyset>""").replace('\n', '\r\n').encode()


def verify_vendor(mod, log, output):
    data = output.read_bytes()
    assert data.count(b'<!-- MFGA:zh-Hans -->') == 1
    pos = VENDOR.index(PRIMARY.replace('\n', '\r\n').encode())
    assert data.startswith(VENDOR[:pos]) and data.endswith(VENDOR[pos:])
    insert = data[pos:pos + len(data) - len(VENDOR)]
    assert data.replace(insert, b'', 1) == VENDOR
    family = ET.fromstring(insert)
    assert family.attrib == {'lang': 'zh-Hans'}
    assert [(int(x.get('weight')), x.text) for x in family] == [
        (i*100, f'{f}.ttf') for i, f in enumerate((200,200,300,400,400,700,700,700,700), 1)]
    assert len(ET.fromstring(data)) == len(ET.fromstring(VENDOR)) + 1
    assert f'[{output}]' in log
    # Re-running on our own output must not create another layer.
    again = subprocess.run(['awk', '-f', mod / 'vendor_family.awk', output], stdout=subprocess.PIPE)
    assert again.returncode != 0 and not again.stdout
    legacy = subprocess.run(['awk', '-f', mod / 'vendor_family.awk'],
                            input=data.replace(b'<!-- MFGA:zh-Hans -->', b''), stdout=subprocess.PIPE)
    assert legacy.returncode != 0 and not legacy.stdout


def variable(src, dest, *tags):
    # Real SFNT directory and fvar records; not intended for rendering.
    with TTFont(src) as font:
        table = font['fvar'] = newTable('fvar')
        table.axes, table.instances = [], []
        for tag in tags:
            axis = Axis()
            axis.axisTag = tag
            axis.minValue, axis.defaultValue, axis.maxValue = 100, 400, 900
            axis.axisNameID = 1
            table.axes.append(axis)
        font.save(dest)


def check_mount_guard(root, command, env, api):
    adb = root / 'data/adb'
    installed = adb / 'modules/mfga_lxgw_wenkai_mono_nerd'
    legacy = adb / 'modules/MFGA_wenkai_mono_nerd'
    state = adb / 'mfga_lxgw_wenkai_mono_nerd'
    for directory in (installed / 'system/fonts', legacy, state):
        directory.mkdir(parents=True)
    (state / 'gms_block').write_text('preserve')
    (installed / 'system/fonts/400.ttf.disabled').write_text('preserve')
    mod = Path(env['MODPATH'])

    def snapshot():
        return {p.relative_to(adb): p.read_bytes() if p.is_file() else None
                for p in adb.rglob('*')}

    for weight, flag in ((200, None), (300, 'disable'), (400, 'remove'), (700, 'disable')):
        if flag:
            (installed / flag).touch()
        live = root / f'system/fonts/{weight}.ttf'
        live.touch()
        before = snapshot()
        result = subprocess.run(command, env=env, capture_output=True, text=True)
        assert result.returncode != 0 and '仍在挂载生效' in result.stderr, result
        assert '禁用或卸载旧版并重启一次' in result.stderr and live.name in result.stderr
        assert snapshot() == before and live.exists()
        assert not (mod / 'font-families.log').exists() and not (mod / '.generated-xml').exists()
        live.unlink()
        if flag:
            (installed / flag).unlink()
    # Simulate the next boot: the flag/directory may remain, the live mount does not.
    (installed / ('disable' if api == 34 else 'remove')).touch()


def run(root, src, api):
    mod = root / 'module'
    if src.is_dir():
        import shutil
        shutil.copytree(src, mod)
    else:
        with zipfile.ZipFile(src) as z:
            z.extractall(mod)
    # Redirect Android absolute paths, never the $MODPATH overlay paths.
    for name in ('customize.sh', 'search_dirs.sh'):
        script = mod / name
        text = script.read_text().replace('/data/adb/', f'{root}/data/adb/')
        # A quote preceding /system/ can also CLOSE "$MODPATH" in a glob.
        text = text.replace('"$MODPATH"/system/', '"$MODPATH/system/"')
        for prefix in ('"/system/', ' /system/', '"/$partition/'):
            text = text.replace(prefix, prefix[0] + str(root) + prefix[1:])
        if name == 'customize.sh':
            # Snapshot the real manifest immediately before its normal cleanup.
            text = text.replace('rm -f "$FONT_MANIFEST"', 'cp "$FONT_MANIFEST" "$MODPATH/manifest.test"\nrm -f "$FONT_MANIFEST"')
        script.write_text(text)
    system = root / 'system/fonts'
    product = root / 'product/fonts'
    ext = root / 'system_ext/fonts'
    for folder in (system, product, ext):
        folder.mkdir(parents=True)
        (folder.parent / 'etc').mkdir()
    for part in ('product', 'system_ext'):
        (root / 'system' / part).symlink_to(root / part, target_is_directory=True)
    vendor = ext.parent / 'etc'
    for name in VENDOR_NAMES:
        (vendor / name).write_bytes(VENDOR)
    for name, invalid in zip(VENDOR_NAMES, (
        '<other><family lang="zh-Hans"><font>X.ttf</font></family></other>',
        '<familyset><!-- <family lang="zh-Hans"><font>X</font></family> --></familyset>',
        '<familyset><family lang="zh-Hans"><font fallbackFor="serif">X</font></family></familyset>',
        '<familyset><family lang="zh-Hans"><font>X.ttf</font></family><broken></familyset>',
    )):
        (product.parent / 'etc' / name).write_text(invalid)
    for name in ('fonts_unknown.xml', 'fontOther.xml', 'fonts_customization.xml'):
        (vendor / name).write_bytes(VENDOR)
    configs = ('fonts.xml', 'font_fallback.xml')
    for name in configs:
        (root / 'system/etc' / name).write_text(
            '<familyset><family><font index="2">RobotoIndexed.ttf</font></family></familyset>')
    (root / 'product/etc/fonts_customization.xml').write_text(OEM)
    fonts = mod / 'system/fonts'
    static = root / 'static.ttf'
    static.write_bytes((fonts / 'Roboto-Regular.ttf').read_bytes())
    italic = (fonts / 'Roboto-Italic.ttf').read_bytes()
    assert not any((fonts / n).exists() for n in ('RobotoFlex-Regular.ttf', 'SysFont-Regular.ttf', 'SysSans-En-Regular.ttf'))
    presets = {n: (fonts / n).read_bytes() for n in
               ('Roboto-Regular.ttf', 'Roboto-Italic.ttf', 'DroidSansMono.ttf')}
    for n in presets:
        # Android 16 regression: VF Regular/Flex paired with a static Italic.
        if (api == 36 and n != 'Roboto-Italic.ttf') or (api == 34 and n == 'Roboto-Italic.ttf'):
            variable(static, system / n, 'wght', 'wdth')
        else:
            (system / n).write_bytes(static.read_bytes())
    if api == 36:
        variable(static, system / 'RobotoFlex-Regular.ttf', 'wght')
    variable(static, ext / 'SysVariable.ttf', 'wdth')
    variable(static, system / 'RobotoIndexed.ttf', 'wght')
    (system / 'RobotoBroken.ttf').write_bytes(b'not a font')
    (system / 'RobotoTruncated.ttf').write_bytes(static.read_bytes()[:2048])
    for stem in (*PAIRS, 'NotoSansThai', 'NotoSansHebrew'):
        reg = system / (stem + '-Regular.ttf')
        if api == 36 and stem in PAIRS:
            tags = ('wght', 'wdth') if 'Lao' in stem else ('wght',)
            variable(static, reg, *tags)
        else:
            reg.write_bytes(static.read_bytes())
        (system / (stem + '-Bold.ttf')).write_bytes(static.read_bytes())
    variable(static, system / 'NotoSerifGujarati-VF.ttf', 'wght')
    for face in ET.fromstring(OEM).iter('font'):
        if face.text.startswith(('GoogleSansFlex', 'InterVariable', 'VendorVF', 'GoogleSansClock', 'GoogleSansIndexed')):
            variable(static, product / face.text, 'wght')
        else:
            (product / face.text).write_bytes(static.read_bytes())
    # Test both a real collection and one disguised with a .ttf suffix.
    collection = TTCollection()
    with TTFont(static) as regular, TTFont(fonts / 'Roboto-Italic.ttf') as slanted:
        collection.fonts = [regular, slanted]
        collection.save(product / 'GoogleSansSet.ttc')
    (system / 'RobotoDisguised.ttf').write_bytes((product / 'GoogleSansSet.ttc').read_bytes())
    cases = [(system, 'Roboto-BoldItalic.ttf', 0, 'italic'),
             (product, 'GoogleSans-Bold.ttf', 0, 'regular'),
             (ext, 'Inter-Heavy.ttf', 0, 'regular'),
             (ext, 'Sys-Bold.ttf', 2097151, 'regular'),
             (ext, 'Sys-Black.ttf', 2097152, '700'),
             (ext, 'Sys-Light.ttf', 2097153, '300'),
             (system, 'Sys-Thin.ttf', 2097152, '200'),
             (system, 'Sys-Regular.ttf', 2097152, '400')]
    for directory, name, size, _ in cases:
        path = directory / name
        path.write_bytes(static.read_bytes())
        if size:
            with path.open('ab') as stream:
                stream.truncate(size)
    env = dict(os.environ, MODPATH=str(mod), API=str(api), BOOTMODE='true')
    stub = '''ui_print() { echo "$*"; }; abort() { echo "$*" >&2; exit 1; }
getprop() { case $1 in persist.sys.locale) echo zh_CN;; esac; }; set_perm_recursive() { :; }
. "$MODPATH/customize.sh"'''
    command = [os.getenv('TEST_SHELL', 'bash'), '-c', stub]
    check_mount_guard(root, command, env, api)
    proc = subprocess.run(command, env=env, stdout=subprocess.PIPE, text=True)
    assert proc.returncode == 0, proc.stdout
    print(f'API {api}: live mount guard, state preservation and clean reboot passed', flush=True)
    log = (mod / 'font-families.log').read_text()
    assert log.count('Verified OEM:') == 4 and log.count('Skip OEM:') == 4, log
    dest = mod / 'system/system_ext/etc'
    assert {f.name for f in dest.iterdir()} == set(VENDOR_NAMES)
    for name in VENDOR_NAMES:
        verify_vendor(mod, log, dest / name)
        assert (vendor / name).read_bytes() == VENDOR
        assert not (mod / 'system/product/etc' / name).exists()
        assert f"Skip OEM: {root}/system/product/etc/{name}" in log
    assert not (mod / 'system/product/etc/fonts_customization.xml').exists()
    assert not (mod / '.generated-xml').exists()
    assert not (mod / '.font-paths').exists()
    merged = {p.name: p for p in map(Path, (mod / 'manifest.test').read_text().splitlines())}
    for n, expected in presets.items():
        assert (fonts / n).read_bytes() == expected, n
        assert merged[n] == fonts / n, (n, merged[n])
    assert not list(mod.glob('.latin-*'))
    assert 'omit Roboto-Italic.ttf' not in log, log
    if api == 36:
        assert (fonts / 'RobotoFlex-Regular.ttf').read_bytes() == static.read_bytes()
    else:
        assert not (fonts / 'RobotoFlex-Regular.ttf').exists()
    assert (mod / 'system/system_ext/fonts/SysVariable.ttf').read_bytes() == static.read_bytes()
    for n in ('RobotoIndexed.ttf', 'RobotoBroken.ttf', 'RobotoTruncated.ttf', 'RobotoDisguised.ttf'):
        assert not (fonts / n).exists() and merged[n] == system / n, n
    for directory, name, _, ref in cases:
        out = (mod if directory == system else mod / 'system') / directory.relative_to(root) / name
        expected = {'italic': italic, 'regular': static.read_bytes()}.get(ref)
        if expected is None:
            expected = (fonts / (ref + '.ttf')).read_bytes()
        assert out.read_bytes() == expected, name
    for name in configs:
        result = mod / 'system/etc' / name
        if api == 34:
            assert result.read_bytes() == (mod / name).read_bytes()
            continue
        xml = ET.parse(result)
        flex = xml.findall(".//family[@name='roboto-flex']/font[@style='normal']")
        assert len(flex) == 9 and all(x.text == 'RobotoFlex-Regular.ttf' for x in flex)
        slants = xml.findall(".//family[@name='roboto-flex']/font[@style='italic']")
        assert len(slants) == 9 and all(x.text == 'Roboto-Italic.ttf' for x in slants)
        for stem, fallback in PAIRS.items():
            faces = [x for x in xml.iter('font') if x.text.strip() == stem + '-Regular.ttf']
            assert len(faces) == 2, (name, stem, len(faces))
            for x, w in zip(faces, ('400', '700')):
                assert x.get('fallbackFor') == fallback and x.get('weight') == w
                assert [a.attrib for a in x] == [{'tag': 'wght', 'stylevalue': w}]
            assert stem + '-Bold.ttf' not in result.read_text()
        assert 'NotoSansThai-Bold.ttf' in result.read_text()
        assert 'NotoSansHebrew-Bold.ttf' in result.read_text()
    assert (mod / 'font-families.log').read_text().count('VF 400/700:') == (12 if api == 36 else 0)
    for face in ET.fromstring(OEM).iter('font'):
        name = face.text
        output = mod / 'system/product/fonts' / name
        if name.startswith(('GoogleSansClock', 'GoogleSansTimer', 'GoogleSansDial', 'GoogleSansIndexed', 'GoogleSansSet')):
            assert not output.exists(), name
        else:
            assert output.read_bytes() == (italic if 'Italic' in name else static.read_bytes()), name
    # A different name and a VF without wght must not invent a weight axis.
    variable(static, system / 'Odd-Regular.ttf', 'wdth')
    (system / 'Odd-Bold.ttf').write_bytes(static.read_bytes())
    sample = root / 'other.xml'
    sample.write_text('''<familyset><!-- <family><font>ignored</font></family> -->
<family><font weight="400">Odd-Regular.ttf</font><font weight="700">Odd-Bold.ttf</font>
<font fallbackFor="serif">NotoSerifGujarati-VF.ttf</font>
<font fallbackFor="serif" weight="700">Odd-Bold.ttf</font></family></familyset>''')
    paths = root / 'paths'
    paths.write_text(''.join(str(x) + '\n' for x in system.iterdir()))
    log = root / 'other.log'
    cmd = ['awk', '-v', 'mode=repair', '-v', f'manifest={paths}', '-v', f'logpath={log}',
           '-f', str(mod / 'font_families.awk')]
    cleaned = ET.fromstring(subprocess.check_output(cmd + [sample]))
    assert [x.text for x in cleaned.iter('font')] == ['Odd-Regular.ttf', 'NotoSerifGujarati-VF.ttf']
    assert not list(cleaned.iter('axis')) and log.read_text().count('Fallback:') == 2
    # Idempotence requires the same merged overlay as the installer, not ROM-only VFs.
    paths.write_bytes((mod / 'manifest.test').read_bytes())
    assert subprocess.check_output(cmd + [result]) == result.read_bytes()
    print(f'API {api}: single-face VF replacement, Roboto Italic, TTC/index/Clock and damaged font protection passed', flush=True)
    print(f'API {api}: standard XML, ColorOS/Flyme, skip rules, Latin/Sys and manifest passed', flush=True)


if __name__ == '__main__':
    for version in (34, 36):
        with tempfile.TemporaryDirectory() as tmp:
            run(Path(tmp), Path(sys.argv[1]), version)

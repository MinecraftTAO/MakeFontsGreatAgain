"""Exercise the staged installer or a built module ZIP in a temporary ROM tree."""
import os
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

from fontTools.ttLib import TTFont, newTable
from fontTools.ttLib.tables._f_v_a_r import Axis


PAIRS = {
    'NotoSerifHebrew': 'serif', 'NotoSerifThai': 'serif',
    'NotoSansGujarati': None, 'NotoSansOriya': None,
    'NotoSansLao': None, 'NotoSerifLao': 'serif',
}
OEM = '''<fonts-modification>
<family name="google-sans"><font supportedAxes="wght">GoogleSans-Regular.ttf</font>
<font style="italic">GoogleSans-Italic.ttf<axis tag="wght" stylevalue="400"/></font></family>
<family name="google-sans-flex"><font>GoogleSansFlex-Regular.ttf</font><font>Vendor-Italic.otf</font></family>
<family name="inter"><font>InterVariable.ttf</font><font>InterVariable-Italic.ttf</font></family>
<family name="clock"><font>GoogleSansClock.ttf</font><font>GoogleSansTimer.ttf</font></family>
</fonts-modification>'''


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
        for prefix in ('"/system/', ' /system/', '"/$partition/'):
            text = text.replace(prefix, prefix[0] + str(root) + prefix[1:])
        script.write_text(text)
    system = root / 'system/fonts'
    product = root / 'product/fonts'
    for folder in (system, product):
        folder.mkdir(parents=True)
        (folder.parent / 'etc').mkdir()
    configs = ('fonts.xml', 'font_fallback.xml')
    for name in configs:
        (root / 'system/etc' / name).touch()
    (root / 'product/etc/fonts_customization.xml').write_text(OEM)
    static = mod / 'system/fonts/Roboto-Regular.ttf'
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
        variable(static, product / face.text, 'wght')
    env = dict(os.environ, MODPATH=str(mod), API=str(api))
    stub = '''ui_print() { echo "$*"; }; abort() { echo "$*" >&2; exit 1; }
getprop() { case $1 in persist.sys.locale) echo zh_CN;; esac; }; set_perm_recursive() { :; }
. "$MODPATH/customize.sh"'''
    subprocess.run([os.getenv('TEST_SHELL', 'bash'), '-c', stub], check=True, env=env)
    for name in configs:
        result = mod / 'system/etc' / name
        if api == 34:
            assert result.read_bytes() == (mod / name).read_bytes()
            continue
        xml = ET.parse(result)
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
    for face in product.iterdir():
        output = mod / 'system/product/fonts' / face.name
        if 'Clock' in face.name or 'Timer' in face.name:
            assert not output.exists()
        else:
            ref = static.with_name('Roboto-Italic.ttf') if 'Italic' in face.name else static
            assert output.read_bytes() == ref.read_bytes(), face.name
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
    assert subprocess.check_output(cmd + [result]) == result.read_bytes()
    print(f'API {api}: both XML files and OEM family replacement passed', flush=True)


if __name__ == '__main__':
    for version in (34, 36):
        with tempfile.TemporaryDirectory() as tmp:
            run(Path(tmp), Path(sys.argv[1]), version)

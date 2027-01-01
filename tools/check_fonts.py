"""Check the actual staged module, not the font download cache."""
import re
import sys
import xml.etree.ElementTree as ET
from functools import lru_cache
from pathlib import Path

from fontTools.ttLib import TTFont


@lru_cache(None)
def axes(path, index):
    with TTFont(path, fontNumber=index, lazy=True) as font:
        if 'fvar' not in font:
            return frozenset()
        return frozenset(a.axisTag for a in font['fvar'].axes)


def check(stage, xml):
    root = ET.parse(stage / xml).getroot()
    for node in root.iter():
        if 'supportedAxes' in node.attrib and (xml == 'fonts.xml' or node.tag != 'font'):
            raise ValueError(f'{xml}: forbidden supportedAxes on <{node.tag}>')

    if sum(1 for _ in root.iter('font')) != len(root.findall('.//family/font')):
        raise ValueError(f'{xml}: <font> outside <family>')
    for family in root.iter('family'):
        groups = {}
        for face in family.findall('font'):
            name = ((face.text or '') + ''.join(child.tail or '' for child in face)).strip()
            if not name or Path(name).name != name:
                raise ValueError(f'{xml}: invalid font name {name!r}')
            path = stage / 'system/fonts' / name
            declared = face.get('supportedAxes')
            # RobotoFlex-Regular is supplied by the ROM, not a static package clone.
            main = re.fullmatch(r'(?:\d+|Roboto(?:Flex)?-.*|DroidSansMono|ZDigit-.*)\.ttf', name)
            if not path.is_file():
                if (main and name != 'RobotoFlex-Regular.ttf') or declared is not None:
                    raise ValueError(f'{xml}: missing {name}')
                continue  # Optional system fonts (Noto, OEM, etc.) belong to the ROM.
            actual = axes(path, int(face.get('index', '0')))
            required = {axis.attrib['tag'] for axis in face.findall('axis')}
            if declared is not None:
                tags = [tag.strip() for tag in declared.split(',')]
                if tags not in (['wght'], ['wght', 'ital'], ['ital', 'wght']):
                    raise ValueError(f'{xml}: {name}: invalid supportedAxes={declared!r}')
                required.update(tags)
            if required - actual:
                raise ValueError(f'{xml}: {name}: missing fvar axes {sorted(required - actual)}')
            # SystemFonts splits a fallback family by fallbackFor before native creation.
            group = face.get('fallbackFor')
            if groups.setdefault(group, actual) != actual:
                raise ValueError(f'{xml}: mixed fvar axis sets in family {family.attrib}: {name}')


if __name__ == '__main__':
    for config in ('fonts.xml', 'font_fallback.xml'):
        check(Path(sys.argv[1]), config)
        print(f'[build] Validated {config}')

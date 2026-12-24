"""Copy pinned Eden overlay resources and render their original artwork for Flutter.

Usage: python3 tools/import_eden_overlay.py /path/to/pinned/eden/repo
Requires CairoSVG 2.9.1. No emulator code is built or executed.
"""
from pathlib import Path
import hashlib
import json
import shutil
import sys
import xml.etree.ElementTree as ET

import cairosvg

project = Path(__file__).resolve().parents[1]
upstream = Path(sys.argv[1]).resolve()
reference = project / 'third_party/eden'
assets = project / 'assets/eden'
assets.mkdir(parents=True, exist_ok=True)
android = upstream / 'src/android/app/src/main'
ns = '{http://schemas.android.com/apk/res/android}'
svg_ns = 'http://www.w3.org/2000/svg'
ET.register_namespace('', svg_ns)

controls = {
    'east': ('BUTTON_A', 'facebutton_a', .11),
    'south': ('BUTTON_B', 'facebutton_b', .11),
    'north': ('BUTTON_X', 'facebutton_x', .11),
    'west': ('BUTTON_Y', 'facebutton_y', .11),
    'start': ('BUTTON_PLUS', 'facebutton_plus', .07),
    'select': ('BUTTON_MINUS', 'facebutton_minus', .07),
    'home': ('BUTTON_HOME', 'facebutton_home', .07),
    'capture': ('BUTTON_CAPTURE', 'facebutton_screenshot', .07),
    'l1': ('BUTTON_L', 'l_shoulder', .26),
    'r1': ('BUTTON_R', 'r_shoulder', .26),
    'l2': ('BUTTON_ZL', 'zl_trigger', .26),
    'r2': ('BUTTON_ZR', 'zr_trigger', .26),
    'l3': ('BUTTON_STICK_L', 'button_l3', .155),
    'r3': ('BUTTON_STICK_R', 'button_r3', .155),
    'leftStick': ('STICK_L', 'joystick_range', .3),
    'rightStick': ('STICK_R', 'joystick_range', .3),
    'dpad': ('COMBINED_DPAD', 'dpad_standard', .25),
}
names = [*['facebutton_' + n for n in ['a', 'b', 'x', 'y', 'plus', 'minus', 'home', 'screenshot']],
         'l_shoulder', 'r_shoulder', 'zl_trigger', 'zr_trigger', 'button_l3', 'button_r3', 'joystick']
drawables = [n + suffix for n in names for suffix in ['', '_depressed']]
drawables += ['joystick_range', 'dpad_standard', 'dpad_standard_cardinal_depressed',
              'dpad_standard_diagonal_depressed']
copied = {}

def copy(source, relative):
    destination = reference / relative
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, destination)
    copied[relative] = hashlib.sha256(destination.read_bytes()).hexdigest()

def color(value):
    value = value.removeprefix('#')
    if len(value) in [3, 4]:
        value = ''.join(c * 2 for c in value)
    if len(value) == 8:
        return '#' + value[2:], int(value[:2], 16) / 255
    if len(value) == 6:
        return '#' + value, 1
    raise ValueError(value)

def render(source, destination):
    vector = ET.parse(source).getroot()
    width, height = float(vector.get(ns + 'viewportWidth')), float(vector.get(ns + 'viewportHeight'))
    svg = ET.Element('{' + svg_ns + '}svg', width=str(width), height=str(height),
                     viewBox=f'0 0 {width} {height}')
    defs = ET.SubElement(svg, 'defs')
    group = ET.SubElement(svg, 'g', opacity=vector.get(ns + 'alpha', '1'))
    for index, path in enumerate(vector):
        if path.tag != 'path':
            raise ValueError('Unsupported vector element ' + path.tag)
        attrs = {'d': path.get(ns + 'pathData'), 'fill': 'none'}
        for kind in ['fill', 'stroke']:
            fill = path.get(ns + kind + 'Color')
            if fill:
                rgb, alpha = color(fill)
                attrs[kind] = rgb
                attrs[kind + '-opacity'] = str(alpha * float(path.get(ns + kind + 'Alpha', '1')))
        for child in path:
            if child.get('name') != 'android:fillColor':
                raise ValueError('Unsupported path attribute')
            grad = child[0]
            kind = grad.get(ns + 'type', 'linear')
            identifier = f'gradient{index}'
            ga = {'id': identifier, 'gradientUnits': 'userSpaceOnUse'}
            if kind == 'radial':
                ga.update(cx=grad.get(ns + 'centerX'), cy=grad.get(ns + 'centerY'),
                          r=grad.get(ns + 'gradientRadius'))
            elif kind == 'linear':
                ga.update(x1=grad.get(ns + 'startX'), y1=grad.get(ns + 'startY'),
                          x2=grad.get(ns + 'endX'), y2=grad.get(ns + 'endY'))
            else:
                raise ValueError('Unsupported gradient ' + kind)
            gradient = ET.SubElement(defs, kind + 'Gradient', ga)
            for item in grad:
                rgb, alpha = color(item.get(ns + 'color'))
                ET.SubElement(gradient, 'stop', offset=item.get(ns + 'offset'),
                              **{'stop-color': rgb, 'stop-opacity': str(alpha)})
            attrs['fill'] = f'url(#{identifier})'
            attrs['fill-opacity'] = path.get(ns + 'fillAlpha', '1')
        if path.get(ns + 'strokeWidth'):
            attrs['stroke-width'] = path.get(ns + 'strokeWidth')
        ET.SubElement(group, 'path', attrs)
    longest = 768
    cairosvg.svg2png(bytestring=ET.tostring(svg), write_to=str(destination),
                    output_width=round(longest * width / max(width, height)),
                    output_height=round(longest * height / max(width, height)))
    return width, height

dimensions = {}
for name in drawables:
    source = android / 'res/drawable' / (name + '.xml')
    copy(source, 'res/drawable/' + source.name)
    dimensions[name] = render(source, assets / (name + '.png'))

for filename in ['InputOverlay.kt', 'InputOverlayDrawableButton.kt', 'InputOverlayDrawableDpad.kt',
                 'InputOverlayDrawableJoystick.kt', 'OverlayArtwork.kt', 'OverlayBitmapTint.kt',
                 'OverlayColors.kt', 'model/OverlayControl.kt', 'model/OverlayLayout.kt']:
    copy(android / 'java/org/yuzu/yuzu_emu/overlay' / filename, filename)
copy(android / 'res/values/integers.xml', 'res/values/integers.xml')
copy(android / 'jni/android_settings.h', 'android_settings.h')
copied['LICENSE.txt'] = hashlib.sha256((reference / 'LICENSE.txt').read_bytes()).hexdigest()

integers = {e.get('name'): int(e.text) for e in ET.parse(android / 'res/values/integers.xml').getroot()}
lines = ['// Generated from pinned Eden resources by tools/import_eden_overlay.py.',
         '// Copyright Eden/Yuzu contributors. SPDX-License-Identifier: GPL-3.0-or-later',
         '// Positions, aspect ratios, default scales and visibility are unchanged.',
         'const edenLayoutRevision = 2;',
         'const edenDefaultPositions = <bool, Map<String, (double, double)>>{']
for landscape, suffix in [(False, '_PORTRAIT'), (True, '')]:
    lines.append(f'  {str(landscape).lower()}: {{')
    for identifier, (resource, name, scale) in controls.items():
        x, y = integers[resource + '_X' + suffix] / 1000, integers[resource + '_Y' + suffix] / 1000
        lines.append(f"    '{identifier}': ({x}, {y}),")
    lines.append('  },')
lines += ['};', 'const edenArtwork = <String, (String, double, double)>{']
for identifier, (resource, name, scale) in controls.items():
    width, height = dimensions[name]
    lines.append(f"  '{identifier}': ('{name}', {scale}, {width / height}),")
lines += ['};', "const edenDefaultHidden = {'home', 'capture'};"]
(project / 'lib/eden_layout.dart').write_text('\n'.join(lines) + '\n')
(reference / 'PROVENANCE.json').write_text(json.dumps({
    'repository': 'https://git.eden-emu.dev/eden-emu/eden',
    'mirror': 'https://github.com/eden-emulator/mirror',
    'commit': '8caacfe80d70fb09f155f8d547b421666f564520',
    'files': copied,
    'rendering': {'renderer': 'CairoSVG ' + cairosvg.__version__, 'longest_side_pixels': 768,
                  'palette': 'Original (un-tinted stock artwork)',
                  'note': 'Android paths/gradients/root alpha/path alpha preserved; PNGs are transparent.'},
    'assets': {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(assets.glob('*.png'))}
}, indent=2) + '\n')
print(f'Imported {len(drawables)} Eden drawables and exact portrait/landscape defaults.')

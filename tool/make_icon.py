# Disegna l'icona di Studiando (una carta con un'onda sonora) per Android, iOS e Windows.
#   python tool/make_icon.py        (serve Pillow)
import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / 'android/app/src/main/res'
GREEN, MINT, PAPER = (47, 93, 80), (143, 194, 176), (250, 248, 244)
S = 1728  # tela di lavoro: 108 dp × 16


def bars(draw, color):
    for i, h in enumerate((150, 300, 430, 260, 130)):
        x = S / 2 + (i - 2) * 112
        draw.rounded_rectangle((x - 34, S / 2 - h / 2, x + 34, S / 2 + h / 2), 34, fill=color)


def card(color, angle):
    layer = Image.new('RGBA', (S, S))
    ImageDraw.Draw(layer).rounded_rectangle(
        (S / 2 - 390, S / 2 - 310, S / 2 + 390, S / 2 + 310), 90, fill=color)
    return layer.rotate(angle, Image.BICUBIC)


foreground = Image.alpha_composite(card(MINT, 11), card(PAPER, -3))
bars(ImageDraw.Draw(foreground), GREEN)
monochrome = Image.new('RGBA', (S, S))
bars(ImageDraw.Draw(monochrome), PAPER)


def flat(radius):
    """Icona intera (sfondo più disegno), ritagliata alla zona visibile di 72 dp."""
    full = Image.new('RGBA', (S, S), GREEN)
    full.alpha_composite(foreground)
    crop = full.crop((S // 6, S // 6, S - S // 6, S - S // 6))
    mask = Image.new('L', crop.size)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, *crop.size), radius * crop.width, fill=255)
    crop.putalpha(mask)
    return crop


def save(image, size, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.LANCZOS).save(path)


for density, scale in {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
    folder = RES / f'mipmap-{density}'
    save(flat(0.22), int(48 * scale), folder / 'ic_launcher.png')
    save(foreground, int(108 * scale), folder / 'ic_launcher_foreground.png')
    save(monochrome, int(108 * scale), folder / 'ic_launcher_monochrome.png')

(RES / 'mipmap-anydpi-v26').mkdir(exist_ok=True)
(RES / 'mipmap-anydpi-v26/ic_launcher.xml').write_text(
    '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
''', encoding='utf-8')
(RES / 'values/ic_launcher_background.xml').write_text(
    '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#2F5D50</color>
</resources>
''', encoding='utf-8')
flat(0.22).resize((256, 256), Image.LANCZOS).save(
    ROOT / 'windows/runner/resources/app_icon.ico',
    sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])
flat(0.22).resize((512, 512), Image.LANCZOS).save(ROOT / 'assets/icona-512.png')

# iOS vuole un quadrato pieno, senza trasparenza: gli angoli li arrotonda il sistema.
IOS = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
square = flat(0).convert('RGB')
for icon in json.loads((IOS / 'Contents.json').read_text())['images']:
    side = float(icon['size'].split('x')[0]) * int(icon['scale'][0])
    save(square, int(side), IOS / icon['filename'])

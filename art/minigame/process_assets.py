"""Crop, clean generated alpha, resize/pad, and assemble. No artwork/text drawing."""
import json
import shutil
from pathlib import Path
from PIL import Image, ImageFilter
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / 'art/minigame'
OUT = ROOT / 'game/assets/minigame'
records = json.loads((ART / 'generation_log.json').read_text())['calls']
manifest = json.loads((ART / 'tokens_manifest.json').read_text())
(ART / 'sheets').mkdir(exist_ok=True)
for directory in ('tokens', 'headers'):
    (OUT / directory).mkdir(parents=True, exist_ok=True)

def cutout(image, size):
    image = image.convert('RGBA')
    # Remove generated background speckles using only alpha-mask filtering.
    alpha = image.getchannel('A')
    alpha = alpha.point(lambda a: 255 if a >= 160 else 0)
    alpha = alpha.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(5))
    alpha = alpha.filter(ImageFilter.MedianFilter(7))
    image.putalpha(alpha)
    image = image.crop(alpha.getbbox())
    # Resize the generated card to its requested game footprint, then pad 2px.
    image = image.resize((size[0] - 4, size[1] - 4), Image.Resampling.LANCZOS)
    padded = Image.new('RGBA', size, (0, 0, 0, 0))
    padded.alpha_composite(image, (2, 2))
    # Clear hidden RGB in transparent pixels, preventing texture-filter halos.
    pixels = np.array(padded)
    pixels[pixels[:, :, 3] == 0, :3] = 0
    return Image.fromarray(pixels)

cuts = [
    [0, 377, 678, 968, 1254],
    [0, 337, 635, 926, 1254],
    [0, 345, 647, 946, 1254],
    [0, 326, 638, 953, 1254],
    [0, 344, 642, 942, 1254],
    [0, 327, 633, 938, 1254],
    [0, 347, 650, 949, 1254],
    [0, 350, 660, 948, 1254],
]
paths = []
for sheet_index in range(8):
    source = Path(records[sheet_index]['source'])
    shutil.copy2(source, ART / 'sheets' / f'tokens_{sheet_index + 1:02}.png')
    sheet = Image.open(source)
    mid = sheet.width // 2
    for row in range(4):
        entry = manifest[sheet_index * 4 + row]
        for col, language in enumerate(('id', 'en')):
            token = sheet.crop((col * mid, cuts[sheet_index][row], (col + 1) * mid, cuts[sheet_index][row + 1]))
            target = OUT / 'tokens' / f'{entry["key"]}_{language}.png'
            cutout(token, (340, 184)).save(target)
            paths.append(target)

source = Path(records[9]['source'])
shutil.copy2(source, ART / 'sheets' / 'headers.png')
sheet = Image.open(source)
mid = sheet.width // 2
header_cuts = [0, 218, 427, 636, 836, 1024]
for row, kind in enumerate(('catch', 'quiz', 'chat', 'timing', 'mash')):
    for col, language in enumerate(('id', 'en')):
        badge = sheet.crop((col * mid, header_cuts[row], (col + 1) * mid, header_cuts[row + 1]))
        target = OUT / 'headers' / f'{kind}_{language}.png'
        cutout(badge, (360, 100)).save(target)
        paths.append(target)

# Replace the two quote labels with the regenerated straight-quote pair.
source = Path(records[10]['source'])
shutil.copy2(source, ART / 'sheets' / 'where_are_you_straight_quotes.png')
sheet = Image.open(source)
mid = sheet.width // 2
for col, language in enumerate(('id', 'en')):
    token = sheet.crop((col * mid, 0, (col + 1) * mid, sheet.height))
    cutout(token, (340, 184)).save(OUT / 'tokens' / f'where_are_you_{language}.png')

# Contact sheet: only compose generated artwork on the requested mid-grey.
contact = Image.new('RGB', (1480, 19 * 196 + 12), (128, 128, 128))
for index, path in enumerate(paths):
    image = Image.open(path)
    x = 10 + (index % 4) * 368 + (360 - image.width) // 2
    y = 10 + (index // 4) * 196 + (184 - image.height) // 2
    contact.paste(image, (x, y), image)
contact.save(ART / 'contact_sheet.png')

checks = []
for path in paths:
    im = Image.open(path)
    expected = (340, 184) if path.parent.name == 'tokens' else (360, 100)
    corners = [im.getpixel(point)[3] for point in ((0, 0), (im.width - 1, 0), (0, im.height - 1), (im.width - 1, im.height - 1))]
    assert im.mode == 'RGBA' and im.size == expected and corners == [0, 0, 0, 0], path
    checks.append({'file': str(path.relative_to(ROOT)).replace('\\', '/'), 'mode': im.mode, 'size': list(im.size), 'corner_alpha': corners})
(ART / 'verification.json').write_text(json.dumps({'image_gen_calls': len(records), 'asset_count': len(paths), 'files': checks}, indent=2))
print(f'PASS: {len(paths)} RGBA assets, exact sizes, transparent corners. Contact sheet saved.')

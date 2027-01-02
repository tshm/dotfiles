"""Build Herdr's single terminal family from FiraCode Nerd Font and UDEV Gothic NF."""
import sys
from pathlib import Path
from unicodedata import east_asian_width

from fontTools.ttLib import TTFont


family = 'Herdr Mono JP'
fira, udev, output = map(Path, sys.argv[1:])
for style in ('Regular', 'Bold'):
    font = TTFont(fira / f'FiraCodeNerdFont-{style}.ttf', recalcTimestamp=False)
    jp = TTFont(udev / f'UDEVGothicNF-{style}.ttf')
    cell = font['hmtx'][font.getBestCmap()[ord('0')]][0]
    # Center UDEV outlines on Fira's grid without stretching the strokes.
    dy = (font['hhea'].ascent + font['hhea'].descent - jp['hhea'].ascent - jp['hhea'].descent) // 2
    glyphs = font['glyf'].glyphs
    metrics = font['hmtx'].metrics
    cmaps = [table for table in font['cmap'].tables if table.isUnicode()]
    for code, source in jp.getBestCmap().items():
        width = east_asian_width(chr(code))
        if width not in ('W', 'F', 'H'):
            continue
        name = 'jp.' + source
        if name not in glyphs:
            advance = cell if width == 'H' else 2 * cell
            dx = (advance - jp['hmtx'][source][0]) // 2
            glyph = jp['glyf'][source]
            glyph.removeHinting()
            if glyph.numberOfContours:
                assert not glyph.isComposite(), source
                glyph.coordinates.translate((dx, dy))
            glyphs[name] = glyph
            metrics[name] = (advance, jp['hmtx'][source][1] + dx)
        for table in cmaps:
            if code <= 0xffff or table.format == 12:
                table.cmap[code] = name
    font.setGlyphOrder(list(glyphs))
    font['OS/2'].recalcUnicodeRanges(font)

    names = font['name']
    full = f'{family} {style}'
    labels = {0: names.getDebugName(0) + '\n' + jp['name'].getDebugName(0),
              1: family, 3: full, 4: full, 6: f'HerdrMonoJP-{style}'}
    for record in names.names:
        if record.nameID in labels:
            record.string = labels[record.nameID]
    path = output / f'HerdrMonoJP-{style}.ttf'
    font.save(path)

    with TTFont(path) as built:
        cmap = built.getBestCmap()
        for char in 'A0ﾝあア日「」':
            assert built['hmtx'][cmap[ord(char)]][0] == cell * (1 if char in 'A0ﾝ' else 2)

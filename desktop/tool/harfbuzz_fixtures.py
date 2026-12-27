#!/usr/bin/env python3
"""د PDF د لیک د ازموینې لپاره معیاري ځوابونه له HarfBuzz څخه.

HarfBuzz هغه انجن دی چې کروم، اندروید، فایرفاکس او Flutter يې د لیک لپاره
کاروي. دا سکریپټ د هرې کلمې ګلیفونه، پلنوالی او د حرکاتو ځایونه ثبتوي؛
test/pdf_pashto_test.dart يې بیا زموږ د PDF له پایلې سره پرتله کوي.

کارونه:  pip install uharfbuzz && python3 tool/harfbuzz_fixtures.py
"""
import json
import os

import uharfbuzz as hb

HERE = os.path.dirname(os.path.abspath(__file__))
FONTS = os.path.join(HERE, '..', 'assets', 'fonts')

LETTERS = 'ابپتټثجځچڅحخدډذرړزژږسشښصضطظعغفقکګلمنڼوهیېۍئيۀ'
WORDS = '''ښوونځی ټولګی پښتو ډېر ستړۍ اوږد ګډوډ مېنه پېژند لږ سپینۍ څانګه ځوان
څښتن ښځه ګڼ بڼه کړنه پوښتنې ازموینه څلورنیم‌میاشتنۍ کلنۍ زده‌کړې سه‌پارچه
پنځه‌ویشت ډله‌ییز کتاب‌پلورنځی لا لأ لإ لآ علاوه سلام اسلامي الله محمد
بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ اَلْحَمْدُ لِلّٰهِ رَبِّ الْعَالَمِيْنَ مُحَمَّدٌ كُفُوًا (احمد)'''.split()


def shape(font, text):
    buf = hb.Buffer()
    buf.add_str(text)
    buf.direction, buf.script, buf.language = 'rtl', 'Arab', 'ps'
    hb.shape(font, buf, {})
    out = []
    for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
        out += [info.codepoint, pos.x_advance, pos.x_offset, pos.y_offset]
    return out


def main():
    texts = WORDS + [f'ب{c}ب' for c in LETTERS] + [f'{c}{c}' for c in LETTERS]
    result = {}
    for name in ('Vazirmatn-Regular', 'Vazirmatn-Bold', 'NotoNaskhArabic-Regular'):
        with open(os.path.join(FONTS, name + '.ttf'), 'rb') as f:
            font = hb.Font(hb.Face(f.read()))
        result[name] = {t: shape(font, t) for t in texts}
    path = os.path.join(HERE, '..', 'test', 'fixtures', 'harfbuzz_shapes.json')
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf8') as f:
        json.dump(result, f, ensure_ascii=False, indent=0, separators=(',', ':'))
    print(len(texts), 'texts ->', os.path.relpath(path))


if __name__ == '__main__':
    main()

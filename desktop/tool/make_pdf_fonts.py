#!/usr/bin/env python3
"""
د PDF لپاره د Vazirmatn یوه نسخه جوړوي چې د پښتو ګډېدونکي بڼې لري.

ولې؟ د `pdf` کتابتون عربي شکل‌ورکوونکی (shaper) HarfBuzz نه کاروي؛
هر توری د Unicode «Presentation Forms» کوډ ته اړوي او فونټ له هغه
کوډه ګلیف غواړي. د پښتو توري (ټ ځ څ ډ ړ ږ ښ ګ ڼ ۍ) دا رسمي کوډونه نه
لري، او Vazirmatn د «ې» (FBE4–FBE7) کوډونه هم نه لري. نو:

  • د ې لپاره: FBE4..FBE7 → د فونټ د GSUB له init/medi/fina ګلیفونو.
  • د نورو لپاره: یو خصوصي (PUA) کوډ هرې بڼې ته — همغه کوډونه چې
    `third_party/pdf/lib/src/pdf/font/arabic.dart` کاروي.

ګلیفونه نه بدلېږي؛ یوازې cmap ته نوي داخلې ورزیاتېږي. نو د پردې
فونټونه (Flutter) لاسته نه وړل کېږي — دا جلا فایلونه یوازې د PDF دي.

کارونه:  python3 tool/make_pdf_fonts.py
"""
from fontTools.ttLib import TTFont

PUA_BASE = 0xF500

# توری → (ډول، د PUA پیل). ډول: D = دواړو خواوو ته نښلي، R = یوازې ښي ته.
LETTERS = [
    (0x067C, 'D'),  # ټ
    (0x0681, 'D'),  # ځ
    (0x0685, 'D'),  # څ
    (0x069A, 'D'),  # ښ
    (0x06AB, 'D'),  # ګ
    (0x06BC, 'D'),  # ڼ
    (0x0689, 'R'),  # ډ
    (0x0693, 'R'),  # ړ
    (0x0696, 'R'),  # ږ
    (0x06CD, 'R'),  # ۍ
]


def pua_table():
    """توری → {fina, init, medi} → PUA کوډ. هر توری درې ځایه نیسي."""
    out = {}
    for i, (cp, kind) in enumerate(LETTERS):
        base = PUA_BASE + i * 3
        out[cp] = {'fina': base, 'init': base + 1, 'medi': base + 2}
        if kind == 'R':
            out[cp] = {'fina': base}
    return out


def single_subst(font, tag):
    """د یوې ځانګړتیا (init/medi/fina) ګلیف → ګلیف نقشه."""
    gsub = font['GSUB'].table
    mapping = {}
    for fr in gsub.FeatureList.FeatureRecord:
        if fr.FeatureTag != tag:
            continue
        for li in fr.Feature.LookupListIndex:
            lookup = gsub.LookupList.Lookup[li]
            for st in lookup.SubTable:
                if lookup.LookupType == 7:  # Extension
                    st = st.ExtSubTable
                if hasattr(st, 'mapping'):
                    for k, v in st.mapping.items():
                        mapping.setdefault(k, v)
    return mapping


def build(src, dst):
    font = TTFont(src)
    cmap = font.getBestCmap()
    forms = {t: single_subst(font, t) for t in ('init', 'medi', 'fina')}
    added = {}

    def glyph(cp, tag):
        name = cmap.get(cp)
        if name is None:
            raise SystemExit(f'{src}: د {hex(cp)} ګلیف نشته')
        g = forms[tag].get(name)
        if g is None:
            raise SystemExit(f'{src}: د {hex(cp)} {tag} بڼه نشته')
        return g

    # ې — رسمي Presentation Forms
    added[0xFBE4] = cmap[0x06D0]
    added[0xFBE5] = glyph(0x06D0, 'fina')
    added[0xFBE6] = glyph(0x06D0, 'init')
    added[0xFBE7] = glyph(0x06D0, 'medi')

    for cp, slots in pua_table().items():
        for tag, code in slots.items():
            added[code] = glyph(cp, tag)

    for table in font['cmap'].tables:
        if table.isUnicode() and table.format in (4, 12):
            for code, name in added.items():
                table.cmap[code] = name
    font['name'].setName('Vazirmatn PDF', 1, 3, 1, 0x409)
    font.save(dst)
    print(f'{dst}: {len(added)} نوې داخلې')


if __name__ == '__main__':
    import os
    here = os.path.dirname(os.path.abspath(__file__))
    fonts = os.path.join(here, '..', 'assets', 'fonts')
    for w in ('Regular', 'Bold'):
        build(
            os.path.join(fonts, f'Vazirmatn-{w}.ttf'),
            os.path.join(fonts, f'Vazirmatn-Pdf-{w}.ttf'),
        )
    for cp, slots in pua_table().items():
        print(hex(cp), {k: hex(v) for k, v in slots.items()})

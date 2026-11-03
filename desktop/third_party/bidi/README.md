# bidi 2.0.13 — School Manager patch

Vendored copy of `bidi` 2.0.13 (MIT, see LICENSE). One change, in
`lib/src/shaping_resolver.dart`: Pashto letters ټ ځ څ ښ ګ ڼ ډ ړ ږ ۍ get
initial/medial/final forms (Private Use code points served by
`assets/fonts/Vazirmatn-Pdf-*.ttf`, built by `tool/make_pdf_fonts.py`).
Without it every PDF printed these letters in their isolated shape.

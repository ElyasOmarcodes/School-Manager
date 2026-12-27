# payv 0.1.2 — vendored copy

Pure-Dart OpenType shaping (GSUB/GPOS) and bidi, Apache-2.0 © Armanic Studio
(<https://github.com/armanicdev/payv-dart>, see LICENSE). `third_party/pdf`
uses its shaper; its own PDF writer is not used.

**One change** (`lib/src/shaping/normalize.dart`): shadda is ordered before the
vowel marks, as in HarfBuzz. Without it «مُحَمَّد» had the fatha under the
shadda in fonts that build marks separately (Noto Naskh Arabic).

`test/pdf_pashto_test.dart` compares the result with HarfBuzz glyph by glyph.

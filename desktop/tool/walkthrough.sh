#!/usr/bin/env bash
# د ټول پروګرام ریښتینی ازموینه: یو ځل build، بیا شپږ برخې یوځای —
# هره یوه خپل سکرین، خپل ډیټابیس او خپل تنظیمات لري (e = لومړی پیل، f = والدین او موبایل).
#   bash tool/walkthrough.sh OUT [a b c d e f]     NO_BUILD=1 = بیا build مه کوه
set -u
cd "$(dirname "$0")/.."
OUT=$(realpath -m "${1:?د وتلو فولډر ورکړئ}"); shift
PARTS=("$@"); [ $# -eq 0 ] && PARTS=(a b c d e f)
DB=$PWD/build/demo/school.db
[ -f "$DB" ] || flutter test tool/make_demo_db.dart
if [ -z "${NO_BUILD:-}" ]; then
  flutter build linux --debug -t integration_test/walkthrough_test.dart || exit 1
fi
BIN=$(find build/linux/*/debug/bundle -maxdepth 1 -type f -executable | head -1)
run() {
  local p=$1 d=$OUT/$1; rm -rf "$d"; mkdir -p "$d/home"
  HOME=$d/home XDG_DATA_HOME=$d/home/data XDG_CONFIG_HOME=$d/home/config \
    XDG_CACHE_HOME=$d/home/cache E2E_DB=$DB E2E_OUT=$d E2E_PART=$p E2E_EXIT=1 \
    timeout "${LIMIT:-900}" xvfb-run -a -s "-screen 0 1440x900x24" "$BIN" \
    > "$d/log.txt" 2>&1
}
for p in "${PARTS[@]}"; do [ "$p" = f ] || run "$p" & done
wait
# f وروسته، یوازې: هغه هم د ښوونځي سرور چالانوي، او دروازه (8787) یوه ده.
for p in "${PARTS[@]}"; do [ "$p" != f ] || run f; done
python3 - "$OUT" "${PARTS[@]}" <<'PY'
import json, os, sys
out, parts = sys.argv[1], sys.argv[2:]
ok = bad = 0
for p in parts:
    f = f'{out}/{p}/report.json'
    if not os.path.exists(f):
        print(f'❌ {p}: راپور نشته — {out}/{p}/log.txt'); bad += 1; continue
    for r in json.load(open(f)):
        if r['ok']: ok += 1
        else:
            bad += 1
            notes = [n for n in r['notes'] if not n.startswith('✓')]
            print(f"❌ {p} | {r['area']} — {r['name']}\n     " + '\n     '.join(notes) + f"\n     {r['shot']}")
print(f'✅ {ok}   ❌ {bad}')
sys.exit(1 if bad else 0)
PY

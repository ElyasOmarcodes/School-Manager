# زما ښوونځی — د کور او مدیر اپ (اندروید)

یو اپ، دوه کسان: **مور او پلار** (حاضري، نمرې، مهالویش، فیس، حفظ، د رخصتۍ
غوښتنه، پیغامونه) او **مدیر** (د نن حال، غیرحاضر، د رخصتیو پرېکړه، اعلان، لټون).

- کارن یو ځل د ښوونځي پاڼه سکین کوي یا لینک پرانیزي؛ بیا هېڅ نښلول نه غواړي.
- په ښوونځي کې نېغ له کمپیوټر سره، له کوره د انټرنټ «پوست‌بکس» له لارې.
- هر څه د ښوونځي او کور ترمنځ تړلي دي؛ پوست‌بکس يې نه شي لوستلی.

څنګه کار کوي او څنګه يې چالان کړئ: [`docs/MOBILE-CLOUD.md`](../docs/MOBILE-CLOUD.md).

| پوښۍ | څه دي |
|---|---|
| `lib/core/engine.dart` | تړاوونه، تازه کول، غوښتنې (له `packages/school_link` سره) |
| `lib/core/notices.dart`، `alerts.dart` | څه خبرتیا جوړوي؛ څنګه ښودل کېږي، په شا کې هم |
| `lib/core/words.dart` | هر متن په څلورو ژبو |
| `lib/parent`، `lib/boss` | د کور او مدیر پاڼې |

```bash
flutter pub get && flutter analyze
flutter test                                        # ټولې ازموینې
flutter test test/screens_test.dart --update-goldens   # د هرې پاڼې عکس
flutter build apk --release --target-platform android-arm,android-arm64
```

د ازموینو معلومات (`test/fixtures/school.json`) د ډیسکټاپ له ریښتینو پاکټونو
جوړېږي: `cd ../desktop && flutter test tool/make_demo_db.dart && flutter test
tool/make_phone_fixture.dart`.

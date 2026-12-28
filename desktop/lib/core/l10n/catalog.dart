import 'catalog/academic.dart';
import 'catalog/attendance.dart';
import 'catalog/cards.dart';
import 'catalog/common.dart';
import 'catalog/data.dart';
import 'catalog/exams.dart';
import 'catalog/link.dart';
import 'catalog/messages.dart';
import 'catalog/money.dart';
import 'catalog/names.dart';
import 'catalog/people.dart';
import 'catalog/reports.dart';
import 'catalog/services.dart';
import 'catalog/settings.dart';
import 'catalog/setup.dart';
import 'catalog/shell.dart';
import 'catalog/timetable.dart';
import 'catalog/welcome.dart';
import 'catalog/windows.dart';

/// ټولې ژباړې: پښتو متن ← (دري، انګلیسي، عربي).
///
/// د برخو له مخې په `catalog/` کې وېشل شوې دي. یوه کیلي دوه ځله لیکل
/// د جوړولو تېروتنه ده (const) — نو هېڅ متن دوه ژباړې نه لري.
const catalog = <String, (String, String, String)>{
  ...academicCatalog,
  ...attendanceCatalog,
  ...cardsCatalog,
  ...commonCatalog,
  ...dataCatalog,
  ...examsCatalog,
  ...linkCatalog,
  ...messagesCatalog,
  ...moneyCatalog,
  ...namesCatalog,
  ...peopleCatalog,
  ...reportsCatalog,
  ...servicesCatalog,
  ...settingsCatalog,
  ...setupCatalog,
  ...welcomeCatalog,
  ...windowsCatalog,
  ...shellCatalog,
  ...timetableCatalog,
};

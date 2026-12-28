import '../../data/db/database.dart';
import '../../core/l10n/tr.dart';

/// **د پروګرام اختیاري برخې.**
///
/// هر ښوونځی لیلیه نه لري، هره مدرسه معاش نه ورکوي. یو کوچنی مکتب
/// چې پنځه‌ویشت برخې ویني، ورک شي؛ نو مدیر د نه‌کارېدونکو برخو
/// ښودل بندوي — **ډیټا نه ړنګېږي**، یوازې له منو پټېږي.
class AppModule {
  final String key;
  final String label;
  final String hint;
  const AppModule(this.key, this.label, this.hint);
}

List<AppModule> get optionalModules => [
  AppModule('hifz', tr('حفظ'), tr('د قرآن کریم ورځنی سبق، سبقي او منزل')),
  AppModule(
    'behaviour',
    tr('سلوک او یادښتونه'),
    tr('ستاینې، سرغړونې، طبي یادښتونه'),
  ),
  AppModule(
    'certificates',
    tr('اسناد'),
    tr('تصدیق‌پاڼه، سه‌پارچه، د فراغت سند'),
  ),
  AppModule('leave', tr('اجازت نامې'), tr('د رخصتۍ غوښتنې او منل')),
  AppModule(
    'substitutes',
    tr('عوضي استاد'),
    tr('د غیرحاضر استاد پر ځای بل ټاکل'),
  ),
  AppModule('papers', tr('سوالیه پاڼې'), tr('د ازموینې د پاڼو جوړول او چاپ')),
  AppModule(
    'id_cards',
    tr('آی‌ډي کارتونه'),
    tr('د شاګردانو او استادانو کارتونه'),
  ),
  AppModule(
    'messages',
    tr('پیغامونه'),
    tr('د غیرحاضرانو کورنیو ته خبر، د موبایل اپ له لارې'),
  ),
  AppModule('fees', tr('فیس'), tr('د شاګردانو بلونه او تادیې')),
  AppModule('payroll', tr('معاشات'), tr('د استادانو او کارمندانو معاش')),
  AppModule('cash', tr('صندوق'), tr('عواید، لګښتونه او مرستې')),
  AppModule('library', tr('کتابتون'), tr('کتابونه او امانتونه')),
  AppModule('hostel', tr('لیلیه'), tr('خونې، بسترونه او اوسېدونکي')),
  AppModule('inventory', tr('ګدام'), tr('د ادارې شیان او شمېر يې')),
];

/// بندې برخې. که مدیر لا هېڅ نه وي ټاکلي (`null`)، د ادارې د ډول
/// تلواله کارېږي: عادي ښوونځی «حفظ» نه ویني.
Set<String> disabledModulesOf(School? school) {
  final raw = school?.disabledModules;
  if (raw != null) {
    return {
      for (final x in raw.split(','))
        if (x.trim().isNotEmpty) x.trim(),
    };
  }
  return school?.kind == 'school' ? const {'hifz'} : const {};
}

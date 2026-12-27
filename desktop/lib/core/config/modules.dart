import '../../data/db/database.dart';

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

const List<AppModule> optionalModules = [
  AppModule('hifz', 'حفظ', 'د قرآن کریم ورځنی سبق، سبقي او منزل'),
  AppModule('behaviour', 'سلوک او یادښتونه', 'ستاینې، سرغړونې، طبي یادښتونه'),
  AppModule('certificates', 'اسناد', 'تصدیق‌پاڼه، سه‌پارچه، د فراغت سند'),
  AppModule('leave', 'اجازت نامې', 'د رخصتۍ غوښتنې او منل'),
  AppModule('substitutes', 'عوضي استاد', 'د غیرحاضر استاد پر ځای بل ټاکل'),
  AppModule('papers', 'سوالیه پاڼې', 'د ازموینې د پاڼو جوړول او چاپ'),
  AppModule('id_cards', 'آی‌ډي کارتونه', 'د شاګردانو او استادانو کارتونه'),
  AppModule('messages', 'پیغامونه', 'د غیرحاضرانو کورنیو ته خبر، د موبایل اپ له لارې'),
  AppModule('fees', 'فیس', 'د شاګردانو بلونه او تادیې'),
  AppModule('payroll', 'معاشات', 'د استادانو او کارمندانو معاش'),
  AppModule('cash', 'صندوق', 'عواید، لګښتونه او مرستې'),
  AppModule('library', 'کتابتون', 'کتابونه او امانتونه'),
  AppModule('hostel', 'لیلیه', 'خونې، بسترونه او اوسېدونکي'),
  AppModule('inventory', 'ګدام', 'د ادارې شیان او شمېر يې'),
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

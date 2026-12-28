/// د افغانستان ولایتونه او ولسوالۍ.
///
/// **دا ولې د پروګرام دننه دي، نه له انټرنټه؟** ځکه چې د ښوونځي
/// کمپیوټر ډېر ځله انټرنټ نه لري. د سکونت ثبت هره ورځ کارېږي — نو
/// باید پرته له انټرنټه کار وکړي.
///
/// ۳۴ ولایتونه او د هر یوه ولسوالۍ، له انګلیسي املا سره. د ښارونو
/// ناحیې دلته نه دي — هغه د «کلی / ناحیه» په خانه کې لیکل کېږي.
///
/// **که یوه ولسوالۍ ورکه وي؟** د سکونت خانه ازاد متن هم مني — نو
/// یوه نه‌موجوده ولسوالۍ د ثبت مخه نه نیسي.
library;

import '../l10n/script.dart';
import '../l10n/strings.dart';
import '../l10n/tr.dart';

/// یو ولایت له خپلو ولسوالیو سره.
class Province {
  final String name;

  /// انګلیسي املا — د انګلیسي ژبې پردې لپاره.
  final String en;

  /// عربي املا — د ولایتونو مشهور عربي نومونه («هراة»، «قندوز»).
  final String ar;

  /// ولسوالۍ: (نوم، انګلیسي املا).
  final List<(String, String)> places;
  const Province(this.name, this.en, this.ar, this.places);

  List<String> get districts => [for (final p in places) p.$1];
}

const List<Province> afghanistanProvinces = [
  Province('اورزگان', 'Uruzgan', 'أروزغان', [
    ('ترینکوت', 'Tarinkot'),
    ('چوره', 'Chora'),
    ('چنارتو', 'Chinarto'),
    ('خاص ارزگان', 'Khas Uruzgan'),
    ('دهراوود', 'Dihrawud'),
    ('شهید حساس', 'Shahidi Hassas'),
    ('گیزاب', 'Gizab'),
  ]),
  Province('بادغیس', 'Badghis', 'بادغيس', [
    ('آب کمری', 'Ab Kamari'),
    ('بالا مرغاب', 'Bala Murghab'),
    ('جوند', 'Jawand'),
    ('غورماچ', 'Ghormach'),
    ('قادس', 'Qadis'),
    ('قلعه نو', 'Qala-e Naw'),
    ('مقر', 'Muqur'),
  ]),
  Province('بامیان', 'Bamyan', 'باميان', [
    ('بامیان', 'Bamyan'),
    ('پنجاب', 'Panjab'),
    ('سیغان', 'Sayghan'),
    ('شیبر', 'Shibar'),
    ('کهمرد', 'Kahmard'),
    ('ورس', 'Waras'),
    ('یکاولنگ', 'Yakawlang'),
  ]),
  Province('بدخشان', 'Badakhshan', 'بدخشان', [
    ('ارغنج‌خواه', 'Arghanj Khwa'),
    ('ارگو', 'Argo'),
    ('اشکاشم', 'Ishkashim'),
    ('بهارک', 'Baharak'),
    ('تگاب', 'Tagab'),
    ('تیشکان', 'Tishkan'),
    ('جرم', 'Jurm'),
    ('خاش', 'Khash'),
    ('خواهان', 'Khwahan'),
    ('درایم', 'Darayim'),
    ('درواز', 'Darwaz'),
    ('درواز بالا', 'Upper Darwaz'),
    ('راغستان', 'Raghistan'),
    ('زیباک', 'Zebak'),
    ('شغنان', 'Shighnan'),
    ('شکی', 'Shaki'),
    ('شهدا', 'Shuhada'),
    ('شهر بزرگ', 'Shahri Buzurg'),
    ('فیض آباد', 'Fayzabad'),
    ('کران و منجان', 'Kuran wa Munjan'),
    ('کشم', 'Kishim'),
    ('کوف آب', 'Kuf Ab'),
    ('کوهستان', 'Kohistan'),
    ('نسی', 'Nusay'),
    ('واخان', 'Wakhan'),
    ('وردوج', 'Warduj'),
    ('یاوان', 'Yawan'),
    ('یفتل سفلی', 'Yaftali Sufla'),
    ('یمگان', 'Yamgan'),
  ]),
  Province('بغلان', 'Baghlan', 'بغلان', [
    ('اندراب', 'Andarab'),
    ('برکه', 'Burka'),
    ('بغلان جدید', 'Baghlan-e Jadid'),
    ('پل حصار', 'Pul-e Hisar'),
    ('پلخمری', 'Pul-e Khumri'),
    ('تاله و برفک', 'Tala wa Barfak'),
    ('جلگه', 'Jilga'),
    ('خنجان', 'Khinjan'),
    ('خواجه هجران', 'Khwaja Hijran'),
    ('خوست و فرنگ', 'Khost wa Fereng'),
    ('ده صلاح', 'Dih Salah'),
    ('دهنه غوری', 'Dahana-e Ghori'),
    ('دوشی', 'Dushi'),
    ('فرنگ و غارو', 'Fereng wa Gharu'),
    ('گذرگاه نور', 'Guzargah-e Nur'),
    ('نهرین', 'Nahrin'),
  ]),
  Province('بلخ', 'Balkh', 'بلخ', [
    ('البرز', 'Alburz'),
    ('بلخ', 'Balkh'),
    ('چارکنت', 'Charkint'),
    ('چاربولک', 'Charbolak'),
    ('چمتال', 'Chimtal'),
    ('خلم', 'Khulm'),
    ('دهدادی', 'Dihdadi'),
    ('دولت آباد', 'Dawlatabad'),
    ('زاری', 'Zari'),
    ('شورتپه', 'Shortepa'),
    ('شولگره', 'Sholgara'),
    ('کشنده', 'Kishindih'),
    ('کلدار', 'Kaldar'),
    ('مارمل', 'Marmul'),
    ('مزار شریف', 'Mazar-e Sharif'),
    ('نهر شاهی', 'Nahr-e Shahi'),
  ]),
  Province('تخار', 'Takhar', 'تخار', [
    ('اشکمش', 'Ishkamish'),
    ('بنگی', 'Bangi'),
    ('بهارک', 'Baharak'),
    ('تالقان', 'Taloqan'),
    ('چال', 'Chal'),
    ('چاه آب', 'Chah Ab'),
    ('خواجه بهاءالدین', 'Khwaja Bahauddin'),
    ('خواجه غار', 'Khwaja Ghar'),
    ('درقد', 'Darqad'),
    ('دشت قلعه', 'Dasht-e Qala'),
    ('رستاق', 'Rustaq'),
    ('فرخار', 'Farkhar'),
    ('کلفگان', 'Kalafgan'),
    ('نمک آب', 'Namak Ab'),
    ('هزار سموچ', 'Hazar Sumuch'),
    ('ورسج', 'Warsaj'),
    ('ینگی قلعه', 'Yangi Qala'),
  ]),
  Province('جوزجان', 'Jowzjan', 'جوزجان', [
    ('آقچه', 'Aqcha'),
    ('خانقاه', 'Khanaqa'),
    ('خماب', 'Khamyab'),
    ('خواجه دو کوه', 'Khwaja Du Koh'),
    ('درزاب', 'Darzab'),
    ('شبرغان', 'Sheberghan'),
    ('فیض آباد', 'Fayzabad'),
    ('قرقین', 'Qarqin'),
    ('قوش تپه', 'Qush Tepa'),
    ('مردیان', 'Mardyan'),
    ('منگجیک', 'Mingajik'),
  ]),
  Province('خوست', 'Khost', 'خوست', [
    ('باک', 'Bak'),
    ('تنی', 'Tanai'),
    ('تیره زیو', 'Terezayi'),
    ('جاجی میدان', 'Jaji Maidan'),
    ('خوست', 'Khost'),
    ('سپیره', 'Spera'),
    ('شمل', 'Shamal'),
    ('صبری', 'Sabari'),
    ('قلندر', 'Qalandar'),
    ('گربز', 'Gurbuz'),
    ('لکن', 'Lakan'),
    ('مندوزی', 'Mandozayi'),
    ('موسی خیل', 'Musa Khel'),
    ('نادرشاه کوت', 'Nadir Shah Kot'),
  ]),
  Province('دایکندی', 'Daykundi', 'دايكندي', [
    ('اشترلی', 'Ishtarlay'),
    ('خدیر', 'Khadir'),
    ('سنگ تخت و بندر', 'Sang-e Takht wa Bandar'),
    ('شهرستان', 'Shahristan'),
    ('کجران', 'Kajran'),
    ('کیتی', 'Kiti'),
    ('گیزاب', 'Gizab'),
    ('میرامور', 'Miramor'),
    ('نیلی', 'Nili'),
  ]),
  Province('زابل', 'Zabul', 'زابل', [
    ('اتغر', 'Atghar'),
    ('ارغنداب', 'Arghandab'),
    ('ترنک او جلدک', 'Tarnak wa Jaldak'),
    ('دای چوپان', 'Daychopan'),
    ('سیوری', 'Suri'),
    ('شاه جوی', 'Shah Joy'),
    ('شملزی', 'Shamulzayi'),
    ('شینکی', 'Shinkay'),
    ('قلات', 'Qalat'),
    ('کاکړ', 'Kakar'),
    ('میزان', 'Mizan'),
    ('نوبهار', 'Naw Bahar'),
  ]),
  Province('سر پل', 'Sar-e Pol', 'سربل', [
    ('بلخاب', 'Balkhab'),
    ('سانچارک', 'Sancharak'),
    ('سرپل', 'Sar-e Pol'),
    ('سوزمه قلعه', 'Sozma Qala'),
    ('صیاد', 'Sayyad'),
    ('کوهستانات', 'Kohistanat'),
    ('گوسفندی', 'Gosfandi'),
  ]),
  Province('سمنگان', 'Samangan', 'سمنغان', [
    ('ایبک', 'Aybak'),
    ('حضرت سلطان', 'Hazrat-e Sultan'),
    ('خرم و سارباغ', 'Khuram wa Sarbagh'),
    ('دره صوف بالا', 'Dara-e Suf-e Bala'),
    ('دره صوف پایان', 'Dara-e Suf-e Payin'),
    ('روی دوآب', 'Ruy-e Du Ab'),
    ('فیروز نخچیر', 'Feroz Nakhchir'),
  ]),
  Province('غزنی', 'Ghazni', 'غزنة', [
    ('آب بند', 'Ab Band'),
    ('اجرستان', 'Ajristan'),
    ('اندر', 'Andar'),
    ('جاغوری', 'Jaghori'),
    ('جغتو', 'Jaghatu'),
    ('خواجه عمری', 'Khwaja Umari'),
    ('خوگیانی', 'Khogyani'),
    ('ده یک', 'Dih Yak'),
    ('راشیدان', 'Rashidan'),
    ('زنه خان', 'Zana Khan'),
    ('غزنی', 'Ghazni'),
    ('قره باغ', 'Qarabagh'),
    ('گیرو', 'Giro'),
    ('گیلان', 'Gelan'),
    ('مالستان', 'Malistan'),
    ('مقر', 'Muqur'),
    ('ناور', 'Nawur'),
    ('ناوه', 'Nawa'),
    ('واغظ', 'Waghaz'),
    ('ولی محمد شهید', 'Wali Muhammad Shahid'),
  ]),
  Province('غور', 'Ghor', 'غور', [
    ('پسابند', 'Pasaband'),
    ('تایواره', 'Taywara'),
    ('تولک', 'Tulak'),
    ('چارسده', 'Charsada'),
    ('دولت یار', 'Dawlatyar'),
    ('دولینه', 'Du Layna'),
    ('ساغر', 'Saghar'),
    ('شهرک', 'Shahrak'),
    ('فیروزکوه', 'Firozkoh'),
    ('لعل و سرجنگل', 'Lal wa Sarjangal'),
    ('مرغاب', 'Murghab'),
  ]),
  Province('فاریاب', 'Faryab', 'فارياب', [
    ('المار', 'Almar'),
    ('اندخوی', 'Andkhoy'),
    ('بلچراغ', 'Bilchiragh'),
    ('پشتون کوت', 'Pashtun Kot'),
    ('خان چارباغ', 'Khan-e Charbagh'),
    ('خواجه سبزپوش', 'Khwaja Sabz Posh'),
    ('دولت آباد', 'Dawlatabad'),
    ('شیرین تگاب', 'Shirin Tagab'),
    ('قرغان', 'Qurghan'),
    ('قرمقول', 'Qaramqol'),
    ('قیصار', 'Qaysar'),
    ('کوهستان', 'Kohistan'),
    ('گرزیوان', 'Gurziwan'),
    ('میمنه', 'Maymana'),
  ]),
  Province('فراه', 'Farah', 'فراه', [
    ('انار دره', 'Anar Dara'),
    ('بالا بلوک', 'Bala Buluk'),
    ('بکوا', 'Bakwa'),
    ('پرچمن', 'Purchaman'),
    ('پشت رود', 'Pusht-e Rod'),
    ('پشت کوه', 'Pusht-e Koh'),
    ('خاک سفید', 'Khak-e Safed'),
    ('شیب کوه', 'Shib Koh'),
    ('فراه', 'Farah'),
    ('قلعه کاه', 'Qala-e Kah'),
    ('گلستان', 'Gulistan'),
    ('لاش و جوین', 'Lash wa Juwayn'),
  ]),
  Province('قندهار', 'Kandahar', 'قندهار', [
    ('ارغستان', 'Arghistan'),
    ('ارغنداب', 'Arghandab'),
    ('پنجوایی', 'Panjwayi'),
    ('خاکریز', 'Khakrez'),
    ('دامان', 'Daman'),
    ('دند', 'Dand'),
    ('ریگ', 'Reg'),
    ('ژړی', 'Zhari'),
    ('سپین بولدک', 'Spin Boldak'),
    ('شاه ولی کوت', 'Shah Wali Kot'),
    ('شورابک', 'Shorabak'),
    ('غورک', 'Ghorak'),
    ('قندهار', 'Kandahar'),
    ('معروف', 'Maruf'),
    ('میانشین', 'Miyanishin'),
    ('میوند', 'Maywand'),
    ('نیش', 'Nesh'),
    ('تخته پل', 'Takhta Pul'),
  ]),
  Province('لغمان', 'Laghman', 'لغمان', [
    ('الیشنگ', 'Alishing'),
    ('الینگار', 'Alingar'),
    ('بادپښ', 'Badpakh'),
    ('دولت شاه', 'Dawlat Shah'),
    ('قرغه یی', 'Qarghayi'),
    ('مهترلام', 'Mihtarlam'),
  ]),
  Province('لوگر', 'Logar', 'لوغر', [
    ('ازره', 'Azra'),
    ('برکی برک', 'Baraki Barak'),
    ('پل علم', 'Pul-e Alam'),
    ('چرخ', 'Charkh'),
    ('خروار', 'Kharwar'),
    ('خوشی', 'Khoshi'),
    ('محمدآغه', 'Mohammad Agha'),
  ]),
  Province('میدان وردگ', 'Maidan Wardak', 'ميدان وردك', [
    ('جغتو', 'Jaghatu'),
    ('جلریز', 'Jalrez'),
    ('چک وردگ', 'Chak-e Wardak'),
    ('حصه اول بهسود', 'Hisa-e Awal-e Bihsud'),
    ('دایمیرداد', 'Day Mirdad'),
    ('سید آباد', 'Sayed Abad'),
    ('مرکز بهسود', 'Markaz-e Bihsud'),
    ('میدان شهر', 'Maidan Shahr'),
    ('نرخ', 'Nirkh'),
  ]),
  Province('ننگرهار', 'Nangarhar', 'ننغرهار', [
    ('اچین', 'Achin'),
    ('بتی کوت', 'Bati Kot'),
    ('بهسود', 'Bihsud'),
    ('پچیر او آگام', 'Pachir wa Agam'),
    ('جلال آباد', 'Jalalabad'),
    ('چپرهار', 'Chaparhar'),
    ('حصارک', 'Hisarak'),
    ('خوگیانی', 'Khogyani'),
    ('دره نور', 'Dara-e Nur'),
    ('ده بالا', 'Dih Bala'),
    ('دور بابا', 'Dur Baba'),
    ('رودات', 'Rodat'),
    ('سپین غر', 'Spin Ghar'),
    ('سرخ رود', 'Surkh Rod'),
    ('شیرزاد', 'Sherzad'),
    ('شینوار', 'Shinwar'),
    ('غنی خیل', 'Ghani Khel'),
    ('کامه', 'Kama'),
    ('کوټ', 'Kot'),
    ('کوز کنړ', 'Kuz Kunar'),
    ('گوشته', 'Goshta'),
    ('لعل پور', 'Lal Pur'),
    ('مهمند دره', 'Muhmand Dara'),
    ('نازیان', 'Nazyan'),
  ]),
  Province('نورستان', 'Nuristan', 'نورستان', [
    ('برگ متال', 'Bargi Matal'),
    ('پارون', 'Parun'),
    ('دوآب', 'Du Ab'),
    ('کامدیش', 'Kamdesh'),
    ('مندول', 'Mandol'),
    ('نورگرام', 'Nurgram'),
    ('واما', 'Wama'),
    ('وایگل', 'Waygal'),
  ]),
  Province('نیمروز', 'Nimruz', 'نيمروز', [
    ('چخانسور', 'Chakhansur'),
    ('چهار برجک', 'Chahar Burjak'),
    ('خاشرود', 'Khash Rod'),
    ('دلارام', 'Delaram'),
    ('زرنج', 'Zaranj'),
    ('کنگ', 'Kang'),
  ]),
  Province('هرات', 'Herat', 'هراة', [
    ('ادرسکن', 'Adraskan'),
    ('انجیل', 'Injil'),
    ('اوبه', 'Obe'),
    ('پشتون زرغون', 'Pashtun Zarghun'),
    ('چشت شریف', 'Chisht-e Sharif'),
    ('زنده جان', 'Zinda Jan'),
    ('شیندند', 'Shindand'),
    ('غوریان', 'Ghoryan'),
    ('فارسی', 'Farsi'),
    ('کرخ', 'Karukh'),
    ('کشک', 'Kushk'),
    ('کشک کهنه', 'Kushk-e Kuhna'),
    ('کوهسان', 'Kohsan'),
    ('گذره', 'Guzara'),
    ('گلران', 'Gulran'),
    ('هرات', 'Herat'),
  ]),
  Province('هلمند', 'Helmand', 'هلمند', [
    ('باغران', 'Baghran'),
    ('خان نشین', 'Khanashin'),
    ('دیشو', 'Dishu'),
    ('سنگین', 'Sangin'),
    ('گرشک', 'Gereshk'),
    ('گرمسیر', 'Garmser'),
    ('کجکی', 'Kajaki'),
    ('لشکرگاه', 'Lashkar Gah'),
    ('مارجه', 'Marja'),
    ('موسی قلعه', 'Musa Qala'),
    ('ناوه بارکزی', 'Nawa-e Barakzayi'),
    ('نادعلی', 'Nad Ali'),
    ('نوزاد', 'Nawzad'),
    ('واشیر', 'Washir'),
  ]),
  Province('پروان', 'Parwan', 'بروان', [
    ('بگرام', 'Bagram'),
    ('جبل السراج', 'Jabal us Siraj'),
    ('چاریکار', 'Charikar'),
    ('سالنگ', 'Salang'),
    ('سرخ پارسا', 'Surkhi Parsa'),
    ('سید خیل', 'Sayed Khel'),
    ('سیاه‌گرد غوربند', 'Siyagird Ghorband'),
    ('شیخ علی', 'Shekh Ali'),
    ('شینواری', 'Shinwari'),
    ('کوه صافی', 'Koh-e Safi'),
  ]),
  Province('پنجشیر', 'Panjshir', 'بنجشير', [
    ('آبشار', 'Abshar'),
    ('انابه', 'Anaba'),
    ('بازارک', 'Bazarak'),
    ('پریان', 'Paryan'),
    ('خنج', 'Khenj'),
    ('دره', 'Dara'),
    ('رخه', 'Rukha'),
    ('شتل', 'Shutul'),
  ]),
  Province('پکتیا', 'Paktia', 'باكتيا', [
    ('احمد آباد', 'Ahmadabad'),
    ('ارمه', 'Arma'),
    ('جاجی', 'Jaji'),
    ('جانی خیل', 'Jani Khel'),
    ('څمکنی', 'Tsamkani'),
    ('ډنډ او پټان', 'Dand wa Patan'),
    ('روحاني بابا', 'Rohani Baba'),
    ('زرمت', 'Zurmat'),
    ('زدران وزه', 'Wuza Zadran'),
    ('سید کرم', 'Sayed Karam'),
    ('شواک', 'Shwak'),
    ('گردیز', 'Gardez'),
    ('گرده څیړی', 'Gerda Tseray'),
    ('لژه احمد خیل', 'Laja Ahmad Khel'),
    ('لجه منگل', 'Laja Mangal'),
    ('میرزکه', 'Mirzaka'),
  ]),
  Province('پکتیکا', 'Paktika', 'باكتيكا', [
    ('ارگون', 'Urgun'),
    ('اومنه', 'Omna'),
    ('برمل', 'Barmal'),
    ('تروو', 'Turwo'),
    ('جانی خیل', 'Jani Khel'),
    ('دیله', 'Dila'),
    ('زرغون شهر', 'Zarghun Shahr'),
    ('زیړوک', 'Ziruk'),
    ('سرحوضه', 'Sar Hawza'),
    ('سروبی', 'Sarobi'),
    ('شرنه', 'Sharana'),
    ('گومل', 'Gomal'),
    ('گیان', 'Gayan'),
    ('مټا خان', 'Mata Khan'),
    ('نکه', 'Nika'),
    ('وازه خوا', 'Wazakhwa'),
    ('ور ممی', 'Wor Mamay'),
    ('یحیی خیل', 'Yahya Khel'),
    ('یوسف خیل', 'Yosuf Khel'),
  ]),
  Province('کابل', 'Kabul', 'كابل', [
    ('استالف', 'Istalif'),
    ('بگرامی', 'Bagrami'),
    ('پغمان', 'Paghman'),
    ('چهار آسیاب', 'Chahar Asyab'),
    ('خاک جبار', 'Khak-e Jabbar'),
    ('ده سبز', 'Dih Sabz'),
    ('سروبی', 'Surobi'),
    ('شکر دره', 'Shakar Dara'),
    ('فرزه', 'Farza'),
    ('قره باغ', 'Qarabagh'),
    ('کابل', 'Kabul'),
    ('کلکان', 'Kalakan'),
    ('گلدره', 'Guldara'),
    ('موسهی', 'Musahi'),
    ('میر بچه کوت', 'Mir Bacha Kot'),
  ]),
  Province('کاپیسا', 'Kapisa', 'كابيسا', [
    ('اله سای', 'Alasay'),
    ('تگاب', 'Tagab'),
    ('حصه اول کوهستان', 'Hisa-e Awal-e Kohistan'),
    ('حصه دوم کوهستان', 'Hisa-e Duwum-e Kohistan'),
    ('کوه بند', 'Koh Band'),
    ('محمود راقی', 'Mahmud-e Raqi'),
    ('نجراب', 'Nijrab'),
  ]),
  Province('کندز', 'Kunduz', 'قندوز', [
    ('آقتاش', 'Aqtash'),
    ('ارچی', 'Archi'),
    ('امام صاحب', 'Imam Sahib'),
    ('چهار دره', 'Chahar Dara'),
    ('خان آباد', 'Khanabad'),
    ('علی آباد', 'Aliabad'),
    ('قلعه زال', 'Qala-e Zal'),
    ('کندز', 'Kunduz'),
    ('گل تپه', 'Gul Tepa'),
    ('گورتپه', 'Gor Tepa'),
  ]),
  Province('کنر', 'Kunar', 'كونر', [
    ('اسعد آباد', 'Asadabad'),
    ('بر کنر', 'Bar Kunar'),
    ('چپه دره', 'Chapa Dara'),
    ('چوکی', 'Chawkay'),
    ('خاص کنر', 'Khas Kunar'),
    ('دانگام', 'Dangam'),
    ('دره پیچ', 'Dara-e Pech'),
    ('سرکانی', 'Sarkani'),
    ('شیگل', 'Shigal'),
    ('غازی آباد', 'Ghaziabad'),
    ('مروره', 'Marawara'),
    ('ناړی', 'Nari'),
    ('نرنگ', 'Narang'),
    ('نورگل', 'Nurgal'),
    ('شلتن', 'Sheltan'),
    ('وټه پور', 'Watapur'),
  ]),
];

/// **د ولسوالیو پخوانۍ ناسمې املاوې.** تر ۱۴۰۵ پورې لیست له یوې عامې
/// سرچینې راغلی و چې ډېرې تېروتنې يې لرلې («شهری بزگ»، «امام صیب»). چا
/// چې هغه ټاکلي وي، دوسیه يې د پرانیستلو پر مهال سمېږي.
const Map<String, String> renamedDistricts = {
  'ارزگان خاص': 'خاص ارزگان',
  'مرکز بامیان': 'بامیان',
  'ورث': 'ورس',
  'جورم': 'جرم',
  'راغ': 'راغستان',
  'شهری بزگ': 'شهر بزرگ',
  'شُکی': 'شکی',
  'نُسی': 'نسی',
  'کوران و منجان': 'کران و منجان',
  'یافت علی': 'یفتل سفلی',
  'ده صالح': 'ده صلاح',
  'فرنگ او غارو': 'فرنگ و غارو',
  'ناهرین': 'نهرین',
  'دولت اباد': 'دولت آباد',
  'چار پولک': 'چاربولک',
  'کُلدار': 'کلدار',
  'اشکامش': 'اشکمش',
  'خواجه بهاوالدین': 'خواجه بهاءالدین',
  'روستاق': 'رستاق',
  'خمآب': 'خماب',
  'درزآب': 'درزاب',
  'تیره زی': 'تیره زیو',
  'سبری': 'صبری',
  'گوربز': 'گربز',
  'خادر': 'خدیر',
  'سنگ تخت': 'سنگ تخت و بندر',
  'اتغار': 'اتغر',
  'شمولزی': 'شملزی',
  'کاکر': 'کاکړ',
  'سنگچارک': 'سانچارک',
  'سوزمان قلعه': 'سوزمه قلعه',
  'سیاد': 'صیاد',
  'خرم و سرباغ': 'خرم و سارباغ',
  'زنا خان': 'زنه خان',
  'واغاز': 'واغظ',
  'چغچران': 'فیروزکوه',
  'بیلچراغ': 'بلچراغ',
  'قرمقل': 'قرمقول',
  'ګورزیوان': 'گرزیوان',
  'بکواه': 'بکوا',
  'دلاش و جواین': 'لاش و جوین',
  'شوراوک': 'شورابک',
  'ژیری': 'ژړی',
  'بیهسود': 'بهسود',
  'خیوه': 'کوز کنړ',
  'لال پور': 'لعل پور',
  'موهمند دره': 'مهمند دره',
  'پچیر وآگام': 'پچیر او آگام',
  'کما': 'کامه',
  'برگیمتال': 'برگ متال',
  'زرنچ': 'زرنج',
  'چهاربورجه': 'چهار برجک',
  'اوبی': 'اوبه',
  'شین ډنډ': 'شیندند',
  'کارخ': 'کرخ',
  'گذاره': 'گذره',
  'گزره': 'گذره',
  'خانیشین': 'خان نشین',
  'شورآبک': 'شورابک',
  'ناوه بارکزای': 'ناوه بارکزی',
  'گریشک': 'گرشک',
  'جبل سراج': 'جبل السراج',
  'غوربند': 'سیاه‌گرد غوربند',
  'روخه': 'رخه',
  'شوتل': 'شتل',
  'جاجی اریوب': 'جاجی',
  'دند او پتان': 'ډنډ او پټان',
  'میرزاکا': 'میرزکه',
  'وزی ځدراڼ': 'زدران وزه',
  'اورگون': 'ارگون',
  'اومنا': 'اومنه',
  'تیروه': 'تروو',
  'زیروک': 'زیړوک',
  'سره حوزه': 'سرحوضه',
  'شرن': 'شرنه',
  'مته خان': 'مټا خان',
  'نیکه': 'نکه',
  'ور مامی': 'ور ممی',
  'گومال': 'گومل',
  'یحی خیل': 'یحیی خیل',
  'موسی': 'موسهی',
  'چهاراسیاب': 'چهار آسیاب',
  'آلاسای': 'اله سای',
  'امام صیب': 'امام صاحب',
  'قلعه ذال': 'قلعه زال',
  'چار دره': 'چهار دره',
  'کندوز': 'کندز',
  'مرکز کندز': 'کندز',
  'سرکانو': 'سرکانی',
  'غازی اباد': 'غازی آباد',
  'ناړۍ': 'ناړی',
  'نرنگ و بادیل': 'نرنگ',
  'وته پور': 'وټه پور',
};

/// **د ځای نوم په روانه ژبه.** په ډیټابیس کې تل اصلي نوم پروت دی، نو
/// فلټر او پرتله له ژبې سره نه بدلېږي — یوازې پرده بدلېږي.
String placeName(String? name, [AppLocale? locale]) {
  final l = locale ?? appLocale;
  if (name == null || name.isEmpty || l == AppLocale.ps) return name ?? '';
  if (l != AppLocale.en) {
    final province = l == AppLocale.ar ? _province(name)?.ar : null;
    return province ?? lettersFor(name, l);
  }
  return _english[placeKey(name)] ?? name;
}

Province? _province(String name) {
  final key = placeKey(canonicalProvince(name));
  for (final p in afghanistanProvinces) {
    if (placeKey(p.name) == key) return p;
  }
  return null;
}

final Map<String, String> _english = {
  for (final p in afghanistanProvinces) ...{
    for (final (name, en) in p.places) placeKey(name): en,
  },
  for (final p in afghanistanProvinces) placeKey(p.name): p.en,
};

/// یوازې د ولایتونو نومونه — د لومړي منو لپاره.
List<String> get provinceNames =>
    afghanistanProvinces.map((p) => p.name).toList();

/// **د یوه ولایت بلې مشهورې املا.**
///
/// دا اړینه ده ځکه چې د افغانستان څو ولایتونه دوه عامې لیکنې لري:
/// څوک «کندهار» لیکي، څوک «قندهار»؛ څوک «ارزګان»، څوک «اورزگان».
/// دلته یوازې یوه بڼه ساتل کېږي (هغه چې د رسمي ډیټاسیټ ده)، خو
/// لټون باید دواړه ومني — که نه، کارن به خپل ولایت ونه موند او
/// ګومان به يې کاوه چې لیسټ نیمګړی دی.
const Map<String, String> provinceAliases = {
  'کندهار': 'قندهار',
  'ارزگان': 'اورزگان',
  'ارزګان': 'اورزگان',
  'اروزګان': 'اورزگان',
  'اورزګان': 'اورزگان',
  'کندز': 'کندز',
  'قندوز': 'کندز',
  'کنړ': 'کنر',
  'وردګ': 'میدان وردگ',
  'وردگ': 'میدان وردگ',
  'میدان وردګ': 'میدان وردگ',
  'دایکندي': 'دایکندی',
  'سرپل': 'سر پل',
  'جوزجان': 'جوزجان',
  'سمنګان': 'سمنگان',
  'بغلان': 'بغلان',
  'لوګر': 'لوگر',
  'غزني': 'غزنی',
};

/// یو نوم رسمي بڼې ته اړوي — که مو ونه پېژانده، هماغه راګرځي.
String canonicalProvince(String name) {
  final n = name.trim();
  if (provinceAliases.containsKey(n)) return provinceAliases[n]!;
  return n;
}

/// د یوه ولایت ولسوالۍ. که ولایت ونه پېژندل شي، تشه لیسټ.
List<String> districtsOf(String? province) {
  if (province == null || province.isEmpty) return const [];
  final needle = canonicalProvince(province);
  for (final p in afghanistanProvinces) {
    if (p.name == needle) return p.districts;
  }
  return const [];
}

/// د ټایپ پر مهال وړاندیز — د نوم په هره برخه کې لټوي.
///
/// **ولې `contains` نه یوازې `startsWith`؟** ځکه چې کارن ښايي
/// «مرغاب» ولیکي او «بالا مرغاب» غواړي. که یوازې له سره پیل
/// لټوو، هغه به يې نه موند.
List<String> suggestFrom(
  List<String> pool,
  String query, {
  int limit = 8,
  String Function(String)? labelOf,
}) {
  final q = _normalize(query);
  if (q.isEmpty) return pool.take(limit).toList();

  // که کارن بله املا ولیکله، رسمي بڼه هم په لټون کې شامله شي.
  final alias = provinceAliases[query.trim()];

  final starts = <String>[];
  final contains = <String>[];
  for (final v in pool) {
    final n = _normalize(v);
    final l = labelOf == null ? n : _normalize(labelOf(v)).toLowerCase();
    final typed = q.toLowerCase();
    if (n.startsWith(q) ||
        l.startsWith(typed) ||
        (alias != null && v == alias)) {
      starts.add(v);
    } else if (n.contains(q) || l.contains(typed)) {
      contains.add(v);
    }
  }
  return [...starts, ...contains].take(limit).toList();
}

/// **د عربي/فارسي/پښتو د توري بڼې یو شان کوي.**
///
/// یو کارن «ي» (عربي یا) لیکي، بل «ی» (فارسي یا) — دواړه هماغه
/// غږ دی، خو Unicode يې دوه بېل کوډونه دي. پرته له دې نورمالولو،
/// «پکتيا» به «پکتیا» ونه موند او کارن به ګومان کاوه چې ولایت
/// په لیسټ کې نشته.
String _normalize(String s) => placeKey(s);

/// **د یوه ځای‌نوم پرتله‌یي کلی.**
///
/// **دا ولې پکار ده؟** ځکه چې د افغانستان د ځایونو نومونه یو
/// ثابت املا نه لري. «محمدآغه» او «محمد آغه» یو ځای دی؛ «لوګر»
/// او «لوگر» یو ولایت. که پرتله دقیقاً حرف‌په‌حرف وه، فلټر به
/// یوه ډکه ډیټابیس ته «هېڅ پایله نشته» ویلې وای — او کارن به يې
/// سبب هېڅکله نه موند.
///
/// نو د پرتلې لپاره: تشې لرې، او هغه حروف چې دوه بڼې لري (ي/ی،
/// ك/ک، ګ/گ، ۀ/ه) یوې بڼې ته اړول کېږي. **اصلي متن نه بدلېږي** —
/// دا یوازې د پرتلې لپاره یو کلی دی.
String placeKey(String s) => s
    .trim()
    .replaceAll('ي', 'ی')
    .replaceAll('ى', 'ی')
    .replaceAll('ك', 'ک')
    .replaceAll('ۀ', 'ه')
    .replaceAll('ة', 'ه')
    .replaceAll('ګ', 'گ')
    .replaceAll('ﻻ', 'لا')
    .replaceAll('\u200c', '')
    .replaceAll(' ', '');

/// هماغه اړونه، خو په SQL کې — چې پرتله د ډیټابیس دننه وشي.
String placeKeySql(String column) {
  var out = column;
  const pairs = [
    ('ي', 'ی'),
    ('ى', 'ی'),
    ('ك', 'ک'),
    ('ۀ', 'ه'),
    ('ة', 'ه'),
    ('ګ', 'گ'),
    ('\u200c', ''),
    (' ', ''),
  ];
  for (final (from, to) in pairs) {
    out = "REPLACE($out, '$from', '$to')";
  }
  return out;
}

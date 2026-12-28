import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/user_repository.dart';
import '../../core/l10n/tr.dart';

/// د یوه فرعي توکي تعریف — «شاګردان»، «نوې نوم لیکنه».
///
/// **دا ولې خپل ټولګی لري او نه بل `NavItem`؟** ځکه چې فرعي توکی
/// خپل رنګ نه لري — د مور توکي رنګ اخلي. که `NavItem` وای، هر یو
/// به رنګ او د اجازو کلی غوښت، او سایډبار به رنګارنګ شوی و.
class NavSubItem {
  final String route;
  final IconData icon;
  final String Function(S) label;

  /// یوه جمله: دلته څه کېږي؟ (پورتنۍ کرښه او چټک لټون يې ښیي.)
  final String hint;

  /// که خپله اختیاري برخه ده (`papers`)، بندېدلی شي.
  final String? module;

  const NavSubItem({
    required this.route,
    required this.icon,
    required this.label,
    this.hint = '',
    this.module,
  });
}

/// د سایډبار د یوه توکي تعریف.
class NavItem {
  final String route;
  final IconData icon;
  final Color color;
  final String Function(S) label;
  final String hint;

  /// که `null` وي، هر رول يې ویني.
  final Set<String>? roles;

  /// فرعي توکي — که وي، پر توکي کېکاږل يې خلاصوي.
  final List<NavSubItem> children;

  const NavItem({
    required this.route,
    required this.icon,
    required this.color,
    required this.label,
    this.hint = '',
    this.roles,
    this.children = const [],
  });

  bool get hasChildren => children.isNotEmpty;

  /// ایا دا لار د دې توکي (یا د یوه فرعي توکي) ده؟
  /// **پټې لارې هم د خپلې څانګې دي.**
  ///
  /// `/attendance/today` په فرعي لیست کې نشته (له ډاشبورډه راځي)،
  /// خو سایډبار باید بیا هم «حاضري» روښانه وښیي — که نه، کارن به
  /// نه پوهېده چې په کومه برخه کې دی.
  bool owns(String r) =>
      r == route ||
      children.any((c) => c.route == r) ||
      (route != '/' && r.startsWith('$route/'));

  /// د اجازو ماډل کلی — «/students» → «students».
  String get moduleKey => moduleKeyOf(route);

  /// «/students/new» → «students». فرعي لارې د مور ماډل اجازې لري —
  /// که نه، هر نوی فرعي توکی به نوې اجازې ته اړ و.
  static String moduleKeyOf(String route) =>
      route.split('/').where((e) => e.isNotEmpty).first.replaceAll('-', '_');

  bool visibleTo(Permissions perms) => _isModule(moduleKey)
      ? perms.canView(moduleKey)
      : roles == null || roles!.contains(perms.role);

  static bool _isModule(String key) => permModules.any((m) => m.key == key);

  /// یوازې هغه فرعي توکي چې دا کارن يې لیدلی شي او بند نه دي.
  NavItem limitedTo(Permissions perms, Set<String> disabled) => NavItem(
    route: route,
    icon: icon,
    color: color,
    label: label,
    hint: hint,
    roles: roles,
    children: [
      for (final c in children)
        if (c.module == null ||
            (!disabled.contains(c.module) &&
                (!_isModule(c.module!) || perms.canView(c.module!))))
          c,
    ],
  );
}

class NavGroup {
  final String Function(S) title;
  final List<NavItem> items;
  const NavGroup(this.title, this.items);
}

/// **هغه منو چې دا کارن يې ویني** — اجازې + بندې برخې.
List<NavGroup> navFor(Permissions perms, Set<String> disabled) => [
  for (final g in buildNav())
    () {
      final items = [
        for (final i in g.items)
          if (!disabled.contains(i.moduleKey) && i.visibleTo(perms))
            i.limitedTo(perms, disabled),
      ];
      return NavGroup(g.title, items);
    }(),
].where((g) => g.items.isNotEmpty).toList();

const _all = 'admin';
const _staffRoles = {'admin', 'deputy'};
const _financeRoles = {'admin', 'accountant'};

// د فرعي توکو نومونه — `const` لیستونه یوازې `const` فعالیتونه مني،
// نو د لامبډا پر ځای نومول شوي فعالیتونه دي.
String _lblReportStudents(S s) => tr('د شاګردانو راپور');
String _lblReportTeachers(S s) => tr('د استادانو راپور');
String _lblReportStaff(S s) => tr('د کارمندانو راپور');
String _lblReportSummary(S s) => tr('عمومي راپورونه');

String _lblStudentList(S s) => s.students;
String _lblNewEnrolment(S s) => s.newEnrolment;
String _lblBehaviour(S s) => tr('سلوک او یادښتونه');
String _lblCertificates(S s) => tr('اسناد');
String _lblClassList(S s) => s.classes;
String _lblYears(S s) => tr('درسي کالونه او ارتقا');
String _lblTakeAttendance(S s) => s.attendanceTaking;
String _lblSessionSettings(S s) => s.sessionSettings;
String _lblHolidays(S s) => tr('کلیز او رخصتۍ');
String _lblLeaveList(S s) => s.leaveRequests;
String _lblNewLeave(S s) => s.newLeave;
String _lblExamList(S s) => s.exams;
String _lblExamResults(S s) => s.results;
String _lblExamSettings(S s) => s.examScheme;
String _lblQuestionPapers(S s) => s.questionPapers;
String _lblTimetableGrid(S s) => s.timetable;
String _lblSubstitutes(S s) => tr('عوضي استاد');
String _lblTimetableSettings(S s) => s.timetableSettings;
String _lblCardsStudents(S s) => s.students;
String _lblCardsTeachers(S s) => s.teachers;
String _lblCardsStaff(S s) => s.staff;
String _lblBooks(S s) => tr('کتابونه');
String _lblLoans(S s) => tr('امانتونه');
String _lblUsers(S s) => s.users;
String _lblAudit(S s) => tr('د فعالیت تاریخچه');
String _lblSettingsGeneral(S s) => s.settingsGeneral;
String _lblSettingsSchool(S s) => s.settingsSchool;
String _lblSettingsModules(S s) => tr('د پروګرام برخې');
String _lblSettingsDatabase(S s) => s.settingsDatabase;
String _lblMessages(S s) => s.messages;
String _lblPhones(S s) => tr('والدین او موبایل');

/// د سایډبار بشپړ جوړښت.
///
/// **ډلې د ورځې د کار له مخې دي،** نه د جدولونو: «ورځنی کار» هغه څه
/// دي چې هر سهار کارېږي؛ «زده‌کړه» هغه چې په اونۍ کې؛ «مالي» هغه چې
/// محاسب يې کاروي. کارن هغه ډله لټوي چې کار يې دی.
List<NavGroup> buildNav() => [
  NavGroup((s) => '', [
    NavItem(
      route: '/dashboard',
      icon: Icons.grid_view_rounded,
      color: AppColors.primary,
      label: (s) => s.dashboard,
      hint: tr('د نن ورځې لنډیز او هغه کارونه چې ستاسو په تمه دي'),
    ),
  ]),
  NavGroup((s) => tr('ورځنی کار'), [
    NavItem(
      route: '/attendance',
      icon: Icons.fact_check_rounded,
      color: AppColors.modAttendance,
      label: (s) => s.attendance,
      hint: tr('حاضري له لیسته یا د کارت په سکینولو'),
      children: [
        NavSubItem(
          route: '/attendance',
          icon: Icons.how_to_reg_rounded,
          label: _lblTakeAttendance,
          hint: tr('یوه ناسته پرانیزئ او حاضري واخلئ'),
        ),
        NavSubItem(
          route: '/attendance/holidays',
          icon: Icons.event_note_rounded,
          label: _lblHolidays,
          hint: tr('رخصتۍ، غونډې، مراسم او د ښوونځي پېښې'),
        ),
        NavSubItem(
          route: '/attendance/settings',
          icon: Icons.tune_rounded,
          label: _lblSessionSettings,
          hint: tr('د حاضرۍ ناستې، وختونه او د ناوخته حد'),
        ),
      ],
    ),
    NavItem(
      route: '/leave',
      icon: Icons.event_available_rounded,
      color: AppColors.modLeave,
      label: (s) => s.leaveRequests,
      hint: tr('د رخصتۍ غوښتنې ومنئ یا نوې ولیکئ'),
      children: [
        NavSubItem(
          route: '/leave',
          icon: Icons.rule_folder_rounded,
          label: _lblLeaveList,
          hint: tr('هغه غوښتنې چې ستاسو پرېکړې ته په تمه دي'),
        ),
        NavSubItem(
          route: '/leave/new',
          icon: Icons.note_add_rounded,
          label: _lblNewLeave,
          hint: tr('یوه یا څو شاګردانو ته رخصت ولیکئ'),
        ),
      ],
    ),
    NavItem(
      route: '/messages',
      icon: Icons.forum_rounded,
      color: AppColors.modMessages,
      label: (s) => s.messages,
      hint: tr('د غیرحاضرانو کورنیو ته خبر او نور پیغامونه'),
      children: [
        NavSubItem(
          route: '/messages',
          icon: Icons.forum_rounded,
          label: _lblMessages,
          hint: tr('د غیرحاضرۍ خبر، اعلانونه، تاریخچه او کینډۍ'),
        ),
        NavSubItem(
          route: '/messages/phones',
          icon: Icons.phonelink_ring_rounded,
          label: _lblPhones,
          hint: tr('د کورونو تلیفونونه ونښلوئ — QR، کوډ یا چاپ شوې پاڼه'),
        ),
      ],
    ),
  ]),
  NavGroup((s) => tr('شاګردان او زده‌کړه'), [
    NavItem(
      route: '/students',
      icon: Icons.school_rounded,
      color: AppColors.modStudents,
      label: (s) => s.students,
      hint: tr('ټول شاګردان، پروفایلونه او نوې نوم لیکنه'),
      children: [
        NavSubItem(
          route: '/students',
          icon: Icons.groups_rounded,
          label: _lblStudentList,
          hint: tr('شاګرد ومومئ او پروفایل يې پرانیزئ'),
        ),
        NavSubItem(
          route: '/students/enroll',
          icon: Icons.person_add_alt_1_rounded,
          label: _lblNewEnrolment,
          hint: tr('یو شاګرد، یا ډېر یو ځای ثبت کړئ'),
        ),
        NavSubItem(
          route: '/students/logs',
          icon: Icons.thumbs_up_down_rounded,
          label: _lblBehaviour,
          hint: tr('ستاینې، سرغړونې، طبي او نور یادښتونه'),
          module: 'behaviour',
        ),
        NavSubItem(
          route: '/students/certificates',
          icon: Icons.workspace_premium_rounded,
          label: _lblCertificates,
          hint: tr('تصدیق‌پاڼه، سه‌پارچه، د فراغت سند — جوړ او چاپ کړئ'),
          module: 'certificates',
        ),
      ],
    ),
    NavItem(
      route: '/classes',
      icon: Icons.meeting_room_rounded,
      color: AppColors.modClasses,
      label: (s) => s.classes,
      hint: tr('ټولګي، جزونه، ظرفیت او درسي کالونه'),
      children: [
        NavSubItem(
          route: '/classes',
          icon: Icons.meeting_room_rounded,
          label: _lblClassList,
          hint: tr('ټولګي، جزونه، ظرفیت او سرپرست استاد'),
        ),
        NavSubItem(
          route: '/classes/years',
          icon: Icons.upgrade_rounded,
          label: _lblYears,
          hint: tr('کال وتړئ، شاګردان راتلونکي ټولګي ته پورته کړئ'),
        ),
      ],
    ),
    NavItem(
      route: '/subjects',
      icon: Icons.menu_book_rounded,
      color: AppColors.modSubjects,
      label: (s) => s.subjects,
      hint: tr('کتابونه، د هر ټولګي نصاب او استادان يې'),
    ),
    NavItem(
      route: '/timetable',
      icon: Icons.calendar_view_week_rounded,
      color: AppColors.modTimetable,
      label: (s) => s.timetable,
      hint: tr('د درسونو جدول، ځیرک ترتیب او عوضي استادان'),
      children: [
        NavSubItem(
          route: '/timetable',
          icon: Icons.grid_on_rounded,
          label: _lblTimetableGrid,
          hint: tr('د درسونو جدول جوړ، سم او چاپ کړئ'),
        ),
        NavSubItem(
          route: '/timetable/substitutes',
          icon: Icons.swap_horiz_rounded,
          label: _lblSubstitutes,
          hint: tr('د نن غیرحاضر استاد درسونو ته بل استاد وټاکئ'),
          module: 'substitutes',
        ),
        NavSubItem(
          route: '/timetable/settings',
          icon: Icons.tune_rounded,
          label: _lblTimetableSettings,
          hint: tr('ساعتونه، تفریح، رنګونه او د جدول بڼه'),
        ),
      ],
    ),
    NavItem(
      route: '/exams',
      icon: Icons.assignment_rounded,
      color: AppColors.modExams,
      label: (s) => s.exams,
      hint: tr('ازموینې، نمرې، پایلې او سوالیه پاڼې'),
      children: [
        NavSubItem(
          route: '/exams',
          icon: Icons.assignment_turned_in_rounded,
          label: _lblExamList,
          hint: tr('ازموینه ‹ ټولګی ‹ مضمون ‹ د شاګردانو نمرې'),
        ),
        NavSubItem(
          route: '/exams/results',
          icon: Icons.leaderboard_rounded,
          label: _lblExamResults,
          hint: tr('یوه ازموینه یا څو یوځای: مقام، کامیاب، ناکام، ممتاز'),
        ),
        NavSubItem(
          route: '/exams/papers',
          icon: Icons.description_rounded,
          label: _lblQuestionPapers,
          hint: tr('د ازموینې پوښتنې ولیکئ او مسلکي پاڼه چاپ کړئ'),
          module: 'papers',
        ),
        NavSubItem(
          route: '/exams/settings',
          icon: Icons.tune_rounded,
          label: _lblExamSettings,
          hint: tr('څلورنیم‌میاشتنۍ ۴۰، کلنۍ ۶۰، د بریا حد'),
        ),
      ],
    ),
    NavItem(
      route: '/hifz',
      icon: Icons.auto_stories_rounded,
      color: AppColors.modHifz,
      label: (s) => tr('حفظ'),
      hint: tr('د نن سبق، سبقي او منزل ثبت کړئ؛ د پارو پرمختګ وګورئ'),
    ),
  ]),
  NavGroup((s) => s.grpAdmin, [
    NavItem(
      route: '/teachers',
      icon: Icons.person_rounded,
      color: AppColors.modTeachers,
      label: (s) => s.teachers,
      hint: tr('د استادانو لیست، پروفایل، د تدریس بار او حاضري'),
      roles: _staffRoles,
    ),
    NavItem(
      route: '/staff',
      icon: Icons.badge_rounded,
      color: AppColors.modStaff,
      label: (s) => s.staff,
      hint: tr('اداري او خدماتي کارمندان'),
      roles: _staffRoles,
    ),
    NavItem(
      route: '/id-cards',
      icon: Icons.qr_code_2_rounded,
      color: AppColors.modIdCards,
      label: (s) => s.idCards,
      hint: tr('کارتونه جوړ او چاپ کړئ'),
      children: [
        NavSubItem(
          route: '/id-cards',
          icon: Icons.school_rounded,
          label: _lblCardsStudents,
          hint: tr('د شاګردانو کارتونه وټاکئ او چاپ يې کړئ'),
        ),
        NavSubItem(
          route: '/id-cards/teachers',
          icon: Icons.person_rounded,
          label: _lblCardsTeachers,
          hint: tr('د استادانو کارتونه وټاکئ او چاپ يې کړئ'),
        ),
        NavSubItem(
          route: '/id-cards/staff',
          icon: Icons.badge_rounded,
          label: _lblCardsStaff,
          hint: tr('د کارمندانو کارتونه وټاکئ او چاپ يې کړئ'),
        ),
      ],
    ),
  ]),
  NavGroup((s) => s.grpFinance, [
    NavItem(
      route: '/fees',
      icon: Icons.payments_rounded,
      color: AppColors.modFees,
      label: (s) => s.fees,
      hint: tr('بلونه جوړ کړئ، تادیه واخلئ، پوروړي وګورئ'),
      roles: _financeRoles,
    ),
    NavItem(
      route: '/payroll',
      icon: Icons.account_balance_wallet_rounded,
      color: AppColors.modPayroll,
      label: (s) => s.payroll,
      hint: tr('د میاشتې معاش جوړ، تایید او ورکړئ'),
      roles: _financeRoles,
    ),
    NavItem(
      route: '/cash',
      icon: Icons.savings_rounded,
      color: AppColors.gradEmerald.first,
      label: (s) => tr('صندوق'),
      hint: tr('ټول عواید او لګښتونه په یوه کتاب کې'),
      roles: _financeRoles,
    ),
  ]),
  NavGroup((s) => tr('خدمتونه'), [
    NavItem(
      route: '/library',
      icon: Icons.local_library_rounded,
      color: AppColors.modLibrary,
      label: (s) => tr('کتابتون'),
      hint: tr('کتابونه او امانتونه'),
      children: [
        NavSubItem(
          route: '/library',
          icon: Icons.menu_book_rounded,
          label: _lblBooks,
          hint: tr('د کتابتون کتابونه او د هر یوه شته نسخې'),
        ),
        NavSubItem(
          route: '/library/loans',
          icon: Icons.assignment_return_rounded,
          label: _lblLoans,
          hint: tr('چا کوم کتاب اخیستی، او کوم ځنډېدلی'),
        ),
      ],
    ),
    NavItem(
      route: '/hostel',
      icon: Icons.night_shelter_rounded,
      color: AppColors.modHostel,
      label: (s) => tr('لیلیه'),
      hint: tr('خونې، بسترونه او اوسېدونکي شاګردان'),
    ),
    NavItem(
      route: '/inventory',
      icon: Icons.inventory_2_rounded,
      color: AppColors.modInventory,
      label: (s) => tr('ګدام'),
      hint: tr('د ادارې شیان، شمېر يې او کم شوي توکي'),
    ),
  ]),
  NavGroup((s) => s.grpSystem, [
    NavItem(
      route: '/reports',
      icon: Icons.insights_rounded,
      color: AppColors.modReports,
      label: (s) => s.reports,
      hint: tr('تیار رپوټونه — چاپ یا اکسل ته'),
      children: [
        NavSubItem(
          route: '/reports',
          icon: Icons.school_rounded,
          label: _lblReportStudents,
          hint: tr('د هر شاګرد حاضري — ورځ، اونۍ، میاشت یا ټاکلې موده'),
        ),
        NavSubItem(
          route: '/reports/teachers',
          icon: Icons.person_rounded,
          label: _lblReportTeachers,
          hint: tr('د استادانو حاضري — ډله‌ییز یا انفرادي'),
        ),
        NavSubItem(
          route: '/reports/staff',
          icon: Icons.badge_rounded,
          label: _lblReportStaff,
          hint: tr('د کارمندانو حاضري — ډله‌ییز یا انفرادي'),
        ),
        NavSubItem(
          route: '/reports/summary',
          icon: Icons.query_stats_rounded,
          label: _lblReportSummary,
          hint: tr('د ټولې ادارې لوی انځور'),
        ),
      ],
    ),
    NavItem(
      route: '/users',
      icon: Icons.manage_accounts_rounded,
      color: AppColors.modUsers,
      label: (s) => s.users,
      hint: tr('څوک پروګرام کاروي، او څه کولی شي'),
      roles: {_all},
      children: [
        NavSubItem(
          route: '/users',
          icon: Icons.manage_accounts_rounded,
          label: _lblUsers,
          hint: tr('کاروونکي، رولونه، پاسورډونه او اجازې'),
        ),
        NavSubItem(
          route: '/users/audit',
          icon: Icons.history_rounded,
          label: _lblAudit,
          hint: tr('چا، کله، څه بدل کړل'),
        ),
      ],
    ),
    NavItem(
      route: '/settings',
      icon: Icons.settings_rounded,
      color: AppColors.modSettings,
      label: (s) => s.settings,
      hint: tr('ژبه، کلیز، د ادارې پته او بیک‌اپ'),
      children: [
        NavSubItem(
          route: '/settings',
          icon: Icons.tune_rounded,
          label: _lblSettingsGeneral,
          hint: tr('ژبه، بڼه (روښانه/تیاره) او کلیز'),
        ),
        NavSubItem(
          route: '/settings/school',
          icon: Icons.account_balance_rounded,
          label: _lblSettingsSchool,
          hint: tr('نوم، پته، لوګو — پر هر چاپ راځي'),
        ),
        NavSubItem(
          route: '/settings/modules',
          icon: Icons.extension_rounded,
          label: _lblSettingsModules,
          hint: tr('هغه برخې پټې کړئ چې ستاسو اداره يې نه کاروي'),
        ),
        NavSubItem(
          route: '/settings/database',
          icon: Icons.storage_rounded,
          label: _lblSettingsDatabase,
          hint: tr('بیک‌اپ، بېرته راوستل او د ډیټابیس روغتیا'),
        ),
      ],
    ),
  ]),
];

import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/user_repository.dart';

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
String _lblReportStudents(S s) => 'د شاګردانو راپور';
String _lblReportTeachers(S s) => 'د استادانو راپور';
String _lblReportStaff(S s) => 'د کارمندانو راپور';
String _lblReportSummary(S s) => 'عمومي راپورونه';

String _lblStudentList(S s) => s.students;
String _lblNewEnrolment(S s) => s.newEnrolment;
String _lblBehaviour(S s) => 'سلوک او یادښتونه';
String _lblCertificates(S s) => 'اسناد';
String _lblClassList(S s) => s.classes;
String _lblYears(S s) => 'درسي کالونه او ارتقا';
String _lblTakeAttendance(S s) => s.attendanceTaking;
String _lblSessionSettings(S s) => s.sessionSettings;
String _lblHolidays(S s) => 'کلیز او رخصتۍ';
String _lblLeaveList(S s) => s.leaveRequests;
String _lblNewLeave(S s) => s.newLeave;
String _lblExamList(S s) => s.exams;
String _lblExamResults(S s) => s.results;
String _lblExamSettings(S s) => s.examScheme;
String _lblQuestionPapers(S s) => s.questionPapers;
String _lblTimetableGrid(S s) => s.timetable;
String _lblSubstitutes(S s) => 'عوضي استاد';
String _lblTimetableSettings(S s) => s.timetableSettings;
String _lblCardsStudents(S s) => s.students;
String _lblCardsTeachers(S s) => s.teachers;
String _lblCardsStaff(S s) => s.staff;
String _lblBooks(S s) => 'کتابونه';
String _lblLoans(S s) => 'امانتونه';
String _lblUsers(S s) => s.users;
String _lblAudit(S s) => 'د فعالیت تاریخچه';
String _lblSettingsGeneral(S s) => s.settingsGeneral;
String _lblSettingsSchool(S s) => s.settingsSchool;
String _lblSettingsModules(S s) => 'د پروګرام برخې';
String _lblSettingsDatabase(S s) => s.settingsDatabase;
String _lblSettingsNetwork(S s) => s.settingsNetwork;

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
      hint: 'د نن ورځې لنډیز او هغه کارونه چې ستاسو په تمه دي',
    ),
  ]),
  NavGroup((s) => 'ورځنی کار', [
    NavItem(
      route: '/attendance',
      icon: Icons.fact_check_rounded,
      color: AppColors.modAttendance,
      label: (s) => s.attendance,
      hint: 'حاضري له لیسته یا د کارت په سکینولو',
      children: const [
        NavSubItem(
          route: '/attendance',
          icon: Icons.how_to_reg_rounded,
          label: _lblTakeAttendance,
          hint: 'یوه ناسته پرانیزئ او حاضري واخلئ',
        ),
        NavSubItem(
          route: '/attendance/holidays',
          icon: Icons.event_note_rounded,
          label: _lblHolidays,
          hint: 'رخصتۍ، غونډې، مراسم او د ښوونځي پېښې',
        ),
        NavSubItem(
          route: '/attendance/settings',
          icon: Icons.tune_rounded,
          label: _lblSessionSettings,
          hint: 'د حاضرۍ ناستې، وختونه او د ناوخته حد',
        ),
      ],
    ),
    NavItem(
      route: '/leave',
      icon: Icons.event_available_rounded,
      color: AppColors.modLeave,
      label: (s) => s.leaveRequests,
      hint: 'د رخصتۍ غوښتنې ومنئ یا نوې ولیکئ',
      children: const [
        NavSubItem(
          route: '/leave',
          icon: Icons.rule_folder_rounded,
          label: _lblLeaveList,
          hint: 'هغه غوښتنې چې ستاسو پرېکړې ته په تمه دي',
        ),
        NavSubItem(
          route: '/leave/new',
          icon: Icons.note_add_rounded,
          label: _lblNewLeave,
          hint: 'یوه یا څو شاګردانو ته رخصت ولیکئ',
        ),
      ],
    ),
    NavItem(
      route: '/messages',
      icon: Icons.forum_rounded,
      color: AppColors.modMessages,
      label: (s) => s.messages,
      hint: 'د غیرحاضرانو کورنیو ته خبر او نور پیغامونه',
    ),
  ]),
  NavGroup((s) => 'شاګردان او زده‌کړه', [
    NavItem(
      route: '/students',
      icon: Icons.school_rounded,
      color: AppColors.modStudents,
      label: (s) => s.students,
      hint: 'ټول شاګردان، پروفایلونه او نوې نوم لیکنه',
      children: const [
        NavSubItem(
          route: '/students',
          icon: Icons.groups_rounded,
          label: _lblStudentList,
          hint: 'شاګرد ومومئ او پروفایل يې پرانیزئ',
        ),
        NavSubItem(
          route: '/students/enroll',
          icon: Icons.person_add_alt_1_rounded,
          label: _lblNewEnrolment,
          hint: 'یو شاګرد، یا ډېر یو ځای ثبت کړئ',
        ),
        NavSubItem(
          route: '/students/logs',
          icon: Icons.thumbs_up_down_rounded,
          label: _lblBehaviour,
          hint: 'ستاینې، سرغړونې، طبي او نور یادښتونه',
          module: 'behaviour',
        ),
        NavSubItem(
          route: '/students/certificates',
          icon: Icons.workspace_premium_rounded,
          label: _lblCertificates,
          hint: 'تصدیق‌پاڼه، سه‌پارچه، د فراغت سند — جوړ او چاپ کړئ',
          module: 'certificates',
        ),
      ],
    ),
    NavItem(
      route: '/classes',
      icon: Icons.meeting_room_rounded,
      color: AppColors.modClasses,
      label: (s) => s.classes,
      hint: 'ټولګي، جزونه، ظرفیت او درسي کالونه',
      children: const [
        NavSubItem(
          route: '/classes',
          icon: Icons.meeting_room_rounded,
          label: _lblClassList,
          hint: 'ټولګي، جزونه، ظرفیت او سرپرست استاد',
        ),
        NavSubItem(
          route: '/classes/years',
          icon: Icons.upgrade_rounded,
          label: _lblYears,
          hint: 'کال وتړئ، شاګردان راتلونکي ټولګي ته پورته کړئ',
        ),
      ],
    ),
    NavItem(
      route: '/subjects',
      icon: Icons.menu_book_rounded,
      color: AppColors.modSubjects,
      label: (s) => s.subjects,
      hint: 'کتابونه، د هر ټولګي نصاب او استادان يې',
    ),
    NavItem(
      route: '/timetable',
      icon: Icons.calendar_view_week_rounded,
      color: AppColors.modTimetable,
      label: (s) => s.timetable,
      hint: 'د درسونو جدول، ځیرک ترتیب او عوضي استادان',
      children: const [
        NavSubItem(
          route: '/timetable',
          icon: Icons.grid_on_rounded,
          label: _lblTimetableGrid,
          hint: 'د درسونو جدول جوړ، سم او چاپ کړئ',
        ),
        NavSubItem(
          route: '/timetable/substitutes',
          icon: Icons.swap_horiz_rounded,
          label: _lblSubstitutes,
          hint: 'د نن غیرحاضر استاد درسونو ته بل استاد وټاکئ',
          module: 'substitutes',
        ),
        NavSubItem(
          route: '/timetable/settings',
          icon: Icons.tune_rounded,
          label: _lblTimetableSettings,
          hint: 'ساعتونه، تفریح، رنګونه او د جدول بڼه',
        ),
      ],
    ),
    NavItem(
      route: '/exams',
      icon: Icons.assignment_rounded,
      color: AppColors.modExams,
      label: (s) => s.exams,
      hint: 'ازموینې، نمرې، پایلې او سوالیه پاڼې',
      children: const [
        NavSubItem(
          route: '/exams',
          icon: Icons.assignment_turned_in_rounded,
          label: _lblExamList,
          hint: 'ازموینه ‹ ټولګی ‹ مضمون ‹ د شاګردانو نمرې',
        ),
        NavSubItem(
          route: '/exams/results',
          icon: Icons.leaderboard_rounded,
          label: _lblExamResults,
          hint: 'یوه ازموینه یا څو یوځای: مقام، کامیاب، ناکام، ممتاز',
        ),
        NavSubItem(
          route: '/exams/papers',
          icon: Icons.description_rounded,
          label: _lblQuestionPapers,
          hint: 'د ازموینې پوښتنې ولیکئ او مسلکي پاڼه چاپ کړئ',
          module: 'papers',
        ),
        NavSubItem(
          route: '/exams/settings',
          icon: Icons.tune_rounded,
          label: _lblExamSettings,
          hint: 'څلورنیم‌میاشتنۍ ۴۰، کلنۍ ۶۰، د بریا حد',
        ),
      ],
    ),
    NavItem(
      route: '/hifz',
      icon: Icons.auto_stories_rounded,
      color: AppColors.modHifz,
      label: (s) => 'حفظ',
      hint: 'د نن سبق، سبقي او منزل ثبت کړئ؛ د پارو پرمختګ وګورئ',
    ),
  ]),
  NavGroup((s) => s.grpAdmin, [
    NavItem(
      route: '/teachers',
      icon: Icons.person_rounded,
      color: AppColors.modTeachers,
      label: (s) => s.teachers,
      hint: 'د استادانو لیست، پروفایل، د تدریس بار او حاضري',
      roles: _staffRoles,
    ),
    NavItem(
      route: '/staff',
      icon: Icons.badge_rounded,
      color: AppColors.modStaff,
      label: (s) => s.staff,
      hint: 'اداري او خدماتي کارمندان',
      roles: _staffRoles,
    ),
    NavItem(
      route: '/id-cards',
      icon: Icons.qr_code_2_rounded,
      color: AppColors.modIdCards,
      label: (s) => s.idCards,
      hint: 'کارتونه جوړ او چاپ کړئ',
      children: const [
        NavSubItem(
          route: '/id-cards',
          icon: Icons.school_rounded,
          label: _lblCardsStudents,
          hint: 'د شاګردانو کارتونه وټاکئ او چاپ يې کړئ',
        ),
        NavSubItem(
          route: '/id-cards/teachers',
          icon: Icons.person_rounded,
          label: _lblCardsTeachers,
          hint: 'د استادانو کارتونه وټاکئ او چاپ يې کړئ',
        ),
        NavSubItem(
          route: '/id-cards/staff',
          icon: Icons.badge_rounded,
          label: _lblCardsStaff,
          hint: 'د کارمندانو کارتونه وټاکئ او چاپ يې کړئ',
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
      hint: 'بلونه جوړ کړئ، تادیه واخلئ، پوروړي وګورئ',
      roles: _financeRoles,
    ),
    NavItem(
      route: '/payroll',
      icon: Icons.account_balance_wallet_rounded,
      color: AppColors.modPayroll,
      label: (s) => s.payroll,
      hint: 'د میاشتې معاش جوړ، تایید او ورکړئ',
      roles: _financeRoles,
    ),
    NavItem(
      route: '/cash',
      icon: Icons.savings_rounded,
      color: AppColors.gradEmerald.first,
      label: (s) => 'صندوق',
      hint: 'ټول عواید او لګښتونه په یوه کتاب کې',
      roles: _financeRoles,
    ),
  ]),
  NavGroup((s) => 'خدمتونه', [
    NavItem(
      route: '/library',
      icon: Icons.local_library_rounded,
      color: AppColors.modLibrary,
      label: (s) => 'کتابتون',
      hint: 'کتابونه او امانتونه',
      children: const [
        NavSubItem(
          route: '/library',
          icon: Icons.menu_book_rounded,
          label: _lblBooks,
          hint: 'د کتابتون کتابونه او د هر یوه شته نسخې',
        ),
        NavSubItem(
          route: '/library/loans',
          icon: Icons.assignment_return_rounded,
          label: _lblLoans,
          hint: 'چا کوم کتاب اخیستی، او کوم ځنډېدلی',
        ),
      ],
    ),
    NavItem(
      route: '/hostel',
      icon: Icons.night_shelter_rounded,
      color: AppColors.modHostel,
      label: (s) => 'لیلیه',
      hint: 'خونې، بسترونه او اوسېدونکي شاګردان',
    ),
    NavItem(
      route: '/inventory',
      icon: Icons.inventory_2_rounded,
      color: AppColors.modInventory,
      label: (s) => 'ګدام',
      hint: 'د ادارې شیان، شمېر يې او کم شوي توکي',
    ),
  ]),
  NavGroup((s) => s.grpSystem, [
    NavItem(
      route: '/reports',
      icon: Icons.insights_rounded,
      color: AppColors.modReports,
      label: (s) => s.reports,
      hint: 'تیار رپوټونه — چاپ یا اکسل ته',
      children: const [
        NavSubItem(
          route: '/reports',
          icon: Icons.school_rounded,
          label: _lblReportStudents,
          hint: 'د هر شاګرد حاضري — ورځ، اونۍ، میاشت یا ټاکلې موده',
        ),
        NavSubItem(
          route: '/reports/teachers',
          icon: Icons.person_rounded,
          label: _lblReportTeachers,
          hint: 'د استادانو حاضري — ډله‌ییز یا انفرادي',
        ),
        NavSubItem(
          route: '/reports/staff',
          icon: Icons.badge_rounded,
          label: _lblReportStaff,
          hint: 'د کارمندانو حاضري — ډله‌ییز یا انفرادي',
        ),
        NavSubItem(
          route: '/reports/summary',
          icon: Icons.query_stats_rounded,
          label: _lblReportSummary,
          hint: 'د ټولې ادارې لوی انځور',
        ),
      ],
    ),
    NavItem(
      route: '/users',
      icon: Icons.manage_accounts_rounded,
      color: AppColors.modUsers,
      label: (s) => s.users,
      hint: 'څوک پروګرام کاروي، او څه کولی شي',
      roles: {_all},
      children: const [
        NavSubItem(
          route: '/users',
          icon: Icons.manage_accounts_rounded,
          label: _lblUsers,
          hint: 'کاروونکي، رولونه، پاسورډونه او اجازې',
        ),
        NavSubItem(
          route: '/users/audit',
          icon: Icons.history_rounded,
          label: _lblAudit,
          hint: 'چا، کله، څه بدل کړل',
        ),
      ],
    ),
    NavItem(
      route: '/settings',
      icon: Icons.settings_rounded,
      color: AppColors.modSettings,
      label: (s) => s.settings,
      hint: 'ژبه، کلیز، د ادارې پته، بیک‌اپ او شبکه',
      children: const [
        NavSubItem(
          route: '/settings',
          icon: Icons.tune_rounded,
          label: _lblSettingsGeneral,
          hint: 'ژبه، بڼه (روښانه/تیاره) او کلیز',
        ),
        NavSubItem(
          route: '/settings/school',
          icon: Icons.account_balance_rounded,
          label: _lblSettingsSchool,
          hint: 'نوم، پته، لوګو — پر هر چاپ راځي',
        ),
        NavSubItem(
          route: '/settings/modules',
          icon: Icons.extension_rounded,
          label: _lblSettingsModules,
          hint: 'هغه برخې پټې کړئ چې ستاسو اداره يې نه کاروي',
        ),
        NavSubItem(
          route: '/settings/database',
          icon: Icons.storage_rounded,
          label: _lblSettingsDatabase,
          hint: 'بیک‌اپ، بېرته راوستل او د ډیټابیس روغتیا',
        ),
        NavSubItem(
          route: '/settings/network',
          icon: Icons.wifi_tethering_rounded,
          label: _lblSettingsNetwork,
          hint: 'د مبایل اپ نښلول',
        ),
      ],
    ),
  ]),
];

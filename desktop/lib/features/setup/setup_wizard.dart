import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/config/app_config.dart';
import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/platform/system_bridge.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../data/db/database.dart';
import '../auth/login_page.dart' show SchoolMark;
import '../auth/recovery_dialog.dart';
import '../welcome/welcome_frame.dart';
import 'places.dart';

/// د لومړي ران پاڼې: معرفي ← ځای ← ښوونځی ← مدیر ← چمتو.
///
/// **هر ګام دمخه ډک دی.** ځای پخپله وړاندې کېږي، ساعتونه عادي دي — یو
/// غیر فني کس يې یوازې له نوم او پاسورډ سره بشپړولی شي.
class SetupWizard extends StatefulWidget {
  final AppConfig config;

  /// ډیټابیس، ښوونځی او مدیر جوړوي. د ژغورنې کوډ راګرځوي (که نوی مدیر
  /// جوړ شوی وي) — کارن يې باید په همدې پاڼه کې وویني.
  final Future<String?> Function(SetupResult) onComplete;

  /// کارن کوډ ولیده — د ننوتلو پاڼې ته.
  final VoidCallback onDone;

  /// د ډیټابیس وړاندیز شوی ځای.
  final Future<SetupPlaces?> Function() places;
  final ThemeMode? themeMode;
  final ValueChanged<ThemeMode>? onThemeChanged;

  const SetupWizard({
    super.key,
    required this.config,
    required this.onComplete,
    required this.onDone,
    this.places = _places,
    this.themeMode,
    this.onThemeChanged,
  });

  static Future<SetupPlaces?> _places() => SetupPlaces.suggest(SystemBridge());

  @override
  State<SetupWizard> createState() => _SetupWizardState();
}

class SetupResult {
  final String databasePath;
  final String? backupPath;
  final bool openedExisting;
  final String schoolName;
  final String schoolKind;
  final String? address;
  final String? phone;
  final String calendar;
  final String dayStart;
  final String dayEnd;
  final int lateAfterMinutes;
  final String adminFullName;
  final String adminUsername;
  final String adminPassword;

  const SetupResult({
    required this.databasePath,
    required this.backupPath,
    required this.openedExisting,
    required this.schoolName,
    required this.schoolKind,
    required this.address,
    required this.phone,
    required this.calendar,
    required this.dayStart,
    required this.dayEnd,
    required this.lateAfterMinutes,
    required this.adminFullName,
    required this.adminUsername,
    required this.adminPassword,
  });
}

enum _Step { intro, place, school, admin, done }

class _SetupWizardState extends State<SetupWizard> {
  _Step _step = _Step.intro;

  // ── ځای ─────────────────────────────────────────────────
  String? _folder;
  String? _backup;
  int? _freeBytes;
  String? _pathError;
  bool _openExisting = false;
  String? _existingFile;
  bool _checking = false;

  /// هغه څه چې موجود ډیټابیس پخپله راته وايي.
  DatabasePeek? _peek;

  /// **موجود ډیټابیس چې کاروونکي ولري، د مدیر ګام نه غواړي.**
  bool get _skipAdmin => _openExisting && (_peek?.hasUsers ?? false);

  List<_Step> get _steps => [
    _Step.place,
    _Step.school,
    if (!_skipAdmin) _Step.admin,
  ];

  // ── ښوونځی ──────────────────────────────────────────────
  final _schoolName = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  String _kind = 'school';
  String _calendar = 'jalali';
  String _dayStart = '07:30';
  String _dayEnd = '12:30';
  int _lateAfter = 15;

  // ── مدیر ────────────────────────────────────────────────
  final _adminName = TextEditingController();
  final _adminUser = TextEditingController(text: 'admin');
  final _adminPass = TextEditingController();
  final _adminPass2 = TextEditingController();
  bool _submitting = false;
  String? _failure;
  String? _recoveryCode;

  @override
  void initState() {
    super.initState();
    _calendar = widget.config.calendar;
    _suggest();
  }

  @override
  void dispose() {
    for (final c in [
      _schoolName,
      _address,
      _phone,
      _adminName,
      _adminUser,
      _adminPass,
      _adminPass2,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ═════════════════════════════════════════════════════════

  Future<void> _suggest() async {
    final s = await widget.places();
    if (s == null || !mounted || _folder != null || _existingFile != null) {
      return;
    }
    _backup = s.backup;
    if (_openIfThere(s.folder)) return;
    setState(() {
      _folder = s.folder;
      _freeBytes = s.free;
    });
  }

  /// که دلته لا یو ډیټابیس شته، **هماغه پرانیستل کېږي**: پروګرام ښايي بیا
  /// نصب شوی وي، او د ښوونځي ټول کال پکې دی.
  bool _openIfThere(String dir) {
    final file = p.join(dir, DatabaseFile.fileName);
    if (!File(file).existsSync() || !DatabaseFile.isValidSqlite(file)) {
      return false;
    }
    _useFile(file);
    return true;
  }

  /// نوی ډیټابیس دې دلته جوړ شي.
  Future<void> _useFolder(String dir) async {
    if (_openIfThere(dir)) return;
    setState(() => _checking = true);
    final check = await SetupPlaces.inspect(dir);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _folder = check.ok ? dir : null;
      _freeBytes = check.ok ? check.freeBytes : null;
      _pathError = check.ok ? null : check.errorKey;
    });
  }

  void _useFile(String path) {
    // **ډیټابیس پخپله پوهېږي چې د چا دی.** نو له هغه يې اخلو، نه له کارنه.
    final peek = DatabaseFile.peek(path);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _openExisting = true;
      _existingFile = path;
      _pathError = null;
      _peek = peek;
      _backup ??= SetupPlaces.backupBeside(p.dirname(path));
      if (peek != null && peek.hasSchool) {
        _schoolName.text = peek.schoolName!;
        _kind = peek.schoolKind ?? _kind;
        if ((peek.address ?? '').isNotEmpty) _address.text = peek.address!;
        if ((peek.phone ?? '').isNotEmpty) _phone.text = peek.phone!;
        _dayStart = peek.dayStart ?? _dayStart;
        _dayEnd = peek.dayEnd ?? _dayEnd;
        _lateAfter = peek.lateAfterMinutes ?? _lateAfter;
      }
      if (peek?.adminUsername != null) _adminUser.text = peek!.adminUsername!;
    });
  }

  Future<void> _pickFolder() async {
    final dir = await getDirectoryPath();
    if (dir == null || !mounted) return;
    _backup = SetupPlaces.backupBeside(dir);
    await _useFolder(dir);
  }

  Future<void> _pickBackup() async {
    final dir = await getDirectoryPath();
    if (dir != null && mounted) setState(() => _backup = dir);
  }

  Future<void> _pickExistingFile() async {
    const group = XTypeGroup(
      label: 'SQLite',
      extensions: ['db', 'sqlite', 'sqlite3'],
    );
    final file = await openFile(acceptedTypeGroups: const [group]);
    if (file == null || !mounted) return;
    // مهم: ازمويي چې دا ریښتیا یو SQLite ډیټابیس دی —
    // چې کارن تېروتنې سره کوم بل فایل ونه ټاکي.
    if (!DatabaseFile.isValidSqlite(file.path)) {
      setState(() {
        _existingFile = null;
        _pathError = 'notASqliteFile';
      });
      return;
    }
    _useFile(file.path);
  }

  static final _clock = RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$');

  /// د دې ګام ستونزه؛ `null` = مخته تلای شو.
  bool get _valid => switch (_step) {
    _Step.place => _openExisting ? _existingFile != null : _folder != null,
    _Step.school =>
      _schoolName.text.trim().isNotEmpty &&
          _clock.hasMatch(_dayStart) &&
          _clock.hasMatch(_dayEnd),
    _Step.admin =>
      _adminName.text.trim().isNotEmpty &&
          _adminUser.text.trim().length >= 3 &&
          _adminPass.text.length >= 8 &&
          _adminPass.text == _adminPass2.text,
    _ => true,
  };

  void _next() {
    final i = _steps.indexOf(_step);
    if (i == _steps.length - 1) {
      _finish();
    } else {
      setState(() => _step = _steps[i + 1]);
    }
  }

  void _back() {
    final i = _steps.indexOf(_step);
    setState(() => _step = i == 0 ? _Step.intro : _steps[i - 1]);
  }

  Future<void> _finish() async {
    setState(() {
      _submitting = true;
      _failure = null;
    });
    try {
      final code = await widget.onComplete(
        SetupResult(
          databasePath: _openExisting
              ? _existingFile!
              : p.join(_folder!, DatabaseFile.fileName),
          backupPath: _backup,
          openedExisting: _openExisting,
          schoolName: _schoolName.text.trim(),
          schoolKind: _kind,
          address: _address.text.trim().isEmpty ? null : _address.text.trim(),
          phone: Numerals.stored(_phone.text),
          calendar: _calendar,
          dayStart: _dayStart,
          dayEnd: _dayEnd,
          lateAfterMinutes: _lateAfter,
          adminFullName: _adminName.text.trim(),
          adminUsername: _adminUser.text.trim(),
          adminPassword: _adminPass.text,
        ),
      );
      if (!mounted) return;
      if (code == null) {
        widget.onDone();
      } else {
        setState(() {
          _submitting = false;
          _recoveryCode = code;
          _step = _Step.done;
        });
      }
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _failure = tr('ډیټابیس جوړ نه شو: {0}', [e]);
      });
    }
  }

  // ═════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final middle = _step != _Step.intro && _step != _Step.done;
    return WelcomeFrame(
      themeMode: widget.themeMode,
      onThemeChanged: widget.onThemeChanged,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (middle) ...[
            const SizedBox(height: 14),
            _StepRail(steps: _steps, current: _step),
            const SizedBox(height: 26),
          ],
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: AnimatedSwitcher(
                duration: AppMotion.normal,
                switchInCurve: AppMotion.standard,
                child: KeyedSubtree(
                  key: ValueKey(_step),
                  child: switch (_step) {
                    _Step.intro => _intro(),
                    _Step.place => _place(),
                    _Step.school => _school(),
                    _Step.admin => _admin(),
                    _Step.done => _done(),
                  },
                ),
              ),
            ),
          ),
          if (_failure != null) ...[
            const SizedBox(height: 14),
            _Banner(
              color: AppColors.danger,
              icon: Icons.error_outline_rounded,
              text: _failure!,
            ),
          ],
          if (middle) ...[const SizedBox(height: 22), _buttons()],
        ],
      ),
    );
  }

  Widget _buttons() {
    final s = S.of(context);
    final last = _step == _steps.last;
    return Row(
      children: [
        TextButton(onPressed: _submitting ? null : _back, child: Text(s.back)),
        const Spacer(),
        SizedBox(
          height: 46,
          child: FilledButton(
            onPressed: _valid && !_submitting ? _next : null,
            child: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(last ? s.finish : s.next),
                  ),
          ),
        ),
      ],
    );
  }

  // ── معرفي ───────────────────────────────────────────────

  Widget _intro() {
    final pal = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SchoolMark(size: 62),
        const SizedBox(height: 26),
        Text(
          S.of(context).welcome,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            height: 1.35,
            color: pal.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tr('د ښوونځي او مدرسې ټول کارونه په یوه پروګرام کې — بې انټرنټه هم.'),
          style: TextStyle(fontSize: 15, height: 1.8, color: pal.inkSoft),
        ),
        const SizedBox(height: 24),
        for (final (icon, text) in [
          (
            Icons.timer_outlined,
            tr('درې لنډ ګامونه: ځای، ښوونځی، ستاسو حساب.'),
          ),
          (
            Icons.shield_outlined,
            tr('معلومات ستاسو په خپل کمپیوټر کې پاتې کېږي.'),
          ),
          (
            Icons.menu_book_outlined,
            tr('ټولګي، مضامین او فیسونه لا دمخه چمتو دي — یوازې سم يې کړئ.'),
          ),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(icon, size: 19, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(fontSize: 13.5, color: pal.inkSoft),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 30),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed: () => setState(() => _step = _Step.place),
                icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                label: Text(tr('راځئ پیل يې کړو')),
              ),
            ),
            SizedBox(
              height: 50,
              child: OutlinedButton(
                onPressed: () => setState(() {
                  _openExisting = true;
                  _step = _Step.place;
                }),
                child: Text(tr('موجود ډیټابیس لرم')),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── ځای ─────────────────────────────────────────────────

  Widget _place() {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepHeader(
          title: tr('معلومات چېرته وساتل شي؟'),
          subtitle: tr(
            'ټول ښوونځی په یوه فایل کې دی. یو ښه ځای مو درته ټاکلی — که نه پوهېږئ، همداسې يې پرېږدئ.',
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: _ChoiceTile(
                selected: !_openExisting,
                icon: Icons.auto_awesome_rounded,
                label: tr('نوی پیل'),
                color: AppColors.primary,
                onTap: () => setState(() {
                  _openExisting = false;
                  _pathError = null;
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ChoiceTile(
                selected: _openExisting,
                icon: Icons.folder_open_rounded,
                label: s.openExisting,
                color: AppColors.info,
                onTap: () => setState(() {
                  _openExisting = true;
                  _pathError = null;
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_openExisting) ..._existing() else ..._fresh(),
        if (_pathError != null) ...[
          const SizedBox(height: 12),
          _Banner(
            color: AppColors.danger,
            icon: Icons.error_outline_rounded,
            text: _pathError == 'notASqliteFile'
                ? tr('دا فایل د SQLite ډیټابیس نه دی.')
                : s.errorFor(_pathError!),
          ),
        ],
      ],
    );
  }

  List<Widget> _fresh() => [
    _PathCard(
      icon: Icons.storage_rounded,
      color: AppColors.primary,
      title: tr('د معلوماتو ځای'),
      path: _folder,
      note: _freeBytes == null
          ? null
          : '${S.of(context).freeSpace}: ${_formatBytes(_freeBytes!)}',
      busy: _checking,
      action: tr('بل ځای'),
      onAction: _pickFolder,
    ),
    const SizedBox(height: 10),
    _backupCard(),
  ];

  Widget _backupCard() => _PathCard(
    icon: Icons.inventory_2_rounded,
    color: AppColors.success,
    title: tr('ورځنی بیک‌اپ'),
    path: _backup,
    note: tr('هره ورځ یو ځل، پخپله. که USB لرئ، هغه وټاکئ.'),
    busy: false,
    action: tr('بل ځای'),
    onAction: _pickBackup,
  );

  List<Widget> _existing() {
    final s = S.of(context);
    final pal = context.palette;
    final peek = _peek;
    if (_existingFile == null) {
      return [
        _PathCard(
          icon: Icons.folder_open_rounded,
          color: AppColors.info,
          title: tr('د ډیټابیس فایل'),
          path: null,
          note: tr('معمولاً «school.db» نومېږي.'),
          busy: false,
          action: s.browse,
          onAction: _pickExistingFile,
        ),
      ];
    }
    return [
      _PathCard(
        icon: Icons.check_circle_rounded,
        color: AppColors.success,
        title: tr('ډیټابیس وموندل شو'),
        path: _existingFile,
        busy: false,
        action: s.browse,
        onAction: _pickExistingFile,
        // **هغه څه چې ډیټابیس پخپله راوویل** — کارن باید وویني چې سم
        // فایل يې ټاکلی.
        child: peek == null
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (peek.hasSchool)
                        _PeekChip(
                          icon: Icons.account_balance_rounded,
                          text: peek.schoolName!,
                        ),
                      _PeekChip(
                        icon: Icons.category_rounded,
                        text: peek.schoolKind == 'madrasa'
                            ? tr('مدرسه')
                            : tr('ښوونځی'),
                      ),
                      if (peek.studentCount > 0)
                        _PeekChip(
                          icon: Icons.school_rounded,
                          text: tr('{0} شاګردان', [
                            s.locale.num(peek.studentCount),
                          ]),
                        ),
                      if (peek.hasUsers)
                        _PeekChip(
                          icon: Icons.people_alt_rounded,
                          text: tr('{0} کاروونکي', [
                            s.locale.num(peek.userCount),
                          ]),
                        ),
                    ],
                  ),
                  if (peek.hasUsers) ...[
                    const SizedBox(height: 9),
                    Text(
                      tr(
                        'د مدیر ګام پرېښودل کېږي — له خپل پخواني نوم او پاسورډ سره ننوځئ{0}.',
                        [
                          peek.adminUsername == null
                              ? ''
                              : ' («${peek.adminUsername}»)',
                        ],
                      ),
                      style: TextStyle(fontSize: 11.5, color: pal.inkSoft),
                    ),
                  ],
                ],
              ),
      ),
      const SizedBox(height: 10),
      _backupCard(),
    ];
  }

  // ── ښوونځی ──────────────────────────────────────────────

  Widget _school() {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepHeader(
          title: s.stepSchool,
          subtitle: tr('دا نوم پر کارتونو، رسیدونو او رپوټونو چاپېږي.'),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _schoolName,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: tr('د ښوونځي یا مدرسې نوم'),
            prefixIcon: const Icon(Icons.account_balance_rounded, size: 19),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final (i, (k, icon, label)) in [
              ('school', Icons.school_rounded, s.kindSchool),
              ('madrasa', Icons.auto_stories_rounded, s.kindMadrasa),
              ('both', Icons.join_full_rounded, s.kindBoth),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: _ChoiceTile(
                  selected: _kind == k,
                  icon: icon,
                  label: label,
                  color: AppColors.primary,
                  onTap: () => setState(() => _kind = k),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _Dropdown<String>(
                label: tr('کلیز'),
                value: _calendar,
                items: {
                  'jalali': tr('هجري شمسي'),
                  'hijri': tr('هجري قمري'),
                  'gregorian': tr('میلادي'),
                },
                onChanged: (v) => setState(() => _calendar = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _phone,
                decoration: InputDecoration(labelText: s.phone),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _address,
          decoration: InputDecoration(labelText: s.address),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _TimeField(
                label: s.dayStart,
                value: _dayStart,
                onChanged: (v) => setState(() => _dayStart = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _TimeField(
                label: s.dayEnd,
                value: _dayEnd,
                onChanged: (v) => setState(() => _dayEnd = v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Dropdown<int>(
                label: tr('ناوخته'),
                value: _lateAfter,
                items: {
                  for (final m in {
                    5,
                    10,
                    15,
                    20,
                    30,
                    _lateAfter,
                  }.toList()..sort())
                    m: tr('{0} دقیقې', [s.locale.num(m)]),
                },
                onChanged: (v) => setState(() => _lateAfter = v),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── مدیر ────────────────────────────────────────────────

  Widget _admin() {
    final s = S.of(context);
    void changed(String _) => setState(() {});
    final short = _adminPass.text.isNotEmpty && _adminPass.text.length < 8;
    final other =
        _adminPass2.text.isNotEmpty && _adminPass2.text != _adminPass.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepHeader(
          title: s.stepAdmin,
          subtitle: tr(
            'له دې حساب سره هره ورځ ننوځئ. د استادانو حسابونه وروسته جوړولی شئ.',
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _adminName,
          autofocus: true,
          onChanged: changed,
          decoration: InputDecoration(
            labelText: s.fullName,
            prefixIcon: const Icon(Icons.badge_outlined, size: 19),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _adminUser,
          onChanged: changed,
          decoration: InputDecoration(
            labelText: s.username,
            prefixIcon: const Icon(Icons.person_outline_rounded, size: 19),
          ),
        ),
        const SizedBox(height: 14),
        PasswordBox(
          controller: _adminPass,
          label: s.password,
          newPassword: true,
          onChanged: changed,
        ),
        const SizedBox(height: 14),
        PasswordBox(
          controller: _adminPass2,
          label: s.passwordAgain,
          newPassword: true,
          onChanged: changed,
          onSubmitted: () => _valid ? _next() : null,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final (ok, bad, text) in [
              (_adminPass.text.length >= 8, short, tr('لږ تر لږه ۸ توري')),
              (
                _adminPass.text.isNotEmpty &&
                    _adminPass.text == _adminPass2.text,
                other,
                tr('دواړه یو شان'),
              ),
            ])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 18),
                child: _Rule(text: text, ok: ok, bad: bad),
              ),
          ],
        ),
      ],
    );
  }

  // ── چمتو ────────────────────────────────────────────────

  Widget _done() {
    final s = S.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: Icon(
            Icons.check_circle_rounded,
            size: 58,
            color: AppColors.success,
          ),
        ),
        const SizedBox(height: 16),
        _StepHeader(title: s.setupDone, subtitle: s.setupDoneSub),
        const SizedBox(height: 22),
        RecoveryCodeBox(
          code: _recoveryCode!,
          schoolName: _schoolName.text.trim(),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 50,
          child: FilledButton(
            onPressed: widget.onDone,
            child: Text(tr('کوډ مې وساته — ننوتلو ته')),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  کوچنۍ ټوټې
// ═══════════════════════════════════════════════════════════

String _formatBytes(int b) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = b.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return ltrText('${appLocale.num(v.toStringAsFixed(0))} ${units[i]}');
}

/// د ګامونو کرښه: چېرته یاست، او څو پاتې دي.
class _StepRail extends StatelessWidget {
  final List<_Step> steps;
  final _Step current;
  const _StepRail({required this.steps, required this.current});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final at = steps.indexOf(current);
    String label(_Step s) => switch (s) {
      _Step.place => tr('ځای'),
      _Step.school => tr('ښوونځی'),
      _ => tr('مدیر'),
    };
    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0)
            Expanded(
              child: AnimatedContainer(
                duration: AppMotion.normal,
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: i <= at ? AppColors.primary : p.line,
              ),
            ),
          AnimatedContainer(
            duration: AppMotion.normal,
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: i <= at ? AppColors.primary : p.surfaceAlt,
              shape: BoxShape.circle,
            ),
            child: i < at
                ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                : Text(
                    appLocale.num(i + 1),
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: i == at ? Colors.white : p.muted,
                    ),
                  ),
          ),
          const SizedBox(width: 9),
          Text(
            label(steps[i]),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: i == at ? FontWeight.w800 : FontWeight.w500,
              color: i == at ? p.ink : p.muted,
            ),
          ),
        ],
      ],
    );
  }
}

class _StepHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  const _StepHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: p.ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.8),
        ),
      ],
    );
  }
}

/// یو ځای پر ډیسک: څه دی، چېرته دی، او د بدلولو تڼۍ.
class _PathCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? path;
  final String? note;
  final bool busy;
  final String action;
  final VoidCallback onAction;
  final Widget? child;

  const _PathCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.path,
    required this.busy,
    required this.action,
    required this.onAction,
    this.note,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 19, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    if (path != null)
                      Text(
                        ltrText(path!),
                        style: TextStyle(fontSize: 12, color: p.inkSoft),
                      ),
                    if (note != null)
                      Text(
                        note!,
                        style: TextStyle(fontSize: 11.5, color: p.muted),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                TextButton(onPressed: onAction, child: Text(action)),
            ],
          ),
          if (child != null) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: p.line),
            const SizedBox(height: 10),
            child!,
          ],
        ],
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ChoiceTile({
    required this.selected,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: AppMotion.standard,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.09) : p.surface,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(
              color: selected ? color : p.line,
              width: selected ? 1.7 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 23, color: selected ? color : p.muted),
              const SizedBox(height: 7),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? color : p.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  final String text;
  final bool ok;
  final bool bad;
  const _Rule({required this.text, required this.ok, required this.bad});

  @override
  Widget build(BuildContext context) {
    final color = ok
        ? AppColors.success
        : bad
        ? AppColors.warning
        : context.palette.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          ok ? Icons.check_circle_rounded : Icons.circle_outlined,
          size: 15,
          color: color,
        ),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String text;
  const _Banner({required this.color, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 12.5, color: color)),
          ),
        ],
      ),
    );
  }
}

class _Dropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  const _Dropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final e in items.entries)
          DropdownMenuItem(value: e.key, child: Text(e.value)),
      ],
      onChanged: (v) => v == null ? null : onChanged(v),
    );
  }
}

/// ساعت — له ټاکونکي، نه لیکل: «7.5» یا «۷ بجې» باید هېڅ ثبت نشي.
class _TimeField extends StatelessWidget {
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  const _TimeField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  Future<void> _pick(BuildContext context) async {
    final parts = value.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.first) ?? 7,
        minute: int.tryParse(parts.last) ?? 30,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t == null) return;
    String two(int n) => n.toString().padLeft(2, '0');
    onChanged('${two(t.hour)}:${two(t.minute)}');
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      onTap: () => _pick(context),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.schedule_rounded, size: 17),
        ),
        child: Text(
          appLocale.serial(value),
          style: TextStyle(fontSize: 14, color: context.palette.ink),
        ),
      ),
    );
  }
}

/// یوه وړه نښه — هغه څه چې له موجود ډیټابیسه ولوستل شول.
class _PeekChip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _PeekChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.success),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: p.inkSoft,
            ),
          ),
        ],
      ),
    );
  }
}

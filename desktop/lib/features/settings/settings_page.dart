import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import '../../core/utils/photo_image.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/utils/calendars.dart';
import '../../core/config/app_config.dart';
import '../../core/platform/system_bridge.dart';
import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/photo_store.dart';
import '../../data/db/backup.dart';
import '../../data/db/safety.dart';
import '../../data/db/database.dart';
import 'health_card.dart';
import '../../core/widgets/panel.dart';
import '../../data/repositories/academic_repository.dart';
import '../../data/repositories/device_repository.dart';
import '../../data/repositories/user_repository.dart' show Perm, roleLabel;
import '../../server/local_server.dart';
import '../auth/auth_service.dart';
import '../../core/l10n/tr.dart';

/// د تنظیماتو پاڼه.
///
/// **د څلورم پړاو زړه دلته دی:** «اړیکه» برخه. هلته مدیر سرور
/// چالانوي، د تړلو کوډ جوړوي، او ګوري چې کوم تلیفونونه تړل شوي دي.
class SettingsPage extends StatefulWidget {
  final AppDatabase db;
  final DeviceRepository devices;
  final LocalServer server;
  final Session session;
  final AppConfig config;
  final ValueChanged<AppConfig> onConfigChanged;

  /// `null` یا ناملاتړ (لینکس) = د ویندوز کارت نه ښکاري.
  final SystemBridge? system;
  final String schoolName;

  /// کومه برخه ښکاري: `general` | `school` | `database` | `network`.
  ///
  /// **ولې له لارې راځي او نه دننه tab؟** ځکه چې فرعي سایډبار لا
  /// دمخه څلور برخې ښيي. که پاڼې خپل tabونه هم لرل، کارن به دوه
  /// ځله ټاکنه کوله — یو ځل کیڼ خوا، بیا پورته — او دواړه به یو
  /// بل سره نه سمېدل.
  final String section;

  /// د ښوونځي معلومات سمول — که `null` وي، یوازې لوستل.
  final AcademicRepository? academic;

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeChanged;

  /// کله چې د ښوونځي نوم بدل شي — چوکاټ يې پورته کرښه تازه کوي.
  final VoidCallback? onSchoolChanged;

  /// د شبکې د پتو لټون. تلواله `LocalServer.lanEndpoints` ده؛
  /// ازموینه يې بدلوي، ځکه چې ریښتیني I/O د ویجیټ ازموینې دننه
  /// نه پای ته رسېږي.
  final Future<List<LanEndpoint>> Function(int port)? lanLookup;

  /// له بیک‌اپه بېرته راوستل او بل ډیټابیس پرانیستل. پروګرام خپله
  /// ډیټابیس تړي او بیا يې پرانیزي؛ دلته یوازې پوښتنه کېږي.
  final ValueChanged<String>? onRestore;
  final ValueChanged<String>? onOpenDatabase;

  const SettingsPage({
    super.key,
    required this.db,
    required this.devices,
    required this.server,
    required this.session,
    required this.config,
    required this.onConfigChanged,
    this.system,
    required this.schoolName,
    this.section = 'network',
    this.academic,
    this.themeMode = ThemeMode.light,
    this.onThemeChanged,
    this.onSchoolChanged,
    this.lanLookup,
    this.onRestore,
    this.onOpenDatabase,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  List<Device> _devices = const [];
  List<PairingCode> _codes = const [];
  List<LanEndpoint> _endpoints = const [];
  List<Guardian> _guardians = const [];
  List<BackupFile> _backups = const [];
  bool _loading = true;
  bool _autostart = false;
  bool _busy = false;

  School? _school;
  final _schoolNameCtrl = TextEditingController();
  final _schoolNameEnCtrl = TextEditingController();
  final _schoolAddressCtrl = TextEditingController();
  final _schoolPhoneCtrl = TextEditingController();
  final _schoolEmailCtrl = TextEditingController();
  String? _logoPath;
  Timer? _schoolTimer;

  /// `true` = «وساتل شو» وښیه؛ `null` = هېڅ.
  bool? _schoolSaved;

  @override
  void dispose() {
    // که کارن د لیکلو پر مهال پاڼه پرېږدي، وروستي توري مه بایله.
    if (_schoolTimer?.isActive ?? false) _saveSchool();
    for (final c in [
      _schoolNameCtrl,
      _schoolNameEnCtrl,
      _schoolAddressCtrl,
      _schoolPhoneCtrl,
      _schoolEmailCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final devices = await widget.devices.list();
    final codes = await widget.devices.activeCodes();
    final port = widget.server.port ?? LocalServer.defaultPort;
    final endpoints = await (widget.lanLookup == null
        ? LocalServer.lanEndpoints(port: port)
        : widget.lanLookup!(port));
    final guardians = await (widget.db.select(
      widget.db.guardians,
    )..limit(500)).get();
    final backups = widget.config.backupPath == null
        ? const <BackupFile>[]
        : await DatabaseBackup.list(widget.config.backupPath!);
    final school = await widget.academic?.school();
    final autostart = await widget.system?.autostart() ?? false;

    if (!mounted) return;
    _autostart = autostart;
    if (school != null) {
      _school = school;
      _schoolNameCtrl.text = school.name;
      _schoolNameEnCtrl.text = school.nameEn ?? '';
      _schoolAddressCtrl.text = school.address ?? '';
      _schoolPhoneCtrl.text = school.phone ?? '';
      _schoolEmailCtrl.text = school.email ?? '';
      _logoPath = school.logoPath;
    }
    setState(() {
      _devices = devices;
      _codes = codes;
      _endpoints = endpoints;
      _guardians = guardians;
      _backups = backups;
      _loading = false;
    });
  }

  /// د ویندوز فایروال قاعده په اداري اجازې سره ځغلوي.
  ///
  /// **ولې پخپله نه؟** ځکه چې دا د سیسټم بدلون دی — کارن باید
  /// د ویندوز پوښتنې (UAC) ته «هو» ووايي. زه يې پرته له پوښتنې
  /// نه کوم.
  Future<void> _addFirewallRule() async {
    if (!Platform.isWindows) return;
    setState(() => _busy = true);
    try {
      final r = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        "Start-Process cmd -ArgumentList '/c ${widget.server.firewallCommand()}'"
            ' -Verb RunAs -Wait',
      ]);
      if (!mounted) return;
      final ok = r.exitCode == 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 560,
          backgroundColor: ok ? AppColors.success : AppColors.danger,
          content: Text(
            ok
                ? tr(
                    'د فایروال قاعده زیاته شوه. اوس په تلیفون کې بیا هڅه وکړئ.',
                  )
                : tr(
                    'قاعده زیاته نه شوه. بلنه کاپي کړئ او په «Command Prompt (Administrator)» کې يې وځغلوئ.',
                  ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickLogo() async {
    final group = XTypeGroup(
      label: tr('انځورونه'),
      extensions: const ['png', 'jpg', 'jpeg'],
    );
    final file = await openFile(acceptedTypeGroups: [group]);
    if (file == null || !mounted) return;
    // **کاپي، نه تړاو.** که يې یوازې پته ساتلې وای، د USB له ایستلو
    // وروسته به له هر رسید او کارت څخه لوګو ورکه وه.
    final db = widget.config.databasePath;
    final path = db == null
        ? file.path
        : await PhotoStore(db).saveLogo(File(file.path));
    if (!mounted) return;
    setState(() => _logoPath = path);
    await _saveSchool();
  }

  /// **پخپله ساتل** — د لیکلو له درېدو نیمه ثانیه وروسته. تڼۍ نشته، نو
  /// هېڅ بدلون د «ثبت» له هېرولو نه ورکېږي.
  void _touchSchool() {
    _schoolTimer?.cancel();
    setState(() => _schoolSaved = null);
    _schoolTimer = Timer(const Duration(milliseconds: 600), _saveSchool);
  }

  Future<void> _saveSchool() async {
    _schoolTimer?.cancel();
    _schoolTimer = null;
    final academic = widget.academic;
    final name = _schoolNameCtrl.text.trim();
    // تش نوم نه ساتل کېږي؛ د ډګر لاندې يې وایو.
    if (academic == null || name.isEmpty) return;

    String? nn(TextEditingController c) {
      final v = c.text.trim();
      return v.isEmpty ? null : v;
    }

    // تلیفون تل لاتیني — که ختیځې شمېرې ولیکل شي، د لټون او د SMS
    // لپاره به بې‌ګټې و.
    final phone = nn(_schoolPhoneCtrl);
    await academic.updateSchool(
      name: name,
      nameEn: nn(_schoolNameEnCtrl),
      address: nn(_schoolAddressCtrl),
      phone: phone == null ? null : Numerals.toLatin(phone),
      email: nn(_schoolEmailCtrl),
      logoPath: _logoPath,
    );
    widget.onSchoolChanged?.call();
    if (mounted) setState(() => _schoolSaved = true);
  }

  Future<void> _setWeekend(int day, bool off) async {
    final academic = widget.academic;
    if (academic == null) return;
    final days = weekendSet(_school?.weekendDays);
    off ? days.add(day) : days.remove(day);
    // اوه واړه ورځې رخصتي = هېڅ درس نشته؛ دا تل د غلطۍ کېکاږنه ده.
    if (days.length == 7) return;
    await academic.setWeekend(days);
    final school = await academic.school();
    if (mounted) setState(() => _school = school);
  }

  /// د بیک‌اپ پوښۍ ټاکل — USB، د شبکې ډرایو، یا هر ځای.
  Future<void> _pickBackupDir() async {
    final dir = await getDirectoryPath();
    if (dir == null || !mounted) return;
    widget.onConfigChanged(widget.config.copyWith(backupPath: dir));
    // د تنظیماتو بدلون د پورته له لارې راځي، نو یوازې لیست تازه کوو.
    final backups = await DatabaseBackup.list(dir);
    if (mounted) setState(() => _backups = backups);
  }

  Future<void> _backupNow() async {
    final dir = widget.config.backupPath;
    final dbPath = widget.config.databasePath;
    if (dir == null || dbPath == null) {
      _say(tr('لومړی د بیک‌اپ ځای وټاکئ.'), AppColors.warning);
      return;
    }

    setState(() => _busy = true);
    final result = await DatabaseBackup.create(
      db: widget.db,
      databasePath: dbPath,
      targetDir: dir,
    );
    await DatabaseBackup.prune(dir);
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
    if (!mounted) return;

    switch (result) {
      case BackupOk(file: final f):
        _say(
          tr('بیک‌اپ واخیستل شو — {0}', [
            S.of(context).locale.num(_stamp(f.takenAt)),
          ]),
          AppColors.success,
        );
      case BackupFailed(reason: final r):
        _say(tr('بیک‌اپ ونه شو: {0}', [r]), AppColors.danger);
    }
  }

  /// ټول ډیټابیس (کاروونکي هم) بدلوي — یوازې مدیر.
  bool get _canSwap =>
      widget.session.isAdmin &&
      widget.onRestore != null &&
      widget.onOpenDatabase != null;

  static const _dbFiles = XTypeGroup(
    label: 'SQLite',
    extensions: ['db', 'sqlite', 'sqlite3'],
  );

  Future<void> _restoreFromFile() async {
    final f = await openFile(acceptedTypeGroups: const [_dbFiles]);
    if (f != null && mounted) await _confirmSwap(f.path, restore: true);
  }

  Future<void> _openOther() async {
    final f = await openFile(acceptedTypeGroups: const [_dbFiles]);
    if (f != null && mounted) await _confirmSwap(f.path, restore: false);
  }

  /// مخکې له بدلون ښیي چې په فایل کې **څه** دي — نوم، شاګردان، وخت.
  Future<void> _confirmSwap(
    String path, {
    required bool restore,
    BackupFile? backup,
  }) async {
    final problem = DatabaseBackup.problemOf(path);
    if (problem != null) {
      _say(problem, AppColors.danger);
      return;
    }
    final peek = DatabaseFile.peek(path)!;
    final now = await widget.db
        .customSelect(
          'SELECT COUNT(*) AS c FROM students WHERE deleted_at IS NULL',
        )
        .getSingle();
    if (!mounted) return;
    final l = S.of(context).locale;
    final about = [
      peek.schoolName!,
      tr('{0} شاګردان{1}', [
        l.num(peek.studentCount),
        restore ? tr(' (اوس {0})', [l.num(now.read<int>('c'))]) : '',
      ]),
      if (backup != null) l.num(_stamp(backup.takenAt)),
    ].join(' · ');
    final ok = await confirmDialog(
      context,
      icon: restore ? Icons.settings_backup_restore_rounded : Icons.storage,
      title: restore ? tr('دا بیک‌اپ بېرته راوړو؟') : tr('دا ډیټابیس پرانیزو؟'),
      detail: restore
          ? tr(
              '{0}\n\nله دې بیک‌اپ وروسته چې هر څه ثبت شوي، له پروګرامه به ووځي. ډاډه اوسئ: د اوسني ډیټابیس یوه کاپي همدا اوس ساتل کېږي.\n\nورپسې به بیا ننوځئ.',
              [about],
            )
          : tr(
              '{0}\n\nاوسنی ډیټابیس په خپل ځای روغ پاتې کېږي — هر وخت ورته بېرته راتلی شئ.\n\nورپسې به د هغه ښوونځي په حساب ننوځئ.',
              [about],
            ),
      yes: restore ? tr('هو، بېرته يې راوړه') : tr('هو، پرانیزه'),
      danger: restore,
    );
    if (!ok) return;
    (restore ? widget.onRestore! : widget.onOpenDatabase!)(path);
  }

  void _say(String text, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 560,
        backgroundColor: color,
        content: Text(text),
      ),
    );
  }

  Future<void> _toggleServer() async {
    setState(() => _busy = true);
    try {
      if (widget.server.isRunning) {
        await widget.server.stop();
      } else {
        await widget.server.start();
      }
      widget.onConfigChanged(
        widget.config.copyWith(serverOn: widget.server.isRunning),
      );
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            width: 520,
            backgroundColor: AppColors.danger,
            content: Text(tr('سرور ونه چالانېد: {0}', [e])),
          ),
        );
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  Future<void> _newCode({required String role, int? guardianId}) async {
    final code = await widget.devices.createCode(
      role: role,
      userId: role == 'manager' ? widget.session.userId : null,
      guardianId: guardianId,
      createdByUserId: widget.session.userId,
    );
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    await _showCode(code);
  }

  Future<void> _showCode(PairingCode code) {
    final p = context.palette;
    final locale = S.of(context).locale;
    final address = _endpoints.isEmpty
        ? tr('د شبکې پته ونه موندل شوه')
        : _endpoints.first.url;

    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        ),
        title: Text(
          tr('د تړلو کوډ'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(vertical: 22),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(AppTheme.radius),
                ),
                child: Center(
                  child: SelectableText(
                    code.code,
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 10,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _KeyValue(label: tr('د سرور پته'), value: address),
              _KeyValue(
                label: tr('تر کومه وخته'),
                value: locale.num(
                  '${code.expiresAt.hour.toString().padLeft(2, '0')}:'
                  '${code.expiresAt.minute.toString().padLeft(2, '0')}',
                ),
              ),
              const SizedBox(height: 14),
              Text(
                tr(
                  'په تلیفون کې اپ پرانیزئ، دا پته او کوډ ولیکئ. کوډ یوازې یو ځل کار کوي او {0} دقیقې وروسته ختمېږي.',
                  [locale.num(DeviceRepository.codeLifetime.inMinutes)],
                ),
                style: TextStyle(fontSize: 12, height: 1.8, color: p.muted),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: '$address\n${code.code}'));
              Navigator.pop(context);
            },
            child: Text(tr('کاپي کړه')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('ښه')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: AnimatedSwitcher(
        duration: AppMotion.fast,
        switchInCurve: AppMotion.standard,
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: [...previous, if (current != null) current],
        ),
        child: KeyedSubtree(
          key: ValueKey(widget.section),
          child: switch (widget.section) {
            'general' => _buildGeneral(p),
            'school' => _buildSchool(p),
            'database' => _buildDatabase(p),
            _ => _buildConnect(p),
          },
        ),
      ),
    );
  }

  // ── عمومي ───────────────────────────────────────────────

  Widget _buildGeneral(AppPalette p) {
    final scope = LocaleScope.of(context);
    final locale = scope.locale;

    return ListView(
      children: [
        _Card(
          title: tr('ژبه'),
          hint: tr(
            'د پروګرام ټول متن او د شمېرو بڼه پرې بدلېږي. ډیټابیس تل لاتیني شمېرې ساتي، نو بدلون پخوانیو معلوماتو ته زیان نه رسوي.',
          ),
          child: SegmentedChoice<AppLocale>(
            value: locale,
            color: AppColors.modSettings,
            options: [
              // هره ژبه په خپل نوم — چې کس يې په هره ژبه کې ومومي.
              for (final l in AppLocale.values)
                (value: l, label: l.label, icon: null),
            ],
            onChanged: scope.setLocale,
          ),
        ),
        const SizedBox(height: 14),
        _Card(
          title: tr('بڼه'),
          hint: tr('تیاره حالت د شپې کار لپاره — سترګې لږ ستړې کوي.'),
          child: SegmentedChoice<ThemeMode>(
            value: widget.themeMode,
            color: AppColors.modSettings,
            options: [
              (
                value: ThemeMode.light,
                label: tr('روښانه'),
                icon: Icons.light_mode_rounded,
              ),
              (
                value: ThemeMode.dark,
                label: tr('تیاره'),
                icon: Icons.dark_mode_rounded,
              ),
              (
                value: ThemeMode.system,
                label: tr('د سیسټم په څېر'),
                icon: Icons.computer_rounded,
              ),
            ],
            onChanged: widget.onThemeChanged ?? (_) {},
          ),
        ),
        const SizedBox(height: 14),
        _Card(
          title: tr('کلیز'),
          hint: tr(
            'نېټې پرې ښودل کېږي. په ډیټابیس کې تل میلادي ساتل کېږي — نو د کلیز بدلول پخوانۍ نېټې نه ګډوډوي.',
          ),
          child: SegmentedChoice<String>(
            value: widget.config.calendar,
            color: AppColors.modSettings,
            options: [
              (value: 'jalali', label: tr('هجري شمسي'), icon: null),
              (value: 'hijri', label: tr('هجري قمري'), icon: null),
              (value: 'gregorian', label: tr('میلادي'), icon: null),
            ],
            onChanged: (v) =>
                widget.onConfigChanged(widget.config.copyWith(calendar: v)),
          ),
        ),
        if (widget.system?.supported ?? false) ...[
          const SizedBox(height: 14),
          _buildWindows(p),
        ],
        const SizedBox(height: 14),
        _Card(
          title: tr('کارن'),
          child: Column(
            children: [
              _KeyValue(label: tr('نوم'), value: widget.session.fullName),
              _KeyValue(label: tr('کارن‌نوم'), value: widget.session.username),
              _KeyValue(
                label: tr('رول'),
                value: roleLabel(widget.session.role),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// د کړکۍ ×، خبرتیا، او له ویندوز سره پیل.
  Widget _buildWindows(AppPalette p) {
    final c = widget.config;
    return _Card(
      title: tr('کله چې کړکۍ وتړئ'),
      hint: tr(
        'که پروګرام شا ته پاتې شي، موبایلونو ته خبرتیاوې رسېږي او بیک‌اپ اخیستل کېږي. د ساعت تر څنګ نښه يې هر وخت بېرته پرانیزي.',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedChoice<CloseAction>(
            value: c.onClose,
            color: AppColors.modSettings,
            options: [
              (
                value: CloseAction.background,
                label: tr('شا ته کار کوي'),
                icon: Icons.mark_chat_unread_rounded,
              ),
              (
                value: CloseAction.exit,
                label: tr('بشپړ بندېږي'),
                icon: Icons.power_off_rounded,
              ),
              (
                value: CloseAction.ask,
                label: tr('هر ځل پوښتنه'),
                icon: Icons.help_outline_rounded,
              ),
            ],
            onChanged: (v) => widget.onConfigChanged(c.copyWith(onClose: v)),
          ),
          const SizedBox(height: 10),
          _Toggle(
            label: tr('د بندېدو پر مهال د ویندوز خبرتیا ښکاره کړه'),
            value: c.closeNotice,
            onChanged: (v) =>
                widget.onConfigChanged(c.copyWith(closeNotice: v)),
          ),
          _Toggle(
            label: tr('کله چې کمپیوټر چالان شي، پروګرام دې هم پیل شي'),
            value: _autostart,
            onChanged: (v) async {
              await widget.system!.setAutostart(v);
              final now = await widget.system!.autostart();
              if (mounted) setState(() => _autostart = now);
            },
          ),
        ],
      ),
    );
  }

  // ── ۱: اړیکه ────────────────────────────────────────────

  Widget _buildConnect(AppPalette p) {
    final locale = S.of(context).locale;
    final running = widget.server.isRunning;

    return ListView(
      children: [
        // ── د سرور حالت ──────────────────────────────────
        _Card(
          child: Row(
            children: [
              AnimatedContainer(
                duration: AppMotion.normal,
                curve: AppMotion.standard,
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: running
                        ? AppColors.gradEmerald
                        : [p.surfaceAlt, p.surfaceAlt],
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  running
                      ? Icons.wifi_tethering_rounded
                      : Icons.wifi_off_rounded,
                  size: 25,
                  color: running ? Colors.white : p.faint,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      running ? tr('سرور روان دی') : tr('سرور ولاړ دی'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      running
                          ? tr(
                              'تلیفونونه چې د ښوونځي Wi-Fi ته وصل وي، کولی شي دې کمپیوټر ته وصل شي. بل ځل چې پروګرام پرانیزئ، سرور پخپله چالانېږي.',
                            )
                          : tr(
                              'تر څو چې سرور ولاړ وي، موبایل اپ نه شي معلومات راښکلی.',
                            ),
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.7,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              FilledButton(
                onPressed: _busy ? null : _toggleServer,
                style: FilledButton.styleFrom(
                  backgroundColor: running
                      ? AppColors.danger
                      : AppColors.success,
                  minimumSize: const Size(126, 44),
                  textStyle: const TextStyle(
                    fontFamily: AppTheme.fontFamily,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                child: Text(running ? tr('ودروه') : tr('چالان کړه')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ── پتې ──────────────────────────────────────────
        _Card(
          title: tr('د شبکې پتې'),
          hint: tr(
            'دا هغه پتې دي چې په تلیفون کې ولیکل شي. که ډېرې وي، هغه وټاکئ چې د ښوونځي له Wi-Fi سره سمون خوري.',
          ),
          child: _endpoints.isEmpty
              ? Text(
                  tr(
                    'هېڅ شبکه ونه موندل شوه — کمپیوټر Wi-Fi یا کیبل ته وصل کړئ.',
                  ),
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.warning,
                  ),
                )
              : Column(
                  children: [
                    for (final e in _endpoints)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Icon(Icons.lan_rounded, size: 16, color: p.muted),
                            const SizedBox(width: 10),
                            SelectableText(
                              e.url,
                              style: AppTheme.tabular(
                                TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: p.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              e.interfaceName,
                              style: TextStyle(fontSize: 11.5, color: p.faint),
                            ),
                            const Spacer(),
                            IconButton(
                              tooltip: tr('کاپي'),
                              icon: Icon(
                                Icons.copy_rounded,
                                size: 15,
                                color: p.muted,
                              ),
                              onPressed: () =>
                                  Clipboard.setData(ClipboardData(text: e.url)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),

        // ── تشخیص ────────────────────────────────────────
        if (running) _buildDiagnostics(p),
        if (running) const SizedBox(height: 14),

        // ── نوی تړاو ─────────────────────────────────────
        _Card(
          title: tr('نوې وسیله وتړئ'),
          hint: tr(
            'د مدیر لپاره یو کوډ، او د هر کور لپاره جلا کوډ. د والدینو کوډ يوازې د هغوی د ماشومانو معلومات ښیي.',
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: () => _newCode(role: 'manager'),
                    icon: const Icon(
                      Icons.admin_panel_settings_rounded,
                      size: 17,
                    ),
                    label: Text(tr('د مدیر کوډ')),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      textStyle: const TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _GuardianPicker(
                      guardians: _guardians,
                      onPicked: (g) =>
                          _newCode(role: 'parent', guardianId: g.id),
                    ),
                  ),
                ],
              ),
              if (_codes.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  tr('ژوندي کوډونه'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.muted,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in _codes)
                      GestureDetector(
                        onTap: () => _showCode(c),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.09),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                c.code,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 2,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                c.role == 'manager' ? tr('مدیر') : tr('والدین'),
                                style: TextStyle(fontSize: 11, color: p.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ── تړل شوي وسایل ────────────────────────────────
        _Card(
          title: tr('تړل شوي وسایل ({0})', [locale.num(_devices.length)]),
          child: _loading
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : _devices.isEmpty
              ? Text(
                  tr('لا هېڅ تلیفون نه دی تړل شوی.'),
                  style: TextStyle(fontSize: 12.5, color: p.muted),
                )
              : Column(
                  children: [
                    for (final d in _devices)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color:
                                    (d.role == 'manager'
                                            ? AppColors.primary
                                            : AppColors.modLeave)
                                        .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                d.role == 'manager'
                                    ? Icons.admin_panel_settings_rounded
                                    : Icons.family_restroom_rounded,
                                size: 17,
                                color: d.role == 'manager'
                                    ? AppColors.primary
                                    : AppColors.modLeave,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    d.name,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: p.ink,
                                    ),
                                  ),
                                  Text(
                                    d.lastSeenAt == null
                                        ? tr('لا نه دی راغلی')
                                        : tr('وروستی ځل: {0}{1}', [
                                            locale.num(_stamp(d.lastSeenAt!)),
                                            d.lastIp == null
                                                ? ''
                                                : '  •  ${d.lastIp}',
                                          ]),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: p.faint,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () async {
                                await widget.devices.revoke(
                                  d.id,
                                  byUserId: widget.session.userId,
                                );
                                await _load();
                              },
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.danger,
                              ),
                              child: Text(
                                tr('باطل کړه'),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  /// **«سرور روان دی» بس نه دی.**
  ///
  /// دا کارت هغه پوښتنه ځواب کوي چې مدیر يې پوښتي: «ولې زما تلیفون
  /// نه وصلېږي؟» — او لومړی ځواب دا دی چې ایا اصلاً څه راغلي که نه.
  Widget _buildDiagnostics(AppPalette p) {
    final locale = S.of(context).locale;
    final stats = widget.server.stats;
    final silent = stats.silent;

    return _Card(
      title: tr('تشخیص'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: (silent ? AppColors.warning : AppColors.success)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  silent
                      ? Icons.help_outline_rounded
                      : Icons.check_circle_rounded,
                  size: 19,
                  color: silent ? AppColors.warning : AppColors.success,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      silent
                          ? tr('لا هېڅ غوښتنه نه ده راغلې')
                          : tr('{0} غوښتنې راغلې', [
                              locale.grouped(stats.requests),
                            ]),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      silent
                          ? tr(
                              'د دې معنا دا ده چې تلیفون تر دې کمپیوټر پورې نه دی رسېدلی — نه دا چې کوډ غلط دی.',
                            )
                          : tr('له {0} وسیلو څخه — شبکه کار کوي.', [
                              locale.num(stats.clientIps.length),
                            ]),
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.7,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('بیا وګوره'),
                onPressed: () => setState(() {}),
                icon: Icon(Icons.refresh_rounded, size: 18, color: p.muted),
              ),
            ],
          ),

          if (silent) ...[
            const SizedBox(height: 18),
            Divider(color: p.line, height: 1),
            const SizedBox(height: 16),
            Text(
              tr('دا درې شیان په ترتیب سره وګورئ'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 12),
            _Step(
              n: 1,
              title: tr('د ویندوز فایروال'),
              body: tr(
                'تر ټولو ډېر ځله همدا لامل دی. ویندوز پرته له پوښتنې د بهرنیو اړیکو مخه نیسي. لاندې تڼۍ يې حل کوي — ویندوز به یوه پوښتنه وکړي، «هو» ورکړئ.',
              ),
            ),
            _Step(
              n: 2,
              title: tr('یوه Wi-Fi، نه دوه'),
              body: tr(
                'کمپیوټر ښايي په کیبل وصل وي او تلیفون په Wi-Fi — دا دوه بېلې شبکې دي. پورته پته وګورئ چې د تلیفون د Wi-Fi پتې سره سمون خوري (لومړي درې برخې يې یو شان وي).',
              ),
            ),
            _Step(
              n: 3,
              title: tr('د راوټر جلاوالی'),
              body: tr(
                'ځینې راوټرونه «AP Isolation» یا «Client Isolation» لري چې د تلیفونونو خبرې اترې بندوي. په راوټر کې يې وګورئ او بند يې کړئ.',
              ),
            ),
            const SizedBox(height: 14),

            if (Platform.isWindows)
              FilledButton.icon(
                onPressed: _busy ? null : _addFirewallRule,
                icon: const Icon(Icons.shield_rounded, size: 17),
                label: Text(tr('د فایروال قاعده زیاته کړه')),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  minimumSize: const Size.fromHeight(44),
                  textStyle: const TextStyle(
                    fontFamily: AppTheme.fontFamily,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Text(
              tr('یا دا بلنه په «Command Prompt (Administrator)» کې وځغلوئ:'),
              style: TextStyle(fontSize: 11.5, color: p.muted),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.surfaceAlt,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(color: p.line),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      widget.server.firewallCommand(),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.6,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: tr('کاپي'),
                    icon: Icon(Icons.copy_rounded, size: 16, color: p.muted),
                    onPressed: () => Clipboard.setData(
                      ClipboardData(text: widget.server.firewallCommand()),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── ۲: ښوونځی ───────────────────────────────────────────

  Widget _buildSchool(AppPalette p) {
    final school = _school;
    final canEdit =
        widget.academic != null &&
        widget.session.permissions.can('settings', Perm.edit);

    return ListView(
      children: [
        _Card(
          title: tr('د ښوونځي پېژندنه'),
          hint: canEdit
              ? tr(
                  'په رپوټونو، کارتونو، رسیدونو او تصدیق پاڼو کې ښکاري. هر بدلون پخپله ساتل کېږي.',
                )
              : tr('د سمولو اجازه نه لرئ.'),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _LogoBox(
                path: _logoPath,
                onPick: canEdit ? _pickLogo : null,
                onClear: canEdit && _logoPath != null
                    ? () {
                        setState(() => _logoPath = null);
                        _saveSchool();
                      }
                    : null,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FieldRow(
                      children: [
                        _field(tr('نوم'), _schoolNameCtrl, canEdit, must: true),
                        _field(tr('انګلیسي نوم'), _schoolNameEnCtrl, canEdit),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _field(tr('پته'), _schoolAddressCtrl, canEdit),
                    const SizedBox(height: 14),
                    FieldRow(
                      children: [
                        _field(tr('تلیفون'), _schoolPhoneCtrl, canEdit),
                        _field(tr('برېښنالیک'), _schoolEmailCtrl, canEdit),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 20,
                      child: _schoolNameCtrl.text.trim().isEmpty
                          ? Text(
                              tr(
                                'نوم نه شي تش پاتې کېدی — تر لیکلو پورې نه ساتل کېږي.',
                              ),
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.danger,
                              ),
                            )
                          : _schoolSaved == true
                          ? Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  size: 15,
                                  color: AppColors.success,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  tr('وساتل شو'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.success,
                                  ),
                                ),
                              ],
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // **ډول نه سمېږي — او ولې يې دلیل هم لیکو.**
        //
        // که یوازې یو غیرفعال ډراپ‌ډاون ښودل کېده، کارن به فکر
        // کاوه چې پروګرام مات دی. دلیل يې پکار دی.
        _Card(
          title: tr('د ښوونځي ډول'),
          hint: tr(
            'ډول نه بدلېږي. په هغه پورې د نصاب جوړښت، د مهالویش بڼه، د درجو نومونه او د حفظ ماډل تړلي دي — بدلول به يې هغه معلومات بې‌ځایه کړل چې لا دمخه ثبت شوي دي. که واقعاً بدلون پکار وي، نوی ډیټابیس جوړ کړئ.',
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.modSettings.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      school?.kind == 'madrasa'
                          ? Icons.mosque_rounded
                          : Icons.account_balance_rounded,
                      size: 17,
                      color: AppColors.modSettings,
                    ),
                    const SizedBox(width: 9),
                    Text(
                      switch (school?.kind) {
                        'madrasa' => tr('مدرسه'),
                        'both' => tr('ښوونځی او مدرسه'),
                        _ => tr('ښوونځی'),
                      },
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.modSettings,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(Icons.lock_rounded, size: 16, color: p.faint),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _Card(
          title: tr('د اونۍ رخصتي'),
          hint: tr(
            'په دې ورځو کې درس او حاضري نشته؛ کلیز او ډاشبورډ هم ترې خبر دي. ټاکل شوې ورځ رخصتي ده.',
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // د افغانستان اونۍ له شنبې پیلېږي.
              for (final d in const [6, 7, 1, 2, 3, 4, 5])
                FilterChip(
                  label: Text(tr(weekdayNames[(d + 1) % 7])),
                  selected: weekendSet(school?.weekendDays).contains(d),
                  onSelected: canEdit ? (on) => _setWeekend(d, on) : null,
                  selectedColor: AppColors.warning.withValues(alpha: 0.18),
                  checkmarkColor: AppColors.warning,
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _Card(
          title: tr('د درس وخت'),
          hint: tr('دا وختونه د مهالویش له تنظیماتو راځي — هلته يې سمولی شئ.'),
          child: Column(
            children: [
              _KeyValue(
                label: tr('پیل'),
                value: S.of(context).locale.num(school?.dayStart ?? '—'),
              ),
              _KeyValue(
                label: tr('پای'),
                value: S.of(context).locale.num(school?.dayEnd ?? '—'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _field(
    String label,
    TextEditingController c,
    bool enabled, {
    bool must = false,
  }) => LabeledField(
    label: label,
    required: must,
    child: TextField(
      controller: c,
      enabled: enabled,
      onChanged: (_) => _touchSchool(),
      decoration: const InputDecoration(isDense: true),
    ),
  );

  // ── ۳: ډیټابیس ──────────────────────────────────────────

  Widget _buildDatabase(AppPalette p) {
    return ListView(
      children: [
        HealthCard(
          db: widget.db,
          by: widget.session.actor,
          canFix: widget.session.permissions.can('settings', Perm.edit),
          around: () => SafetyCheck.run(
            db: widget.db,
            databasePath: widget.config.databasePath,
            backupPath: widget.config.backupPath,
            system: widget.system,
          ),
        ),
        const SizedBox(height: 14),
        _Card(
          title: tr('د ډیټابیس مسیر'),
          hint: tr(
            'دا هغه فایل دی چې ټول معلومات پکې دي. له دې فایل څخه منظم بیک‌اپ واخلئ — که ورک شي، هېڅ نه پاتې کېږي.',
          ),
          child: Row(
            children: [
              Expanded(
                child: SelectableText(
                  widget.config.databasePath ?? '—',
                  // مسیر تل له کیڼ څخه لوستل کېږي؛ نښه پکې نه ږدو، ځکه کارن
                  // يې کاپي کوي.
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.end,
                  style: AppTheme.tabular(
                    TextStyle(fontSize: 12.5, color: p.inkSoft),
                  ),
                ),
              ),
              if (_canSwap) ...[
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _openOther,
                  icon: const Icon(Icons.storage_rounded, size: 17),
                  label: Text(tr('بل ډیټابیس پرانیزه')),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        _Card(
          title: tr('بیک‌اپ'),
          hint: tr(
            'دا هغه یوازینی شی دی چې ستاسو ښوونځی له بشپړ زیان څخه ژغوري. یو ځل د USB یا شبکې پوښۍ وټاکئ — پروګرام به هره ورځ پخپله یو بیک‌اپ اخلي، له انځورونو سره. وروستي {0} ساتل کېږي.',
            [_keepLabel()],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: AlignmentDirectional.centerStart,
                      decoration: BoxDecoration(
                        color: p.surfaceAlt,
                        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                        border: Border.all(color: p.line),
                      ),
                      child: Text(
                        widget.config.backupPath == null
                            ? tr('ځای نه دی ټاکل شوی')
                            : ltrText(widget.config.backupPath!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.tabular(
                          TextStyle(
                            fontSize: 12.5,
                            color: widget.config.backupPath == null
                                ? AppColors.warning
                                : p.inkSoft,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _pickBackupDir,
                    icon: const Icon(Icons.folder_open_rounded, size: 17),
                    label: Text(tr('ځای وټاکه')),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _busy ? null : _backupNow,
                    icon: _busy
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.backup_rounded, size: 17),
                    label: Text(tr('اوس واخله')),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.modSettings,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      textStyle: const TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),

              if (_backups.isEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        tr(
                          'لا هېڅ بیک‌اپ نشته. که د کمپیوټر هارډ خراب شي، ټول معلومات له منځه ځي.',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.7,
                          color: AppColors.warning,
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 16),
                Text(
                  tr('وروستي بیک‌اپونه'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.muted,
                  ),
                ),
                const SizedBox(height: 9),
                for (final b in _backups.take(6))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.inventory_2_rounded,
                          size: 15,
                          color: AppColors.success,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            S.of(context).locale.num(_stamp(b.takenAt)),
                            style: AppTheme.tabular(
                              TextStyle(fontSize: 12, color: p.inkSoft),
                            ),
                          ),
                        ),
                        Text(
                          S.of(context).locale.num(b.sizeLabel),
                          textDirection: TextDirection.ltr,
                          style: AppTheme.tabular(
                            TextStyle(fontSize: 11.5, color: p.faint),
                          ),
                        ),
                        if (_canSwap) ...[
                          const SizedBox(width: 12),
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _confirmSwap(
                                    b.path,
                                    restore: true,
                                    backup: b,
                                  ),
                            icon: const Icon(
                              Icons.settings_backup_restore_rounded,
                              size: 16,
                            ),
                            label: Text(tr('بېرته راوړه')),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
              if (_canSwap) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: _busy ? null : _restoreFromFile,
                    icon: const Icon(Icons.file_open_rounded, size: 17),
                    label: Text(tr('له بل فایله بېرته راوړه')),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _keepLabel() => S.of(context).locale.num(30);

  static String _stamp(DateTime t) =>
      '${calendarDate(t)}'
      ' ${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}';
}

// ═══════════════════════════════════════════════════════════

/// د لوګو خانه — انځور، ټاکل، پاکول.
class _LogoBox extends StatelessWidget {
  final String? path;
  final VoidCallback? onPick;
  final VoidCallback? onClear;

  const _LogoBox({this.path, this.onPick, this.onClear});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // انځور ښايي له ډیسکه ورک شوی وي — نو `errorBuilder` پکار دی،
    // که نه، ټوله پاڼه به سره شوې وه.
    final file = path == null ? null : File(path!);
    final exists = file != null && file.existsSync();

    return Column(
      children: [
        GestureDetector(
          onTap: onPick,
          child: MouseRegion(
            cursor: onPick == null
                ? SystemMouseCursors.basic
                : SystemMouseCursors.click,
            child: Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                color: p.surfaceAlt,
                borderRadius: BorderRadius.circular(AppTheme.radius),
                border: Border.all(color: p.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: exists
                  ? Image(
                      image: sizedPhoto(file, size: 104),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          Icon(Icons.broken_image_rounded, color: p.faint),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_rounded,
                          size: 27,
                          color: p.faint,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tr('لوګو'),
                          style: TextStyle(fontSize: 11.5, color: p.faint),
                        ),
                      ],
                    ),
            ),
          ),
        ),
        if (onClear != null)
          TextButton(
            onPressed: onClear,
            child: Text(
              tr('لرې کړه'),
              style: const TextStyle(fontSize: 11.5, color: AppColors.danger),
            ),
          ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  final String? title;
  final String? hint;
  final Widget child;

  const _Card({this.title, this.hint, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FadeSlideIn(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(AppTheme.radius),
          border: Border.all(color: p.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Text(
                title!,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
              const SizedBox(height: 6),
            ],
            if (hint != null) ...[
              Text(
                hint!,
                style: TextStyle(fontSize: 12, height: 1.75, color: p.muted),
              ),
              const SizedBox(height: 14),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _Toggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => onChanged(!value),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: context.palette.inkSoft),
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    ),
  );
}

class _KeyValue extends StatelessWidget {
  final String label;
  final String value;
  const _KeyValue({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: p.muted),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: p.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// د یوه سرپرست ټاکل — د والدینو د کوډ لپاره.
class _GuardianPicker extends StatelessWidget {
  final List<Guardian> guardians;
  final ValueChanged<Guardian> onPicked;

  const _GuardianPicker({required this.guardians, required this.onPicked});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return PopupMenuButton<Guardian>(
      tooltip: '',
      onSelected: onPicked,
      itemBuilder: (_) => [
        for (final g in guardians.take(60))
          PopupMenuItem(
            value: g,
            child: Text(
              '${g.fullName}${g.phone == null ? '' : '  •  ${g.phone}'}',
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
      ],
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: p.surfaceAlt,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(color: p.line),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.family_restroom_rounded,
              size: 17,
              color: AppColors.modLeave,
            ),
            const SizedBox(width: 9),
            Text(
              guardians.isEmpty
                  ? tr('لا هېڅ سرپرست نشته')
                  : tr('د یوه کور لپاره کوډ جوړ کړه'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: p.inkSoft,
              ),
            ),
            const Spacer(),
            Icon(Icons.expand_more_rounded, size: 17, color: p.muted),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String title;
  final String body;

  const _Step({required this.n, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final locale = S.of(context).locale;

    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Text(
              locale.num(n),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: AppColors.warning,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  body,
                  style: TextStyle(fontSize: 12, height: 1.75, color: p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

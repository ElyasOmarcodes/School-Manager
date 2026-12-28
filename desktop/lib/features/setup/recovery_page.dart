import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../data/db/backup.dart';
import '../../data/db/database.dart';

/// ولې ډیټابیس نه پرانیستل کېږي.
enum DatabaseTrouble { missing, damaged }

/// **ډیټابیس نشته یا خراب دی — لار ښیي، نه «نوی ښوونځی جوړ کړئ».**
///
/// پخوا پروګرام په دې حالت کې بېرته لومړني تنظیماتو ته ته؛ مدیر به ګومان
/// کاوه چې هر څه ورک شول. دلته هر کار د هغه له زیان سره برابر ترتیب شوی:
/// لومړی هغه چې هېڅ نه بدلوي.
class RecoveryPage extends StatefulWidget {
  final String databasePath;
  final String? backupPath;
  final DatabaseTrouble trouble;

  /// بیا هڅه: USB ایښودل شوی، شبکه راغلې…
  final VoidCallback onRetry;
  final ValueChanged<String> onRestore;
  final ValueChanged<String> onOpen;
  final Future<bool> Function() onRepair;

  /// له سره پیل — لومړني تنظیمات.
  final VoidCallback onStartOver;

  const RecoveryPage({
    super.key,
    required this.databasePath,
    required this.backupPath,
    required this.trouble,
    required this.onRetry,
    required this.onRestore,
    required this.onOpen,
    required this.onRepair,
    required this.onStartOver,
  });

  @override
  State<RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<RecoveryPage> {
  List<BackupFile>? _backups;
  bool _busy = false;
  String? _error;

  bool get _damaged => widget.trouble == DatabaseTrouble.damaged;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final dir = widget.backupPath;
    final list = dir == null
        ? const <BackupFile>[]
        : await DatabaseBackup.list(dir);
    if (mounted) setState(() => _backups = list);
  }

  Future<void> _repair() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.onRepair();
    if (!mounted || ok) return;
    setState(() {
      _busy = false;
      _error = tr(
        'فایل پخپله نه شو سمېدلی. اصلي فایل لاس نه دی خوړلی — له لاندې بیک‌اپونو يې بېرته راولئ.',
      );
    });
  }

  Future<void> _pick() async {
    final f = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'SQLite', extensions: ['db', 'sqlite', 'sqlite3']),
      ],
    );
    if (f == null || !mounted) return;
    final problem = DatabaseBackup.problemOf(f.path);
    if (problem != null) {
      setState(() => _error = problem);
    } else {
      widget.onOpen(f.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    final backups = _backups;
    return Scaffold(
      backgroundColor: c.ground,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: FadeSlideIn(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          _damaged
                              ? Icons.healing_rounded
                              : Icons.usb_off_rounded,
                          color: AppColors.warning,
                          size: 27,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _damaged
                                  ? tr('د ډیټابیس فایل زیانمن شوی')
                                  : tr('د ډیټابیس فایل ونه موندل شو'),
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: c.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _damaged
                                  ? tr(
                                      'ښايي برېښنا د لیکلو پر مهال تللې وي. مه وارخطا کېږئ — ډېر ځله هر څه بېرته راځي.',
                                    )
                                  : tr(
                                      'که پر USB یا بل ډرایو و، هغه بېرته وصل کړئ او «بیا هڅه» وکېکاږئ. ستاسو معلومات نه دي پاک شوي.',
                                    ),
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.8,
                                color: c.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              widget.databasePath,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(fontSize: 12, color: c.faint),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      if (_damaged)
                        FilledButton.icon(
                          onPressed: _busy ? null : _repair,
                          icon: _busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.healing_rounded, size: 18),
                          label: Text(tr('پخپله يې سم کړه')),
                        )
                      else
                        FilledButton.icon(
                          onPressed: widget.onRetry,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: Text(tr('بیا هڅه')),
                        ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _pick,
                        icon: const Icon(Icons.folder_open_rounded, size: 18),
                        label: Text(tr('فایل پخپله وښیه')),
                      ),
                    ],
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.7,
                          color: AppColors.danger,
                        ),
                      ),
                    ),
                  const SizedBox(height: 26),
                  Text(
                    tr('یا له بیک‌اپه يې بېرته راولئ'),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (backups != null && backups.isEmpty)
                    Text(
                      widget.backupPath == null ||
                              !Directory(widget.backupPath!).existsSync()
                          ? tr(
                              'د بیک‌اپ پوښۍ هم نه ده وصل. که پر USB وي، ويې نښلوئ.',
                            )
                          : tr('په دې پوښۍ کې بیک‌اپ نشته.'),
                      style: TextStyle(fontSize: 12.5, color: c.muted),
                    ),
                  for (final (i, b) in (backups ?? const []).take(5).indexed)
                    _BackupRow(
                      file: b,
                      newest: i == 0,
                      onTap: _busy ? null : () => widget.onRestore(b.path),
                    ),
                  const SizedBox(height: 22),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: _busy ? null : widget.onStartOver,
                      child: Text(tr('نه، غواړم له سره نوی ښوونځی جوړ کړم')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BackupRow extends StatelessWidget {
  final BackupFile file;
  final bool newest;
  final VoidCallback? onTap;
  const _BackupRow({
    required this.file,
    required this.newest,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    final l = S.of(context).locale;
    final peek = DatabaseFile.peek(file.path);
    final t = file.takenAt;
    final time =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          Icon(
            Icons.inventory_2_rounded,
            size: 20,
            color: newest ? AppColors.success : c.faint,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${context.cal.full(t)} · ${l.num(time)}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
                Text(
                  peek == null
                      ? p.basename(file.path)
                      : [
                          ?peek.schoolName,
                          tr('{0} شاګردان', [l.num(peek.studentCount)]),
                        ].join(' · '),
                  style: TextStyle(fontSize: 12, color: c.muted),
                ),
              ],
            ),
          ),
          FilledButton.tonal(
            onPressed: onTap,
            child: Text(tr('بېرته يې راوړه')),
          ),
        ],
      ),
    );
  }
}

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/photo_store.dart';
import '../../core/widgets/date_field.dart';
import '../../core/widgets/form_kit.dart';
import '../../data/db/database.dart';
import '../../data/repositories/staff_repository.dart' show staffDepartments;
import '../../widgets/data_table_view.dart' show AvatarCell;
import '../students/photo_picker.dart';
import '../../core/l10n/tr.dart';

/// د استاد/کارمند حالت — **یو لیست، د ټول پروګرام لپاره**. (پخوا د
/// کارمندانو فلټر `leave` لټاوه او د استاد فورمې `on_leave` ساته.)
List<({String value, String label, Color? color, IconData? icon})>
get employeeStatuses => [
  (value: 'active', label: tr('فعال'), color: AppColors.success, icon: null),
  (
    value: 'on_leave',
    label: tr('په رخصتۍ'),
    color: AppColors.warning,
    icon: null,
  ),
  (
    value: 'resigned',
    label: tr('استعفا'),
    color: AppColors.modSettings,
    icon: null,
  ),
  (
    value: 'terminated',
    label: tr('ګوښه شوی'),
    color: AppColors.danger,
    icon: null,
  ),
];

/// **د استاد یا کارمند فورمه — یوه فورمه، نوی او سمون دواړه.**
///
/// استاد او کارمند ډېرې ګډې خانې لري (نوم، عکس، تلیفون، معاش، حالت).
/// دوه جلا فورمې معنا دا وه چې یوې کې عکس وي او بلې کې هېر شي — او
/// همداسې شوې هم وه: کارتونو عکس غوښت، خو د اچولو ځای يې نه و.
class EmployeeForm extends StatefulWidget {
  final String employeeNo;
  final PhotoStore? photos;

  final Teacher? teacher;
  final StaffMember? staff;

  /// یو يې ډکېږي: د استاد لپاره [onTeacher]، د کارمند لپاره [onStaff].
  final Future<void> Function(TeachersCompanion)? onTeacher;
  final Future<void> Function(StaffMembersCompanion)? onStaff;

  const EmployeeForm.teacher({
    super.key,
    required this.employeeNo,
    required Future<void> Function(TeachersCompanion) onSave,
    Teacher? existing,
    this.photos,
  }) : teacher = existing,
       onTeacher = onSave,
       staff = null,
       onStaff = null;

  const EmployeeForm.staff({
    super.key,
    required this.employeeNo,
    required Future<void> Function(StaffMembersCompanion) onSave,
    StaffMember? existing,
    this.photos,
  }) : staff = existing,
       onStaff = onSave,
       teacher = null,
       onTeacher = null;

  @override
  State<EmployeeForm> createState() => _EmployeeFormState();
}

class _EmployeeFormState extends State<EmployeeForm> {
  bool get _isTeacher => widget.onTeacher != null;
  bool get _editing => widget.teacher != null || widget.staff != null;

  Teacher? get _t => widget.teacher;
  StaffMember? get _s => widget.staff;

  late final _name = TextEditingController(text: _t?.fullName ?? _s?.fullName);
  late final _father = TextEditingController(text: _t?.fatherName);
  late final _phone = TextEditingController(
    text: Numerals.local(_t?.phone ?? _s?.phone ?? ''),
  );
  late final _email = TextEditingController(text: _t?.email);
  late final _address = TextEditingController(text: _t?.address);
  late final _spec = TextEditingController(
    text: _t?.specialization ?? _s?.jobTitle,
  );
  late final _qual = TextEditingController(text: _t?.qualification);
  late final _salary = TextEditingController(
    text: Numerals.local('${_t?.monthlySalary ?? _s?.monthlySalary ?? ''}'),
  );
  late String _gender = _t?.gender ?? _s?.gender ?? 'male';
  late String _status = _t?.status ?? _s?.status ?? 'active';
  late String _department = _s?.department ?? staffDepartments.first;
  late DateTime? _hired =
      _t?.hiredOn ?? _s?.hiredOn ?? (_editing ? null : appNow());
  late String? _photo = _t?.photoPath ?? _s?.photoPath;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [
      _name,
      _father,
      _phone,
      _email,
      _address,
      _spec,
      _qual,
      _salary,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static String? _v(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _pickPhoto() async {
    final store = widget.photos;
    if (store == null) return;
    final path = await pickStudentPhoto(
      context,
      store: store,
      admissionNo: widget.employeeNo,
    );
    if (path == null) return;
    // فایل همدا اوس بدل شو (او زوړ `.png` ښايي ړنګ شوی وي) — نو پته هم
    // همدا اوس ثبتېږي. که نه، «لغوه» به يې بې‌عکسه پرېښوده.
    if (_t != null) {
      await widget.onTeacher!(TeachersCompanion(photoPath: Value(path)));
    } else if (_s != null) {
      await widget.onStaff!(StaffMembersCompanion(photoPath: Value(path)));
    }
    if (mounted) setState(() => _photo = path);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final job = _spec.text.trim();
    if (name.isEmpty) return setState(() => _error = tr('نوم ولیکئ.'));
    if (!_isTeacher && job.isEmpty) {
      return setState(() => _error = tr('دنده ولیکئ — لکه محاسب یا ساتونکی.'));
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    // شمېرې تل لاتیني ساتل کېږي.
    final phone = Numerals.stored(_phone.text);
    final salary = parseInt(_salary.text);

    if (_isTeacher) {
      await widget.onTeacher!(
        TeachersCompanion(
          employeeNo: _editing
              ? const Value.absent()
              : Value(widget.employeeNo),
          fullName: Value(name),
          fatherName: Value(_v(_father)),
          gender: Value(_gender),
          phone: Value(phone),
          email: Value(_v(_email)),
          address: Value(_v(_address)),
          specialization: Value(_v(_spec)),
          qualification: Value(_v(_qual)),
          monthlySalary: Value(salary),
          status: Value(_status),
          hiredOn: Value(_hired),
          photoPath: Value(_photo),
        ),
      );
    } else {
      await widget.onStaff!(
        StaffMembersCompanion(
          employeeNo: _editing
              ? const Value.absent()
              : Value(widget.employeeNo),
          fullName: Value(name),
          jobTitle: Value(job),
          department: Value(_department),
          gender: Value(_gender),
          phone: Value(phone),
          monthlySalary: Value(salary),
          status: Value(_status),
          hiredOn: Value(_hired),
          photoPath: Value(_photo),
        ),
      );
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = S.of(context).locale;
    final color = _isTeacher ? AppColors.modTeachers : AppColors.modStaff;
    final what = _isTeacher ? tr('استاد') : tr('کارمند');

    final job = LabeledField(
      label: _isTeacher ? tr('تخصص') : tr('دنده'),
      required: !_isTeacher,
      child: TextBox(
        controller: _spec,
        hint: _isTeacher ? tr('لکه فقه، نحو، حفظ') : tr('لکه محاسب، ساتونکی'),
      ),
    );
    final phone = LabeledField(
      label: tr('تلیفون'),
      child: TextBox(controller: _phone, number: true, hint: tr('۰۷…')),
    );
    final hired = LabeledField(
      label: tr('د دندې پیل'),
      child: DateField(
        value: _hired,
        last: appNow().add(const Duration(days: 365)),
        onChanged: (d) => setState(() => _hired = d),
      ),
    );
    final salary = LabeledField(
      label: tr('میاشتنی معاش'),
      child: TextBox(controller: _salary, number: true, suffix: tr('افغانۍ')),
    );

    return AppDialog(
      icon: _isTeacher ? Icons.person_rounded : Icons.badge_rounded,
      color: color,
      title: _editing ? tr('د {0} سمون', [what]) : tr('نوی {0}', [what]),
      hint: tr('نمبر: {0}', [l.serial(widget.employeeNo)]),
      width: 620,
      busy: _busy,
      error: _error,
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _photoBox(color),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LabeledField(
                      label: tr('بشپړ نوم'),
                      required: true,
                      child: TextBox(controller: _name, autofocus: !_editing),
                    ),
                    const SizedBox(height: 14),
                    if (_isTeacher)
                      LabeledField(
                        label: tr('د پلار نوم'),
                        child: TextBox(controller: _father),
                      )
                    else
                      job,
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LabeledField(
            label: tr('جنس'),
            child: ChipChoice<String>(
              value: _gender,
              onChanged: (v) => setState(() => _gender = v),
              options: [
                (value: 'male', label: tr('نارینه'), color: null, icon: null),
                (value: 'female', label: tr('ښځینه'), color: null, icon: null),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_isTeacher) ...[
            FieldRow(
              children: [
                job,
                LabeledField(
                  label: tr('تحصیل'),
                  child: TextBox(
                    controller: _qual,
                    hint: tr('لکه دورة الحدیث'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FieldRow(
              children: [
                phone,
                LabeledField(
                  label: tr('برېښنالیک'),
                  child: TextBox(controller: _email),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: tr('پته'),
              child: TextBox(controller: _address),
            ),
            const SizedBox(height: 14),
            FieldRow(children: [hired, salary]),
          ] else ...[
            LabeledField(
              label: tr('څانګه'),
              child: ChipChoice<String>(
                value: _department,
                onChanged: (v) => setState(() => _department = v),
                options: [
                  for (final d in staffDepartments)
                    (value: d, label: d, color: AppColors.modStaff, icon: null),
                ],
              ),
            ),
            const SizedBox(height: 14),
            FieldRow(children: [phone, salary]),
            const SizedBox(height: 14),
            hired,
          ],
          if (_editing) ...[
            const SizedBox(height: 14),
            LabeledField(
              label: tr('حالت'),
              help: tr('یوازې «فعال» کسان په حاضري، معاش او مهالویش کې راځي.'),
              child: ChipChoice<String>(
                value: _status,
                onChanged: (v) => setState(() => _status = v),
                options: employeeStatuses,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _photoBox(Color color) {
    final p = context.palette;
    final has = AvatarCell.showsPhoto(_photo);
    return Column(
      children: [
        InkWell(
          onTap: widget.photos == null ? null : _pickPhoto,
          borderRadius: BorderRadius.circular(AppTheme.radius),
          child: Container(
            width: 108,
            height: 124,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.surfaceAlt,
              borderRadius: BorderRadius.circular(AppTheme.radius),
              border: Border.all(color: p.line),
            ),
            child: has
                ? AvatarCell(
                    name: _name.text,
                    photoPath: _photo,
                    color: color,
                    size: 100,
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_a_photo_rounded, size: 24, color: p.muted),
                      const SizedBox(height: 7),
                      Text(
                        tr('عکس'),
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ],
                  ),
          ),
        ),
        if (_photo != null)
          TextButton(
            onPressed: () => setState(() => _photo = null),
            child: Text(tr('لرې کول'), style: const TextStyle(fontSize: 11.5)),
          ),
      ],
    );
  }
}

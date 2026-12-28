import 'package:drift/drift.dart';

import '../data/db/database.dart';

enum HomeState { linked, invited, none }

class HomeChild {
  final int id;
  final String name;
  final String? className;
  final int? sectionId;
  const HomeChild(this.id, this.name, this.className, this.sectionId);
}

/// **یو کور** — یو سرپرست او ټول ماشومان يې. یو کوډ، یوه پاڼه، څو تلیفونونه.
class Home {
  /// `null` = د شاګرد سرپرست لا نه دی لیکل شوی؛ د پلار له نومه جوړېږي.
  final int? guardianId;
  final String name;
  final String? relation;
  final String? phone;
  final List<HomeChild> children;
  final int phones;
  final DateTime? lastSeen;

  /// خلاصه بلنه — کله جوړه شوې او تر کله کار کوي.
  final DateTime? invitedAt;

  const Home({
    required this.guardianId,
    required this.name,
    required this.children,
    this.relation,
    this.phone,
    this.phones = 0,
    this.lastSeen,
    this.invitedAt,
  });

  HomeState get state => phones > 0
      ? HomeState.linked
      : invitedAt != null
      ? HomeState.invited
      : HomeState.none;

  String get searchText => [
    name,
    phone ?? '',
    for (final c in children) '${c.name} ${c.className ?? ''}',
  ].join(' ');
}

class HomeRepository {
  final AppDatabase db;
  HomeRepository(this.db);

  /// ټول کورونه چې فعال شاګرد لري، د ټولګي په ترتیب.
  Future<List<Home>> list({required DateTime now}) async {
    final rows = await db
        .customSelect(
          '''
SELECT s.id AS sid, s.first_name, s.last_name, s.father_name,
  gr.name AS grade, se.name AS part, se.id AS section_id, h.*
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.id AND e.is_active = 1
LEFT JOIN sections se ON se.id = e.section_id
LEFT JOIN grades gr ON gr.id = se.grade_id
LEFT JOIN (
  SELECT g.id AS gid, g.full_name, g.phone, g.relation,
    (SELECT COUNT(*) FROM devices d JOIN link_boxes b ON b.id = d.box_id
      WHERE b.guardian_id = g.id AND d.revoked_at IS NULL) AS phones,
    (SELECT MAX(COALESCE(d.last_seen_at, d.paired_at)) FROM devices d
      JOIN link_boxes b ON b.id = d.box_id
      WHERE b.guardian_id = g.id AND d.revoked_at IS NULL) AS seen,
    (SELECT MAX(i.created_at) FROM link_invites i
      JOIN link_boxes b ON b.id = i.box_id
      WHERE b.guardian_id = g.id AND i.expires_at > ?1
        AND i.uses < i.max_uses) AS invited
  FROM guardians g
) h ON h.gid = (
  SELECT sg.guardian_id FROM student_guardians sg
  WHERE sg.student_id = s.id
  ORDER BY EXISTS (
      SELECT 1 FROM devices d JOIN link_boxes b ON b.id = d.box_id
      WHERE b.guardian_id = sg.guardian_id AND d.revoked_at IS NULL
    ) DESC, sg.is_primary DESC, sg.guardian_id
  LIMIT 1
)
WHERE s.deleted_at IS NULL AND s.status = 'active'
ORDER BY gr.sort_order, gr.level, se.name, s.first_name, s.id''',
          variables: [Variable<DateTime>(now)],
          readsFrom: {
            db.students,
            db.enrollments,
            db.sections,
            db.grades,
            db.guardians,
            db.studentGuardians,
            db.devices,
            db.linkBoxes,
            db.linkInvites,
          },
        )
        .get();

    final homes = <Object, Home>{};
    for (final r in rows) {
      final grade = r.readNullable<String>('grade');
      final child = HomeChild(
        r.read<int>('sid'),
        [
          r.read<String>('first_name'),
          ?r.readNullable<String>('last_name'),
        ].where((x) => x.trim().isNotEmpty).join(' '),
        grade == null
            ? null
            : sectionLabel(grade, r.readNullable<String>('part') ?? ''),
        r.readNullable<int>('section_id'),
      );
      final gid = r.readNullable<int>('gid');
      final key = gid ?? 's${child.id}';
      final had = homes[key];
      if (had != null) {
        had.children.add(child);
        continue;
      }
      homes[key] = Home(
        guardianId: gid,
        name: gid == null
            ? r.read<String>('father_name')
            : r.read<String>('full_name'),
        relation: r.readNullable<String>('relation'),
        phone: r.readNullable<String>('phone'),
        children: [child],
        phones: r.readNullable<int>('phones') ?? 0,
        lastSeen: r.readNullable<DateTime>('seen'),
        invitedAt: r.readNullable<DateTime>('invited'),
      );
    }
    return homes.values.toList();
  }

  /// د هر کور سرپرست. هغه شاګرد چې سرپرست نه لري، د پلار نوم يې ثبتېږي —
  /// که نه، دا کور به هېڅکله خبر نه و.
  Future<List<int>> guardiansOf(List<Home> homes) => db.transaction(() async {
    final out = <int>[];
    for (final h in homes) {
      var id = h.guardianId;
      if (id == null) {
        id = await db
            .into(db.guardians)
            .insert(
              GuardiansCompanion.insert(fullName: h.name, relation: 'father'),
            );
        await db
            .into(db.studentGuardians)
            .insert(
              StudentGuardiansCompanion.insert(
                studentId: h.children.first.id,
                guardianId: id,
                isPrimary: const Value(true),
              ),
            );
      }
      out.add(id);
    }
    return out;
  });
}

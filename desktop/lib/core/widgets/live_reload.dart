import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/widgets.dart';

import '../../data/db/database.dart';

/// **ژوندی تازه کېدل — د ټولو پاڼو ګډه قاعده.**
///
/// پخوا یوازې مهالویش د ډیټابیس بدلونونو ته غوږ نیوه. نورې پاڼې به
/// زاړه پاتې کېدې تر څو چې کارن ترې وتلی او بېرته راغلی نه وای — او
/// هغه به ګومان کاوه چې «ثبت ونه شو».
///
/// کارول يې: `with LiveReload<MyPage>`، او په `initState` کې
/// `watchTables(db, [db.students, …], _load)`.
mixin LiveReload<T extends StatefulWidget> on State<T> {
  StreamSubscription<void>? _sub;
  Timer? _debounce;

  void watchTables(
    AppDatabase db,
    List<TableInfo> tables,
    Future<void> Function() reload,
  ) {
    _sub?.cancel();
    _sub = db.tableUpdates(TableUpdateQuery.onAllTables(tables)).listen((_) {
      // سل کرښې په یوه وار کې (ډله‌ییز ثبت) = یو ځل تازه کول، نه سل ځله.
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 60), () {
        if (mounted) unawaited(reload());
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}

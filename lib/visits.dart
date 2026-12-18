import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

typedef RowData = Map<String, Object?>;
typedef Upload = Future<void> Function(RowData visit);

class VisitStore {
  VisitStore(this.db);
  final Database db;

  static Future<VisitStore> open({
    DatabaseFactory? factory,
    String? file,
  }) async {
    final driver = factory ?? databaseFactory;
    final location =
        file ?? path.join(await driver.getDatabasesPath(), 'visits.db');
    final db = await driver.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 2,
        onUpgrade: (db, oldVersion, _) async {
          if (oldVersion < 2) {
            await db.execute('ALTER TABLE visits ADD COLUMN photo TEXT');
          }
        },
        onCreate: (db, _) async {
          await db.execute('''CREATE TABLE visits (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          shop TEXT NOT NULL, outcome TEXT NOT NULL, note TEXT NOT NULL,
          photo TEXT, created INTEGER NOT NULL, synced INTEGER NOT NULL DEFAULT 0
        )''');
          await db.execute('CREATE INDEX visit_time ON visits(created)');
          await db.execute('CREATE INDEX sync_queue ON visits(synced,id)');
          await db.execute(
            'CREATE TABLE stub_inbox (id INTEGER PRIMARY KEY, payload TEXT NOT NULL)',
          );
        },
      ),
    );
    return VisitStore(db);
  }

  Future<int> save(
    String shop,
    String outcome,
    String note,
    DateTime time, {
    File? photo,
  }) async {
    Directory? folder;
    try {
      if (photo != null) {
        folder = await Directory(path.dirname(db.path)).createTemp('shop_');
        final target = File(path.join(folder.path, 'front'));
        final bytes = await photo.readAsBytes();
        if (bytes.isEmpty) throw const FormatException('Empty photo');
        await target.writeAsBytes(bytes, flush: true);
      }
      return await db.insert('visits', {
        'photo': folder == null ? null : path.basename(folder.path),
        'shop': shop,
        'outcome': outcome,
        'note': note,
        'created': time.millisecondsSinceEpoch,
      });
    } catch (_) {
      await folder?.delete(recursive: true);
      rethrow;
    }
  }

  File _photo(String folder) =>
      File(path.join(path.dirname(db.path), folder, 'front'));

  Future<List<RowData>> today(DateTime now) async {
    final rows = await db.query(
      'visits',
      where: 'created >= ? AND created < ?',
      whereArgs: [
        DateTime(now.year, now.month, now.day).millisecondsSinceEpoch,
        DateTime(now.year, now.month, now.day + 1).millisecondsSinceEpoch,
      ],
      orderBy: 'created DESC, id DESC',
    );

    return [
      for (final row in rows)
        {
          ...row,
          if (row['photo'] case final String folder) 'photo': _photo(folder),
        },
    ];
  }

  Future<int> pending() async =>
      Sqflite.firstIntValue(
        await db.rawQuery('SELECT COUNT(*) FROM visits WHERE synced = 0'),
      )!;

  // Replaying after a crash between receipt and acknowledgement is safe.
  Future<void> localEndpoint(RowData visit) async {
    await db.insert('stub_inbox', {
      'id': visit['id'],
      'payload': jsonEncode(visit),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> flush(Upload upload) async {
    var success = true;
    final queue = await db.query('visits', where: 'synced = 0', orderBy: 'id');
    for (final row in queue) {
      try {
        final payload = {...row}..remove('synced');
        if (payload.remove('photo') case final String folder) {
          payload['photoBase64'] = base64Encode(
            await _photo(folder).readAsBytes(),
          );
        }
        await upload(payload).timeout(const Duration(seconds: 10));
      } on _Disconnected {
        break;
      } catch (_) {
        success = false;
        continue;
      }
      await db.update(
        'visits',
        {'synced': 1},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
    return success;
  }
}

class VisitLog extends ChangeNotifier {
  VisitLog(this.store, {this.upload, this.online});
  final VisitStore store;
  final Upload? upload;
  final Future<bool> Function()? online;
  List<RowData> visits = [];
  int pending = 0;
  bool busy = false, offline = false, failed = false, readError = false;
  bool _again = false, _closed = false;
  int _revision = 0;

  void _changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> refresh() async {
    final revision = ++_revision;
    try {
      final rows = await store.today(DateTime.now());
      final count = await store.pending();
      if (revision != _revision) return;
      visits = rows;
      pending = count;
      readError = false;
    } catch (_) {
      if (revision != _revision) return;
      readError = true;
    }
    _changed();
  }

  Future<void> add(
    String shop,
    String outcome,
    String note,
    File? photo,
  ) async {
    await store.save(
      shop.trim(),
      outcome,
      note.trim(),
      DateTime.now(),
      photo: photo,
    );
    await refresh();
    unawaited(sync());
  }

  Future<bool> _connected() async => (await Connectivity().checkConnectivity())
      .any((c) => c != ConnectivityResult.none);

  Future<void> _sendToStub(RowData row) async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!await (online ?? _connected)()) {
      offline = true;
      throw const _Disconnected();
    }
    await store.localEndpoint(row);
  }

  Future<void> sync() async {
    if (_closed) return;
    if (busy) {
      _again = true;
      return;
    }
    busy = true;
    _changed();
    do {
      _again = false;
      try {
        offline =
            !await (online ?? _connected)().timeout(const Duration(seconds: 5));
        failed = !offline && !await store.flush(upload ?? _sendToStub);
      } catch (_) {
        failed = true;
      }
      await refresh();
    } while (_again && !_closed);
    busy = false;
    _changed();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}

class _Disconnected implements Exception {
  const _Disconnected();
}

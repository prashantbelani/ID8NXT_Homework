import 'dart:convert';
import 'dart:io';

import 'package:field_log/main.dart';
import 'package:field_log/visit_form.dart';
import 'package:field_log/visits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('upgrading preserves visits without photos', () async {
    final dir = await Directory.systemTemp.createTemp('field_log_upgrade');
    addTearDown(() => dir.delete(recursive: true));
    final file = '${dir.path}/old.db';
    final previous = await databaseFactoryFfi.openDatabase(
      file,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE visits (id INTEGER PRIMARY KEY, shop TEXT, outcome TEXT, note TEXT, created INTEGER, synced INTEGER DEFAULT 0)',
          );
        },
      ),
    );
    final now = DateTime.now();
    await previous.insert('visits', {
      'shop': 'Original',
      'created': now.millisecondsSinceEpoch,
    });
    await previous.close();
    final store = await VisitStore.open(
      factory: databaseFactoryFfi,
      file: file,
    );
    addTearDown(store.db.close);
    final row = (await store.today(now)).single;
    expect(row['shop'], 'Original');
    expect(row.containsKey('photo'), true);
    expect(row['photo'], isNull);
    expect(await store.pending(), 1);
  });
  test('connection drops in flight and returns on the next retry', () async {
    final store = await VisitStore.open(
      factory: databaseFactoryFfi,
      file: inMemoryDatabasePath,
    );
    addTearDown(store.db.close);
    await store.save('Shop', 'Shop closed', '', DateTime.now());
    var checks = 0;
    final log = VisitLog(store, online: () async => ++checks != 2);
    addTearDown(log.dispose);
    await log.sync();
    expect(log.offline, true);
    expect(log.pending, 1);
    expect(await store.db.query('stub_inbox'), isEmpty);
    await log.sync();
    expect(log.pending, 0);
    expect(await store.db.query('stub_inbox'), hasLength(1));
  });
  test(
    'offline queue survives restart, failure, replay and day rollover',
    () async {
      final dir = await Directory.systemTemp.createTemp('field_log_test');
      Future<VisitStore> open() => VisitStore.open(
        factory: databaseFactoryFfi,
        file: '${dir.path}/test.db',
      );
      var store = await open();
      addTearDown(() async {
        await store.db.close();
        await dir.delete(recursive: true);
      });
      final now = DateTime.now();
      await store.save(
        'Previous',
        'Follow up',
        '',
        DateTime(now.year, now.month, now.day - 1, 23, 59),
      );
      final source = await File(
        '${dir.path}/camera.jpg',
      ).writeAsBytes([1, 2, 3, 4]);
      await store.save(
        'Market',
        'No order',
        'Return Friday',
        now,
        photo: source,
      );
      await source.delete();
      final offline = VisitLog(store, online: () async => false);
      await offline.sync();
      expect(offline.pending, 2);
      expect(offline.visits.single['shop'], 'Market');
      offline.dispose();
      await store.db.close();
      store = await open();
      expect((await store.today(now)).single['note'], 'Return Friday');
      final log = VisitLog(
        store,
        online: () async => true,
        upload: (row) async {
          await store.localEndpoint(row);
          if (row['shop'] == 'Market') throw Exception('lost acknowledgement');
        },
      );
      await log.sync();
      expect(await (log.visits.single['photo'] as File).readAsBytes(), [
        1,
        2,
        3,
        4,
      ]);
      expect(log.failed, true);
      expect(log.pending, 1);
      expect(log.visits.single['synced'], 0);
      log.dispose();
      final retry = VisitLog(store, online: () async => true);
      await retry.sync();
      expect(retry.pending, 0);
      expect(retry.visits.single['synced'], 1);
      expect(await store.db.query('stub_inbox'), hasLength(2));
      final receipt =
          (await store.db.query(
            'stub_inbox',
            where: 'id = ?',
            whereArgs: [retry.visits.single['id']],
          )).single;
      expect(
        jsonDecode(receipt['payload'] as String)['photoBase64'],
        base64Encode([1, 2, 3, 4]),
      );
      retry.dispose();
    },
  );

  testWidgets('validates, preserves input on write error and returns on save', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => Scaffold(
                body: TextButton(
                  onPressed:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => VisitForm(
                                onSave: (shop, outcome, note, photo) async {
                                  expect(
                                    [shop, outcome, note],
                                    ['Market', 'Follow up', 'Friday'],
                                  );
                                  if (attempts++ == 0) {
                                    throw Exception('storage full');
                                  }
                                },
                              ),
                        ),
                      ),
                  child: const Text('Open'),
                ),
              ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('Open');
    await tap('Save visit');
    expect(find.text('Enter a shop name'), findsOneWidget);
    expect(find.text('Choose an outcome'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Market');
    await tap('Outcome');
    await tap('Follow up');
    await tester.enterText(find.byType(TextFormField).last, 'Friday');
    await tap('Save visit');
    expect(find.text('Friday'), findsOneWidget);
    await tap('Save visit');
    expect(attempts, 2);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('shop thumbnail sits beside the name before and after sync', (
    tester,
  ) async {
    for (final synced in [0, 1]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VisitCard(
              row: {
                'shop': 'Market',
                'photo': File('shop/front'),
                'note': '',
                'created': 0,
                'outcome': 'Follow up',
                'synced': synced,
              },
            ),
          ),
        ),
      );
      final image = find.byType(Image);
      expect(tester.getSize(image), const Size.square(52));
      expect(
        tester.getRect(image).right,
        lessThan(tester.getRect(find.text('Market')).left),
      );
    }
  });

  testWidgets('pending visit displays shop, note and status', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VisitCard(
            row: {
              'shop': 'Market',
              'note': 'Friday',
              'created': 0,
              'outcome': 'Follow up',
              'synced': 0,
            },
          ),
        ),
      ),
    );
    expect(find.byType(Image), findsNothing);
    for (final label in ['Market', 'Friday', 'Pending', 'Follow up']) {
      expect(find.text(label), findsOneWidget);
    }
  });
}

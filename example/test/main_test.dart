import 'package:example/database.dart';
import 'package:example/main.dart';
import 'package:example/task.dart';
import 'package:example/task_dao.dart';
import 'package:floor/floor.dart';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FlutterDatabase database;
  late TaskDao taskDao;

  setUp(() async {
    database = await $FloorFlutterDatabase.inMemoryDatabaseBuilder().build();
    taskDao = database.taskDao;
  });

  tearDown(() async {
    await database.close();
  });

  test('Messages view reads saved task messages', () async {
    await taskDao.insertTask(Task.optional(message: 'View sample'));
    final messages = await database.messagesDao.findAlMessages();
    expect(messages.map((message) => message.message), ['View sample']);
  });

  test('Migrates the fork task schema without losing task status', () async {
    final legacy = await sqfliteDatabaseFactory.openDatabase(
      ':memory:',
      options: sqflite.OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(legacy.close);
    await legacy.execute(
      'CREATE TABLE Task (id INTEGER PRIMARY KEY AUTOINCREMENT, '
      'message TEXT NOT NULL, isRead INTEGER NOT NULL, '
      'timestamp INTEGER NOT NULL, type INTEGER NOT NULL)',
    );
    await legacy.execute(
      'CREATE VIEW messages AS SELECT message FROM task',
    );
    await legacy.rawInsert(
      'INSERT INTO task (id, message, isRead, timestamp, type) '
      'VALUES (7, ?, 0, 1, 2)',
      ['Existing task'],
    );

    await messagesMigration.migrate(legacy);

    final task = (await legacy.query('task')).single;
    expect(task['id'], 7);
    expect(task['status'], TaskStatus.done.index);
    expect(task['type'], isNull);
    expect((await legacy.query('messages')).single['message'], 'Existing task');
  });

  testWidgets('Tapping save stores task in database', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(FloorApp(taskDao));
      final textFieldFinder = find.byType(TextField);
      final raisedButtonFinder = find.byType(OutlinedButton);

      await tester.enterText(textFieldFinder, 'Hello world!');
      await tester.tap(raisedButtonFinder);

      final tasks = await taskDao.findAllTasks();
      expect(tasks, isNotEmpty);

      // Let the list's pending query finish before closing the database.
      final savedTask = find.widgetWithText(ListTile, 'Hello world!');
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (
          savedTask.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
      expect(savedTask, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('Tapping save clears text input field', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(FloorApp(taskDao));
      final textFieldFinder = find.byType(TextField);
      final raisedButtonFinder = find.byType(OutlinedButton);

      await tester.enterText(textFieldFinder, 'Hello world!');
      await tester.tap(raisedButtonFinder);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pump();

      final text = tester.widget<TextField>(textFieldFinder).controller!.text;
      expect(text, isEmpty);
    });
  });

  testWidgets('Tapping save makes task appear in tasks list', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(FloorApp(taskDao));
      final textFieldFinder = find.byType(TextField);
      final raisedButtonFinder = find.byType(OutlinedButton);
      final listViewFinder = find.byType(ListView);
      final textFinder = find.byType(Text);

      await tester.enterText(textFieldFinder, 'Hello world!');
      await tester.tap(raisedButtonFinder);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await tester.pump();

      final text = tester.firstWidget<Text>(
        find.descendant(of: listViewFinder, matching: textFinder),
      );
      expect(text.data, equals('Hello world!'));
    });
  });
}

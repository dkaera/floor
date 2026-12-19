import 'dart:async';

import 'package:example/messages_dao.dart';
import 'package:example/task.dart';
import 'package:example/task_dao.dart';
import 'package:example/type_converter.dart';
import 'package:floor/floor.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

part 'database.g.dart';

@Database(version: 2, entities: [Task], views: [Message])
@TypeConverters([DateTimeConverter, TaskTypeConverter])
abstract class FlutterDatabase extends FloorDatabase {
  TaskDao get taskDao;
  MessagesDao get messagesDao;
}

/// Adds the messages view and upgrades the fork's original task schema.
final messagesMigration = Migration(1, 2, (database) async {
  final columns = await database.rawQuery('PRAGMA table_info(task)');
  if (!columns.any((column) => column['name'] == 'status')) {
    await database.execute('DROP VIEW IF EXISTS messages');
    await database.execute('ALTER TABLE task RENAME TO legacy_task');
    await database.execute(
      'CREATE TABLE Task (id INTEGER PRIMARY KEY AUTOINCREMENT, '
      'message TEXT NOT NULL, isRead INTEGER, timestamp INTEGER NOT NULL, '
      'status INTEGER, type TEXT)',
    );
    // The fork originally stored status in the integer-valued type column.
    await database.execute(
      'INSERT INTO Task (id, message, isRead, timestamp, status) '
      'SELECT id, message, isRead, timestamp, type FROM legacy_task',
    );
    await database.execute('DROP TABLE legacy_task');
  }
  await database.execute(
    'CREATE VIEW IF NOT EXISTS messages AS SELECT message FROM task',
  );
});

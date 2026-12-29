import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/category_item.dart';
import '../models/habit.dart';
import '../models/money_entry.dart';
import '../models/note.dart';
import '../models/task_item.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  /// Goes up by one after every write. Screens listen to it and reload.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  Database? _db;

  void _notify() {
    changes.value++;
  }

  Future<Database> get database async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'stride.db');

    return openDatabase(
      path,
      version: 4,
      onCreate: (db, version) async {
        await _createMoneyTable(db);
        await _createTasksTable(db);
        await _createHabitTables(db);
        await _createNotesTable(db);
        await _createCategoriesTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createTasksTable(db);
        }
        if (oldVersion < 3) {
          await _createHabitTables(db);
        }
        if (oldVersion < 4) {
          // Tables created above already include the new columns.
          if (oldVersion >= 2) {
            await db.execute('ALTER TABLE tasks ADD COLUMN remind_at TEXT');
          }
          if (oldVersion >= 3) {
            await db.execute('ALTER TABLE habits ADD COLUMN remind_time TEXT');
          }
          await _createNotesTable(db);
          await _createCategoriesTable(db);
        }
      },
    );
  }

  Future<void> _createMoneyTable(Database db) async {
    await db.execute('''
      CREATE TABLE money_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        amount REAL NOT NULL,
        is_expense INTEGER NOT NULL,
        category TEXT NOT NULL,
        date TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createTasksTable(Database db) async {
    await db.execute('''
      CREATE TABLE tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        priority INTEGER NOT NULL,
        due_date TEXT,
        is_done INTEGER NOT NULL,
        remind_at TEXT
      )
    ''');
  }

  Future<void> _createHabitTables(Database db) async {
    await db.execute('''
      CREATE TABLE habits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        remind_time TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE habit_checkins (
        habit_id INTEGER NOT NULL,
        day TEXT NOT NULL,
        PRIMARY KEY (habit_id, day)
      )
    ''');
  }

  Future<void> _createNotesTable(Database db) async {
    await db.execute('''
      CREATE TABLE notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        color_index INTEGER NOT NULL,
        pinned INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createCategoriesTable(Database db) async {
    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        sort_order INTEGER NOT NULL
      )
    ''');
    const defaults = ['Food', 'Travel', 'Bills', 'Shopping', 'Rent', 'Other'];
    for (int i = 0; i < defaults.length; i++) {
      await db.insert('categories', {'name': defaults[i], 'sort_order': i});
    }
  }

  // ---------- Money ----------

  Future<int> insertEntry(MoneyEntry entry) async {
    final db = await database;
    final id = await db.insert('money_entries', entry.toMap());
    _notify();
    return id;
  }

  /// Saves several entries all-or-nothing, then announces once.
  Future<void> insertEntries(List<MoneyEntry> entries) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final e in entries) {
        await txn.insert('money_entries', e.toMap());
      }
    });
    _notify();
  }

  Future<List<MoneyEntry>> getEntries() async {
    final db = await database;
    final rows = await db.query('money_entries', orderBy: 'date DESC, id DESC');
    return rows.map((row) => MoneyEntry.fromMap(row)).toList();
  }

  Future<void> deleteEntry(int id) async {
    final db = await database;
    await db.delete('money_entries', where: 'id = ?', whereArgs: [id]);
    _notify();
  }

  // ---------- Categories ----------

  Future<List<CategoryItem>> getCategories() async {
    final db = await database;
    final rows = await db.query(
      'categories',
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map((row) => CategoryItem.fromMap(row)).toList();
  }

  Future<void> insertCategory(String name) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) + 1 AS next FROM categories',
    );
    final next = (rows.first['next'] as int?) ?? 0;
    await db.insert('categories', {
      'name': name,
      'sort_order': next,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    _notify();
  }

  /// Renames the category and every entry that used the old name.
  Future<void> renameCategory(int id, String oldName, String newName) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        'categories',
        {'name': newName},
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.update(
        'money_entries',
        {'category': newName},
        where: 'category = ?',
        whereArgs: [oldName],
      );
    });
    _notify();
  }

  /// Removes it from the picker. Old entries keep their label.
  Future<void> deleteCategory(int id) async {
    final db = await database;
    await db.delete('categories', where: 'id = ?', whereArgs: [id]);
    _notify();
  }

  // ---------- Tasks ----------

  Future<int> insertTask(TaskItem task) async {
    final db = await database;
    final id = await db.insert('tasks', task.toMap());
    _notify();
    return id;
  }

  Future<List<TaskItem>> getTasks() async {
    final db = await database;
    final rows = await db.query('tasks', orderBy: 'id DESC');
    return rows.map((row) => TaskItem.fromMap(row)).toList();
  }

  Future<void> setTaskDone(int id, bool done) async {
    final db = await database;
    await db.update(
      'tasks',
      {'is_done': done ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    _notify();
  }

  Future<void> setTaskReminder(int id, DateTime? at) async {
    final db = await database;
    await db.update(
      'tasks',
      {'remind_at': at?.toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
    _notify();
  }

  Future<void> deleteTask(int id) async {
    final db = await database;
    await db.delete('tasks', where: 'id = ?', whereArgs: [id]);
    _notify();
  }

  // ---------- Habits ----------

  Future<int> insertHabit(Habit habit) async {
    final db = await database;
    final id = await db.insert('habits', habit.toMap());
    _notify();
    return id;
  }

  Future<List<Habit>> getHabits() async {
    final db = await database;
    final rows = await db.query('habits', orderBy: 'id ASC');
    return rows.map((row) => Habit.fromMap(row)).toList();
  }

  /// Time of day as "HH:mm", or null to turn the reminder off.
  Future<void> setHabitReminder(int id, String? hhmm) async {
    final db = await database;
    await db.update(
      'habits',
      {'remind_time': hhmm},
      where: 'id = ?',
      whereArgs: [id],
    );
    _notify();
  }

  Future<void> deleteHabit(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'habit_checkins',
        where: 'habit_id = ?',
        whereArgs: [id],
      );
      await txn.delete('habits', where: 'id = ?', whereArgs: [id]);
    });
    _notify();
  }

  Future<Map<int, Set<String>>> getCheckins() async {
    final db = await database;
    final rows = await db.query('habit_checkins');
    final Map<int, Set<String>> result = {};
    for (final row in rows) {
      final habitId = row['habit_id'] as int;
      final day = row['day'] as String;
      result.putIfAbsent(habitId, () => <String>{}).add(day);
    }
    return result;
  }

  Future<void> setCheckin(int habitId, String day, bool done) async {
    final db = await database;
    if (done) {
      await db.insert('habit_checkins', {
        'habit_id': habitId,
        'day': day,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await db.delete(
        'habit_checkins',
        where: 'habit_id = ? AND day = ?',
        whereArgs: [habitId, day],
      );
    }
    _notify();
  }

  // ---------- Notes ----------

  Future<int> insertNote(Note note) async {
    final db = await database;
    final id = await db.insert('notes', note.toMap());
    _notify();
    return id;
  }

  Future<void> updateNote(Note note) async {
    final db = await database;
    await db.update(
      'notes',
      note.toMap(),
      where: 'id = ?',
      whereArgs: [note.id],
    );
    _notify();
  }

  Future<List<Note>> getNotes() async {
    final db = await database;
    final rows = await db.query(
      'notes',
      orderBy: 'pinned DESC, updated_at DESC',
    );
    return rows.map((row) => Note.fromMap(row)).toList();
  }

  Future<void> deleteNote(int id) async {
    final db = await database;
    await db.delete('notes', where: 'id = ?', whereArgs: [id]);
    _notify();
  }
}

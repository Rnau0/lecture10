import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

Future<void> main() async {
  // 异步存储初始化时机：先 ensureInitialized，再读设置，避免首帧闪烁。
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  // 首次启动读不到数据返回 null，给默认值兜底，避免空指针。
  final counter = prefs.getInt('counter') ?? 0;
  final nickname = prefs.getString('nickname') ?? '同学';
  runApp(LocalStoreApp(initialCounter: counter, initialNickname: nickname));
}

class LocalStoreApp extends StatelessWidget {
  const LocalStoreApp({
    super.key,
    required this.initialCounter,
    required this.initialNickname,
  });

  final int initialCounter;
  final String initialNickname;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '本地数据存储',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: StorePage(
        initialCounter: initialCounter,
        initialNickname: initialNickname,
      ),
    );
  }
}

/// 待办项：结构化数据必须经 toJson/fromJson 序列化，
/// 直接存对象只会得到无意义字符串（如 Instance of ...）导致数据丢失。
class Todo {
  Todo({this.id, required this.title, this.done = false});

  int? id;
  String title;
  bool done;

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'title': title,
        'done': done ? 1 : 0,
      };

  factory Todo.fromJson(Map<String, dynamic> json) {
    // 字段增减兼容：可空字段与默认值，旧数据也能解析。
    return Todo(
      id: (json['id'] as num?)?.toInt(),
      title: json['title'] as String? ?? '',
      done: (json['done'] as num? ?? 0) == 1,
    );
  }
}

/// sqflite 封装：建表、插入、查询、更新、删除。
class TodoDb {
  Database? _db;

  Future<Database> get _database async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'local_store.db'),
      version: 1,
      onCreate: (db, version) => db.execute(
        'CREATE TABLE todos(id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'title TEXT NOT NULL, done INTEGER NOT NULL DEFAULT 0)',
      ),
    );
    return _db!;
  }

  Future<List<Todo>> queryAll() async {
    final db = await _database;
    final rows = await db.query('todos', orderBy: 'id DESC');
    return rows.map(Todo.fromJson).toList();
  }

  Future<void> insert(Todo todo) async {
    final db = await _database;
    await db.insert('todos', todo.toJson());
  }

  Future<void> update(Todo todo) async {
    final db = await _database;
    await db.update(
      'todos',
      todo.toJson(),
      where: 'id = ?',
      whereArgs: [todo.id],
    );
  }

  Future<void> delete(int id) async {
    final db = await _database;
    await db.delete('todos', where: 'id = ?', whereArgs: [id]);
  }
}

class StorePage extends StatefulWidget {
  const StorePage({
    super.key,
    required this.initialCounter,
    required this.initialNickname,
  });

  final int initialCounter;
  final String initialNickname;

  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  late int _counter;
  late final TextEditingController _nicknameController;
  final TextEditingController _todoController = TextEditingController();
  final TodoDb _todoDb = TodoDb();

  List<Todo> _jsonTodos = []; // SharedPreferences + JSON 存的一组数据
  List<Todo> _dbTodos = []; // sqflite 存的结构化记录

  @override
  void initState() {
    super.initState();
    _counter = widget.initialCounter;
    _nicknameController =
        TextEditingController(text: widget.initialNickname);
    _loadAll();
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _todoController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    // 对象数据先 jsonEncode 成字符串再存，读出后 jsonDecode 还原。
    final raw = prefs.getString('json_todos');
    final decoded = raw == null ? <dynamic>[] : jsonDecode(raw) as List;
    final dbTodos = await _todoDb.queryAll();
    if (!mounted) return;
    setState(() {
      _jsonTodos = decoded
          .map((e) => Todo.fromJson(e as Map<String, dynamic>))
          .toList();
      _dbTodos = dbTodos;
    });
  }

  Future<void> _saveCounter() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('counter', _counter);
  }

  Future<void> _saveNickname() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('nickname', _nicknameController.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('昵称已保存，重启 App 仍在')),
    );
  }

  Future<void> _saveJsonTodos() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'json_todos',
      jsonEncode(_jsonTodos.map((t) => t.toJson()).toList()),
    );
  }

  Future<void> _addTodo() async {
    final title = _todoController.text.trim();
    if (title.isEmpty) return;
    // 同一条数据分别写入两种存储，对比适用边界：
    // 简单设置/小数据用 SharedPreferences，结构化多条记录用 sqflite。
    setState(() => _jsonTodos.insert(0, Todo(title: title)));
    await _saveJsonTodos();
    await _todoDb.insert(Todo(title: title));
    _todoController.clear();
    await _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('本地数据存储')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            '1. SharedPreferences 简单键值（setInt/getInt、setString/getString）',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('计数器：$_counter（杀掉 App 重进仍在）'),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.remove),
                onPressed: () {
                  setState(() => _counter--);
                  _saveCounter();
                },
              ),
              IconButton(
                icon: const Icon(Icons.add),
                onPressed: () {
                  setState(() => _counter++);
                  _saveCounter();
                },
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nicknameController,
                  decoration: const InputDecoration(
                    labelText: '昵称',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _saveNickname, child: const Text('保存')),
            ],
          ),
          const Divider(height: 32),
          const Text(
            '2. 结构化数据：JSON 字符串存 SharedPreferences / sqflite 增删改查',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _todoController,
                  decoration: const InputDecoration(
                    labelText: '新增待办（同时写入两种存储）',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _addTodo(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _addTodo, child: const Text('添加')),
            ],
          ),
          const SizedBox(height: 12),
          Text('SharedPreferences + JSON（${_jsonTodos.length} 条）'),
          if (_jsonTodos.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('暂无数据', style: TextStyle(color: Colors.black54)),
            ),
          ..._jsonTodos.map(
            (t) => ListTile(
              dense: true,
              leading: const Icon(Icons.description_outlined),
              title: Text(t.title),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  setState(() => _jsonTodos.remove(t));
                  await _saveJsonTodos();
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('sqflite 数据库（${_dbTodos.length} 条）'),
          if (_dbTodos.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('暂无数据', style: TextStyle(color: Colors.black54)),
            ),
          ..._dbTodos.map(
            (t) => CheckboxListTile(
              dense: true,
              value: t.done,
              title: Text(
                t.title,
                style: TextStyle(
                  decoration: t.done ? TextDecoration.lineThrough : null,
                ),
              ),
              onChanged: (v) async {
                t.done = v ?? false;
                await _todoDb.update(t);
                await _loadAll();
              },
              secondary: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (t.id != null) await _todoDb.delete(t.id!);
                  await _loadAll();
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '结论：简单设置用 SharedPreferences，结构化多条记录用 sqflite；'
            '对象必须经 toJson/fromJson 序列化，JSON 往返字段无丢失。',
            style: TextStyle(color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

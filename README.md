# lecture10 local_store：本地数据存储

《移动应用软件开发实训》课堂作业 10（第 12 周），阶段作业三归并成果之一。

## 功能

- SharedPreferences 简单键值：`setInt`/`getInt` 存计数器、`setString`/`getString` 存昵称，重启 App 后数据仍在；首次启动读不到数据时给默认值兜底。
- 初始化时机：`main` 中 `ensureInitialized()` 后先读设置再 `runApp`，避免首帧闪烁。
- 结构化数据存 SharedPreferences：待办列表经 `toJson` + `jsonEncode` 成字符串存入，读出后 `jsonDecode` + `fromJson` 还原，JSON 往返字段无丢失；字段增减用可空字段与默认值兼容旧数据。
- sqflite 对比：建表、插入、查询、更新（勾选完成）、删除，体会键值存储与关系型数据库的适用边界——简单设置用 SharedPreferences，结构化多条记录用 sqflite。

## 运行

```bash
flutter pub get
flutter run
```

依赖：`shared_preferences`、`sqflite`、`path`。

## 对应关系

本地存储是期末大作业「钱袋子」sqflite + SharedPreferences + JSON 三层本地存储的直接技术储备。

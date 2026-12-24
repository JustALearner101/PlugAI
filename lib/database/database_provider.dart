import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/database/app_database.dart' as db;

final appDatabaseProvider = Provider<db.AppDatabase>((ref) {
  final database = db.AppDatabase();
  ref.onDispose(database.close);
  return database;
});

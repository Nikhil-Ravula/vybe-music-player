import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vybe_music/data/database/app_database.dart';

/// Singleton Drift database provider closed cleanly on container disposal.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});


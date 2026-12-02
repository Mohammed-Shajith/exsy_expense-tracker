import '../local/app_database.dart';

/// The spending categories: the same nine on every phone
/// ([AppDatabase.ensureDefaultCategories]), kept in the backup with the
/// rest.
class CategoryRepository {
  CategoryRepository({required this.db});

  final AppDatabase db;

  Stream<List<LocalCategory>> watchAll() => db.watchCategories();
}

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/database/database_provider.dart';
import 'package:uuid/uuid.dart';

class PersonaRepository {
  PersonaRepository(this._db);

  final db.AppDatabase _db;
  static const _uuid = Uuid();

  Future<db.Persona> savePersona({
    String? existingId,
    required String name,
    required String description,
    required String icon,
    required String systemPrompt,
    String? defaultModelRef,
    ModelParameters params = const ModelParameters(),
  }) async {
    final id = existingId ?? _uuid.v4();
    final existing = existingId != null ? await _db.getPersonaById(id) : null;
    final now = DateTime.now().millisecondsSinceEpoch;

    await _db.into(_db.personas).insertOnConflictUpdate(
          db.PersonasCompanion(
            id: Value(id),
            name: Value(name.trim()),
            description: Value(description.trim()),
            icon: Value(icon),
            systemPrompt: Value(systemPrompt.trim()),
            defaultModelRef: Value(defaultModelRef),
            paramsJson: Value(params.toJsonString()),
            isBuiltIn: Value(existing?.isBuiltIn ?? false),
            createdAt: Value(existing?.createdAt ?? now),
          ),
        );
    return (await _db.getPersonaById(id))!;
  }

  Future<db.Persona> duplicatePersona(db.Persona source) async {
    return savePersona(
      name: '${source.name} (Copy)',
      description: source.description,
      icon: source.icon,
      systemPrompt: source.systemPrompt,
      defaultModelRef: source.defaultModelRef,
      params: ModelParameters.fromJsonString(source.paramsJson),
    );
  }

  Future<void> deletePersona(String id) async {
    await (_db.delete(_db.personas)..where((t) => t.id.equals(id))).go();
  }
}

final personaRepositoryProvider = Provider<PersonaRepository>((ref) {
  return PersonaRepository(ref.watch(appDatabaseProvider));
});

final personasStreamProvider = StreamProvider<List<db.Persona>>((ref) {
  return ref.watch(appDatabaseProvider).watchPersonas();
});

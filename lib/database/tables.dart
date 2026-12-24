import 'package:drift/drift.dart';

class Providers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get adapterType => text()(); // openai_compat | anthropic | gemini
  TextColumn get baseUrl => text()();
  TextColumn get customHeadersJson => text().withDefault(const Constant('{}'))();
  TextColumn get apiKeyRef => text()();
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class Models extends Table {
  TextColumn get id => text()(); // composite e.g. "$providerId::$modelId"
  TextColumn get providerId => text().references(Providers, #id, onDelete: KeyAction.cascade)();
  TextColumn get modelId => text()();
  TextColumn get displayName => text()();
  BoolColumn get supportsVision => boolean().withDefault(const Constant(false))();
  BoolColumn get supportsReasoning => boolean().withDefault(const Constant(false))();
  IntColumn get contextLength => integer().nullable()();
  RealColumn get inputPricePer1M => real().nullable()();
  RealColumn get outputPricePer1M => real().nullable()();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  BoolColumn get isManual => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class Personas extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get icon => text().withDefault(const Constant('spark'))();
  TextColumn get systemPrompt => text()();
  TextColumn get defaultModelRef => text().nullable()();
  TextColumn get paramsJson => text().withDefault(const Constant('{}'))();
  BoolColumn get isBuiltIn => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class Conversations extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get personaId => text().nullable()();
  TextColumn get activeModelRef => text().nullable()();
  TextColumn get systemPromptOverride => text().nullable()();
  TextColumn get paramsOverrideJson => text().nullable()();
  TextColumn get currentLeafMessageId => text().nullable()();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId =>
      text().references(Conversations, #id, onDelete: KeyAction.cascade)();
  TextColumn get parentId => text().nullable()();
  IntColumn get siblingIndex => integer().withDefault(const Constant(0))();
  TextColumn get role => text()(); // user | assistant | system
  TextColumn get content => text()();
  TextColumn get reasoningContent => text().nullable()();
  IntColumn get reasoningDurationMs => integer().nullable()();
  TextColumn get modelIdUsed => text().nullable()();
  TextColumn get providerNameUsed => text().nullable()();
  IntColumn get promptTokens => integer().nullable()();
  IntColumn get completionTokens => integer().nullable()();
  IntColumn get reasoningTokens => integer().nullable()();
  RealColumn get estimatedCostUsd => real().nullable()();
  IntColumn get ttftMs => integer().nullable()();
  RealColumn get tokensPerSecond => real().nullable()();
  BoolColumn get isEstimatedUsage => boolean().withDefault(const Constant(false))();
  TextColumn get citationsJson => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('completed'))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class Memories extends Table {
  TextColumn get id => text()();
  TextColumn get content => text()();
  TextColumn get category => text().withDefault(const Constant('general'))(); // profile | preference | project | general
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
  TextColumn get source => text().withDefault(const Constant('manual'))(); // manual | auto
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class Attachments extends Table {
  TextColumn get id => text()();
  TextColumn get messageId =>
      text().references(Messages, #id, onDelete: KeyAction.cascade)();
  TextColumn get type => text()(); // image | text_file
  TextColumn get fileName => text()();
  TextColumn get mimeType => text()();
  TextColumn get localPath => text().nullable()();
  TextColumn get textContent => text().nullable()();
  IntColumn get sizeBytes => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class UsageLogs extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId => text().nullable()();
  TextColumn get providerId => text()();
  TextColumn get providerName => text()();
  TextColumn get modelId => text()();
  IntColumn get promptTokens => integer().withDefault(const Constant(0))();
  IntColumn get completionTokens => integer().withDefault(const Constant(0))();
  IntColumn get reasoningTokens => integer().withDefault(const Constant(0))();
  RealColumn get estimatedCostUsd => real().withDefault(const Constant(0.0))();
  IntColumn get timestamp => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

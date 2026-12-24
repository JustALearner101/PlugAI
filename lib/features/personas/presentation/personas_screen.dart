import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/features/chat/presentation/chat_controller.dart';
import 'package:plugai/features/chat/presentation/widgets/model_persona_switcher_sheet.dart';
import 'package:plugai/features/personas/data/persona_repository.dart';
import 'package:plugai/features/providers/data/provider_repository.dart';

class PersonasScreen extends ConsumerWidget {
  const PersonasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final personas = ref.watch(personasStreamProvider).value ?? const [];

    return Scaffold(
      appBar: PlugAppBar(
        title: 'Personas',
        actions: [
          PlugCircleIconButton(
            icon: Icons.add_rounded,
            tooltip: 'New Persona',
            onTap: () => _openEditor(context),
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        itemCount: personas.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final persona = personas[index];
          return PlugSection(
            children: [
              InkWell(
                onTap: () => _openEditor(context, existing: persona),
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: c.surfaceElevated,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              personaIconData(persona.icon),
                              size: 19,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  persona.name,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                if (persona.description.isNotEmpty)
                                  Text(
                                    persona.description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                          PlugCircleIconButton(
                            icon: Icons.more_horiz_rounded,
                            size: 32,
                            iconSize: 17,
                            tooltip: 'Options',
                            onTap: () => _showPersonaActions(context, ref, persona),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        persona.systemPrompt,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          PlugButton(
                            label: 'Use Persona',
                            icon: Icons.chat_bubble_outline_rounded,
                            variant: PlugButtonVariant.secondary,
                            compact: true,
                            onPressed: () async {
                              await ref
                                  .read(chatControllerProvider)
                                  .startNewChat(
                                    personaId: persona.id,
                                    modelRef: persona.defaultModelRef,
                                  );
                              if (context.mounted) context.go('/');
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showPersonaActions(
    BuildContext context,
    WidgetRef ref,
    db.Persona persona,
  ) {
    showPlugActionSheet(
      context,
      title: persona.name,
      actions: [
        PlugSheetAction(
          icon: Icons.chat_bubble_outline_rounded,
          label: 'Start new chat with Persona',
          onTap: () async {
            await ref.read(chatControllerProvider).startNewChat(
                  personaId: persona.id,
                  modelRef: persona.defaultModelRef,
                );
            if (context.mounted) context.go('/');
          },
        ),
        PlugSheetAction(
          icon: Icons.edit_outlined,
          label: 'Edit Persona',
          onTap: () => _openEditor(context, existing: persona),
        ),
        PlugSheetAction(
          icon: Icons.copy_rounded,
          label: 'Duplicate',
          onTap: () =>
              ref.read(personaRepositoryProvider).duplicatePersona(persona),
        ),
        PlugSheetAction(
          icon: Icons.delete_outline_rounded,
          label: 'Delete Persona',
          destructive: true,
          onTap: () =>
              ref.read(personaRepositoryProvider).deletePersona(persona.id),
        ),
      ],
    );
  }

  void _openEditor(BuildContext context, {db.Persona? existing}) {
    showPlugSheet<void>(
      context: context,
      builder: (_) => _PersonaEditorSheet(existing: existing),
    );
  }
}

class _PersonaEditorSheet extends ConsumerStatefulWidget {
  const _PersonaEditorSheet({this.existing});
  final db.Persona? existing;

  @override
  ConsumerState<_PersonaEditorSheet> createState() =>
      _PersonaEditorSheetState();
}

class _PersonaEditorSheetState extends ConsumerState<_PersonaEditorSheet> {
  static const _icons = [
    'spark',
    'code',
    'bolt',
    'translate',
    'science',
    'edit',
    'terminal',
    'school',
  ];

  late TextEditingController _nameCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _promptCtrl;
  late String _selectedIcon;
  String? _defaultModelRef;
  double? _temperature;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _promptCtrl = TextEditingController(text: e?.systemPrompt ?? '');
    _selectedIcon = e?.icon ?? 'spark';
    _defaultModelRef = e?.defaultModelRef;
    if (e != null) {
      _temperature = ModelParameters.fromJsonString(e.paramsJson).temperature;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty || _promptCtrl.text.trim().isEmpty) return;
    await ref.read(personaRepositoryProvider).savePersona(
          existingId: widget.existing?.id,
          name: _nameCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          icon: _selectedIcon,
          systemPrompt: _promptCtrl.text.trim(),
          defaultModelRef: _defaultModelRef,
          params: ModelParameters(temperature: _temperature),
        );
    if (mounted) {
      Navigator.pop(context);
      PlugToast.show(context, 'Persona saved', tone: PlugToastTone.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final models = ref.watch(modelsWithProviderProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.existing != null ? 'Edit Persona' : 'New Persona',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _icons.map((iconKey) {
                  final selected = _selectedIcon == iconKey;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedIcon = iconKey),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: selected ? c.accentPrimary : c.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? Colors.transparent : c.borderSubtle,
                        ),
                      ),
                      child: Icon(
                        personaIconData(iconKey),
                        size: 19,
                        color: selected ? c.accentOnPrimary : c.textPrimary,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              PlugTextField(
                controller: _nameCtrl,
                label: 'Persona Name',
                hint: 'e.g. Senior Flutter Architect',
              ),
              const SizedBox(height: 14),
              PlugTextField(
                controller: _descCtrl,
                label: 'Short Description',
                hint: 'What this persona specializes in',
              ),
              const SizedBox(height: 14),
              PlugTextField(
                controller: _promptCtrl,
                label: 'System Prompt',
                hint: 'Instructions that shape the AI behavior…',
                minLines: 4,
                maxLines: 7,
              ),
              if (models.isNotEmpty) ...[
                const SizedBox(height: 14),
                PlugSelectField<String?>(
                  label: 'Preferred Model (optional)',
                  sheetTitle: 'Preferred Model',
                  value: models.any((m) => m.model.id == _defaultModelRef)
                      ? _defaultModelRef
                      : null,
                  options: [
                    const PlugSelectOption<String?>(
                      value: null,
                      label: 'Use active chat model',
                    ),
                    ...models.map(
                      (m) => PlugSelectOption<String?>(
                        value: m.model.id,
                        label: m.model.displayName,
                        subtitle: m.provider.name,
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _defaultModelRef = v),
                ),
              ],
              const SizedBox(height: 16),
              PlugSlider(
                label: 'Temperature Override',
                value: _temperature ?? 0.7,
                valueLabel: _temperature?.toStringAsFixed(2) ?? 'Default',
                min: 0.0,
                max: 2.0,
                divisions: 40,
                onChanged: (v) => setState(
                  () => _temperature = double.parse(v.toStringAsFixed(2)),
                ),
              ),
              const SizedBox(height: 6),
              PlugButton(
                label: 'Save Persona',
                expand: true,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

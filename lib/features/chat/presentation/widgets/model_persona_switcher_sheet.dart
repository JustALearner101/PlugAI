import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/core/utils/token_estimator.dart';
import 'package:plugai/database/app_database.dart' as db;
import 'package:plugai/features/personas/data/persona_repository.dart';
import 'package:plugai/features/providers/data/provider_repository.dart';

class ModelPersonaSwitcherSheet extends ConsumerStatefulWidget {
  const ModelPersonaSwitcherSheet({
    super.key,
    required this.activeModelId,
    this.activePersonaId,
    this.modelOnlyMode = false,
    this.titleOverride,
    required this.onSelectModel,
    this.onSelectPersona,
    this.onManageProviders,
    this.onManagePersonas,
  });

  final String? activeModelId;
  final String? activePersonaId;
  final bool modelOnlyMode;
  final String? titleOverride;
  final void Function(ModelWithProvider selected) onSelectModel;
  final void Function(db.Persona? persona)? onSelectPersona;
  final VoidCallback? onManageProviders;
  final VoidCallback? onManagePersonas;

  @override
  ConsumerState<ModelPersonaSwitcherSheet> createState() =>
      _ModelPersonaSwitcherSheetState();
}

class _ModelPersonaSwitcherSheetState
    extends ConsumerState<ModelPersonaSwitcherSheet> {
  final _searchCtrl = TextEditingController();
  int _tab = 0; // 0 = Models, 1 = Personas
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final allModels = ref.watch(modelsWithProviderProvider);
    final personas = ref.watch(personasStreamProvider).value ?? const [];

    return FractionallySizedBox(
      heightFactor: 0.80,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 14, 10),
            child: Row(
              children: [
                if (widget.modelOnlyMode)
                  Text(
                    widget.titleOverride ?? 'Choose Model',
                    style: Theme.of(context).textTheme.titleMedium,
                  )
                else
                  SizedBox(
                    width: 196,
                    child: PlugSegmentedControl<int>(
                      compact: true,
                      value: _tab,
                      options: const [
                        PlugSegmentOption(value: 0, label: 'Models'),
                        PlugSegmentOption(value: 1, label: 'Personas'),
                      ],
                      onChanged: (v) => setState(() => _tab = v),
                    ),
                  ),
                const Spacer(),
                if (_tab == 0 && widget.onManageProviders != null)
                  PlugButton(
                    label: 'Providers',
                    icon: Icons.tune_rounded,
                    variant: PlugButtonVariant.ghost,
                    compact: true,
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onManageProviders!();
                    },
                  ),
                if (_tab == 1 && widget.onManagePersonas != null)
                  PlugButton(
                    label: 'Studio',
                    icon: Icons.add_rounded,
                    variant: PlugButtonVariant.ghost,
                    compact: true,
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onManagePersonas!();
                    },
                  ),
              ],
            ),
          ),
          if (_tab == 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: PlugTextField(
                controller: _searchCtrl,
                hint: 'Search models or providers…',
                prefixIcon: Icons.search_rounded,
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              ),
            ),
          Divider(height: 1, color: c.borderSubtle),
          Expanded(
            child: _tab == 0
                ? _buildModelsList(context, allModels)
                : _buildPersonasList(context, personas),
          ),
        ],
      ),
    );
  }

  Widget _buildModelsList(BuildContext context, List<ModelWithProvider> all) {
    final c = context.colors;
    if (all.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.hub_outlined, size: 36, color: c.textTertiary),
              const SizedBox(height: 12),
              Text(
                'No models connected yet',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Add an API key (OpenRouter, SumoPod, OpenAI, Anthropic, Gemini, Groq) or local Ollama endpoint.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (widget.onManageProviders != null) ...[
                const SizedBox(height: 18),
                PlugButton(
                  label: 'Add Provider',
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onManageProviders!();
                  },
                ),
              ],
            ],
          ),
        ),
      );
    }

    final filtered = _query.isEmpty
        ? all
        : all.where((item) {
            return item.model.displayName.toLowerCase().contains(_query) ||
                item.model.modelId.toLowerCase().contains(_query) ||
                item.provider.name.toLowerCase().contains(_query);
          }).toList();

    final favorites = filtered.where((m) => m.model.isFavorite).toList();
    final others = filtered.where((m) => !m.model.isFavorite).toList();

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (favorites.isNotEmpty) ...[
          _SectionHeader(title: 'Pinned'),
          ...favorites.map((item) => _buildModelRow(context, item)),
          const SizedBox(height: 6),
        ],
        if (others.isNotEmpty) ...[
          if (favorites.isNotEmpty) _SectionHeader(title: 'All Models'),
          ...others.map((item) => _buildModelRow(context, item)),
        ],
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.all(28),
            child: Center(
              child: Text(
                'No models match "$_query"',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildModelRow(BuildContext context, ModelWithProvider item) {
    final c = context.colors;
    final m = item.model;
    final selected = m.id == widget.activeModelId;

    return InkWell(
      onTap: () {
        Navigator.pop(context);
        widget.onSelectModel(item);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? c.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          m.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight:
                                    selected ? FontWeight.w700 : FontWeight.w500,
                              ),
                        ),
                      ),
                      if (selected) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.check_circle_rounded,
                          size: 15,
                          color: c.accentWarm,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        item.provider.name,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: c.textSecondary,
                            ),
                      ),
                      if (m.supportsVision) _CapTag(label: 'Vision'),
                      if (m.supportsReasoning) _CapTag(label: 'Reasoning'),
                      if (m.contextLength != null)
                        _CapTag(
                          label: TokenEstimator.formatTokenCount(m.contextLength!),
                        ),
                      if (m.inputPricePer1M != null && m.outputPricePer1M != null)
                        Text(
                          '\$${m.inputPricePer1M!.toStringAsFixed(2)}/\$${m.outputPricePer1M!.toStringAsFixed(2)}',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(
                m.isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                size: 19,
                color: m.isFavorite ? c.accentWarm : c.textTertiary,
              ),
              onPressed: () {
                ref
                    .read(providerRepositoryProvider)
                    .toggleFavoriteModel(m.id, !m.isFavorite);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPersonasList(BuildContext context, List<db.Persona> personas) {
    final c = context.colors;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: PlugSection(
        children: [
          PlugListRow(
            leadingIcon: Icons.chat_bubble_outline_rounded,
            title: 'Default (No Persona)',
            subtitle: 'Uses your global system prompt',
            trailing: widget.activePersonaId == null
                ? Icon(Icons.check_circle_rounded, size: 18, color: c.accentWarm)
                : null,
            onTap: () {
              Navigator.pop(context);
              widget.onSelectPersona?.call(null);
            },
          ),
          for (final p in personas)
            PlugListRow(
              leadingIcon: personaIconData(p.icon),
              title: p.name,
              subtitle:
                  p.description.isNotEmpty ? p.description : p.systemPrompt,
              trailing: widget.activePersonaId == p.id
                  ? Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: c.accentWarm,
                    )
                  : null,
              onTap: () {
                Navigator.pop(context);
                widget.onSelectPersona?.call(p);
              },
            ),
        ],
      ),
    );
  }
}

IconData personaIconData(String key) => switch (key) {
      'code' => Icons.code_rounded,
      'bolt' => Icons.bolt_rounded,
      'translate' => Icons.translate_rounded,
      'science' => Icons.science_outlined,
      'edit' => Icons.edit_note_rounded,
      'terminal' => Icons.terminal_rounded,
      'school' => Icons.school_outlined,
      _ => Icons.auto_awesome_outlined,
    };

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              letterSpacing: 0.75,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _CapTag extends StatelessWidget {
  const _CapTag({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: c.textSecondary,
        ),
      ),
    );
  }
}

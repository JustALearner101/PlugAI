import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugai/core/constants/provider_presets.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/core/theme/app_theme.dart';
import 'package:plugai/core/ui/plug_ui.dart';
import 'package:plugai/features/providers/presentation/providers_screen.dart';

class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  static const _quickPresetIds = [
    'openrouter',
    'sumopod',
    'openai',
    'anthropic',
    'gemini',
    'deepseek',
    'groq',
    'ollama',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final quickPresets = ProviderPresets.all
        .where((p) => _quickPresetIds.contains(p.id))
        .toList();

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: Icon(
                      Icons.blur_on_rounded,
                      size: 21,
                      color: c.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  PlugButton(
                    label: 'Skip',
                    variant: PlugButtonVariant.ghost,
                    compact: true,
                    onPressed: () async {
                      await ref.read(appSettingsProvider.notifier).update(
                            (s) => s.copyWith(onboardingCompleted: true),
                          );
                      if (context.mounted) context.go('/');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Text(
                'PlugAI',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.7,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'One clean client for every AI model. 100% local-first—your API keys stay encrypted on this device and never touch a middleman server.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: c.textSecondary,
                      height: 1.55,
                    ),
              ),
              const SizedBox(height: 22),
              Expanded(
                child: SingleChildScrollView(
                  child: PlugSection(
                    title: 'Connect your first provider',
                    children: quickPresets.map((preset) {
                      return PlugListRow(
                        leadingIcon: preset.isLocal
                            ? Icons.computer_rounded
                            : Icons.cloud_outlined,
                        title: preset.name,
                        subtitle: preset.subtitle,
                        showChevron: true,
                        onTap: () async {
                          final saved = await showProviderEditorSheet(
                            context,
                            preset: preset,
                          );
                          if (saved == true && context.mounted) {
                            await ref.read(appSettingsProvider.notifier).update(
                                  (s) => s.copyWith(onboardingCompleted: true),
                                );
                            if (context.mounted) context.go('/');
                          }
                        },
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

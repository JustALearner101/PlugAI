import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:plugai/core/settings/app_settings.dart';
import 'package:plugai/features/backup/presentation/settings_screen.dart';
import 'package:plugai/features/chat/presentation/chat_screen.dart';
import 'package:plugai/features/memory/presentation/memory_screen.dart';
import 'package:plugai/features/onboarding/presentation/onboarding_screen.dart';
import 'package:plugai/features/personas/presentation/personas_screen.dart';
import 'package:plugai/features/providers/presentation/providers_screen.dart';
import 'package:plugai/features/usage/presentation/usage_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final onboarded = ref.read(appSettingsProvider).onboardingCompleted;

  return GoRouter(
    initialLocation: onboarded ? '/' : '/onboarding',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const ChatScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (_, _) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/providers',
        builder: (_, _) => const ProvidersScreen(),
      ),
      GoRoute(
        path: '/personas',
        builder: (_, _) => const PersonasScreen(),
      ),
      GoRoute(
        path: '/memory',
        builder: (_, _) => const MemoryScreen(),
      ),
      GoRoute(
        path: '/usage',
        builder: (_, _) => const UsageScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (_, _) => const SettingsScreen(),
      ),
    ],
  );
});

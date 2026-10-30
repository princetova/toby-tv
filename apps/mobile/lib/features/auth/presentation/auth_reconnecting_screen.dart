import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/auth_controller.dart';
import 'widgets/auth_scaffold.dart';

class AuthReconnectingScreen extends ConsumerWidget {
  const AuthReconnectingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(authControllerProvider);
    final value = snapshot.value;
    final message =
        value?.reconnectMessage ??
        'TOBY TV is taking longer than usual to respond.';
    return AuthScaffold(
      title: 'Connecting to TOBY TV',
      subtitle: '',
      layout: AuthScaffoldLayout.plain,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            Icons.cloud_sync_outlined,
            size: 54,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: AppSpacing.large),
          Text(
            message,
            key: const ValueKey('auth-reconnecting-message'),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.tobyColors.secondaryText),
          ),
          const SizedBox(height: AppSpacing.large),
          TobyPrimaryButton(
            key: const ValueKey('retry-auth-bootstrap'),
            label: snapshot.isLoading ? 'Connecting…' : 'Retry',
            fullWidth: true,
            isLoading: snapshot.isLoading,
            onPressed: snapshot.isLoading
                ? null
                : () => ref
                      .read(authControllerProvider.notifier)
                      .retryBackendBootstrap(),
          ),
          const SizedBox(height: AppSpacing.small),
          TextButton(
            onPressed: snapshot.isLoading
                ? null
                : () => ref.read(authControllerProvider.notifier).signOut(),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}

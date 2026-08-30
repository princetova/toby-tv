import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/application/auth_controller.dart';
import '../application/connectivity_status.dart';

class GlobalOfflineBanner extends ConsumerWidget {
  const GlobalOfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<bool>>(onlineStatusProvider, (previous, next) {
      if (previous?.value == false && next.value == true) {
        unawaited(
          ref.read(authControllerProvider.notifier).revalidateOnlineSession(),
        );
      }
    });
    final online = ref.watch(onlineStatusProvider).value;
    if (online != false) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      label: 'You are offline',
      child: Material(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.medium,
              vertical: AppSpacing.small,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.cloud_off_rounded,
                  size: 18,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: AppSpacing.small),
                Flexible(
                  child: Text(
                    'Offline — some TOBY TV features may be unavailable.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

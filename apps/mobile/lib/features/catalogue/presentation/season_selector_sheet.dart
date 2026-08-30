import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../domain/catalogue_models.dart';

Future<CatalogueSeason?> showSeasonSelector(
  BuildContext context, {
  required List<CatalogueSeason> seasons,
  required CatalogueSeason selected,
}) => showModalBottomSheet<CatalogueSeason>(
  context: context,
  useSafeArea: true,
  backgroundColor: context.tobyColors.layeredSurface,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.72,
    ),
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        0,
        AppSpacing.screenHorizontal,
        AppSpacing.large,
      ),
      children: [
        Text(
          'Choose a season',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: AppSpacing.medium),
        for (final season in seasons)
          ListTile(
            key: ValueKey('season-option-${season.seasonNumber}'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: Text('Season ${season.seasonNumber}: ${season.title}'),
            subtitle: Text(
              '${season.episodeCount} ${season.episodeCount == 1 ? 'episode' : 'episodes'}',
            ),
            trailing: season.id == selected.id
                ? const Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.brandBlue,
                  )
                : Icon(
                    Icons.circle_outlined,
                    color: context.tobyColors.secondaryText,
                  ),
            selected: season.id == selected.id,
            onTap: () => Navigator.of(context).pop(season),
          ),
      ],
    ),
  ),
);

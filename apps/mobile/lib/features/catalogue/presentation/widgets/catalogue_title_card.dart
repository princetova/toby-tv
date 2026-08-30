import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/catalogue_models.dart';
import 'catalogue_artwork.dart';

class CatalogueTitleCard extends StatelessWidget {
  const CatalogueTitleCard({
    required this.title,
    required this.onTap,
    super.key,
  });

  final CatalogueTitle title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${title.title}, ${title.kind.label}, ${title.releaseYear}',
    child: InkWell(
      key: ValueKey('catalogue-title-${title.slug}'),
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SizedBox(
              width: double.infinity,
              child: CatalogueArtwork(
                reference: title.posterRef,
                expiresAt: title.posterArtworkExpiresAt,
                variant: CatalogueArtworkVariant.poster,
                borderRadius: 18,
              ),
            ),
          ),
          const SizedBox(height: 9),
          Text(
            title.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          Text(
            '${title.releaseYear}  •  ${title.kind == CatalogueKind.movie ? '${title.runtimeMinutes ?? 0} min' : 'Series'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: context.tobyColors.secondaryText,
              fontSize: 12,
            ),
          ),
        ],
      ),
    ),
  );
}

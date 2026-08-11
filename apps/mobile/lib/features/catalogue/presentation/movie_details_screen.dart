import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../application/catalogue_controller.dart';
import '../domain/catalogue_models.dart';
import '../../discovery/data/discovery_repository.dart';
import '../../playback/application/playback_session_controller.dart';
import 'movie_player_screen.dart';
import 'widgets/catalogue_detail_layout.dart';
import 'widgets/catalogue_artwork.dart';
import 'widgets/catalogue_states.dart';

class MovieDetailsScreen extends ConsumerWidget {
  const MovieDetailsScreen({
    required this.slug,
    this.driverFactory = createMoviePlaybackDriver,
    this.discoveryRepository,
    super.key,
  });
  final String slug;
  final MoviePlaybackDriverFactory driverFactory;
  final DiscoveryRepository? discoveryRepository;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movie = ref.watch(movieDetailsProvider(slug));
    return Scaffold(
      backgroundColor: Colors.black,
      body: movie.when(
        loading: () => const CatalogueLoadingState(detail: true),
        error: (_, _) => CatalogueErrorState(
          onRetry: () => ref.invalidate(movieDetailsProvider(slug)),
        ),
        data: (value) {
          final playbackAvailable = value.playbackAvailable;
          return CatalogueArtworkRefreshScope(
            onRetry: () => ref.invalidate(movieDetailsProvider(slug)),
            child: CatalogueDetailLayout(
              title: value,
              action: TobyPrimaryButton(
                label: playbackAvailable ? 'Play' : 'Playback unavailable',
                fullWidth: true,
                onPressed: !playbackAvailable
                    ? null
                    : () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => MoviePlayerScreen(
                            title: value.title,
                            titleId: value.id,
                            loadPlaybackSession: () => ref
                                .read(playbackSessionRepositoryProvider)
                                .create(titleId: value.id),
                            driverFactory: driverFactory,
                            loadProgress: discoveryRepository == null
                                ? null
                                : () => discoveryRepository!.progress(value.id),
                            saveProgress: discoveryRepository == null
                                ? null
                                : (position, duration) =>
                                      discoveryRepository!.saveProgress(
                                        value.id,
                                        position: position,
                                        duration: duration,
                                      ),
                          ),
                        ),
                      ),
              ),
              children: [
                if (value.attributionText != null)
                  _ContentInformation(title: value),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ContentInformation extends StatelessWidget {
  const _ContentInformation({required this.title});

  final CatalogueTitle title;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Content information and attribution',
    child: Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Content information',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          if (title.licenceName != null)
            Text(
              title.licenceName!,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          const SizedBox(height: 6),
          Text(title.attributionText!),
          if (title.rightsSourceUrl != null) ...[
            const SizedBox(height: 6),
            SelectableText(
              title.rightsSourceUrl!,
              style: const TextStyle(color: Colors.lightBlueAccent),
            ),
          ],
        ],
      ),
    ),
  );
}

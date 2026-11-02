import 'package:flutter/material.dart';

import '../../catalogue/domain/catalogue_models.dart';
import '../application/movie_share_service.dart';
import '../domain/movie_share_card_models.dart';

class MovieShareButton extends StatefulWidget {
  const MovieShareButton({
    required this.title,
    required this.variant,
    this.shareAction = shareMovie,
    this.iconOnly = false,
    super.key,
  });

  final CatalogueTitle title;
  final MovieShareVariant variant;
  final MovieShareAction shareAction;
  final bool iconOnly;

  @override
  State<MovieShareButton> createState() => _MovieShareButtonState();
}

class _MovieShareButtonState extends State<MovieShareButton> {
  Future<void>? _activeShare;
  bool _preparing = false;

  Future<void> _share() {
    final active = _activeShare;
    if (active != null) return active;
    setState(() => _preparing = true);
    late final Future<void> operation;
    operation = widget
        .shareAction(context, widget.title, widget.variant)
        .catchError((Object _) {
          if (!mounted) return;
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('The share card could not be prepared. Try again.'),
            ),
          );
        })
        .whenComplete(() {
          if (!mounted || !identical(_activeShare, operation)) return;
          setState(() {
            _activeShare = null;
            _preparing = false;
          });
        });
    _activeShare = operation;
    return operation;
  }

  @override
  Widget build(BuildContext context) {
    final progress = SizedBox.square(
      dimension: 18,
      child: CircularProgressIndicator(
        key: const ValueKey('movie-share-preparing'),
        strokeWidth: 2,
        color: widget.iconOnly ? Colors.white : null,
      ),
    );
    if (widget.iconOnly) {
      return IconButton(
        key: const ValueKey('movie-share-action'),
        tooltip: _preparing ? 'Preparing share card' : 'Share',
        onPressed: _preparing ? null : _share,
        icon: _preparing ? progress : const Icon(Icons.share_rounded),
      );
    }
    return OutlinedButton.icon(
      key: const ValueKey('movie-share-action'),
      onPressed: _preparing ? null : _share,
      icon: _preparing ? progress : const Icon(Icons.share_rounded),
      label: Text(_preparing ? 'Preparing…' : 'Share'),
    );
  }
}

class EpisodeShareButton extends StatefulWidget {
  const EpisodeShareButton({
    required this.target,
    this.shareAction = shareEpisode,
    this.iconOnly = false,
    super.key,
  });

  final EpisodeShareTarget target;
  final EpisodeShareAction shareAction;
  final bool iconOnly;

  @override
  State<EpisodeShareButton> createState() => _EpisodeShareButtonState();
}

class _EpisodeShareButtonState extends State<EpisodeShareButton> {
  Future<void>? _activeShare;
  bool _preparing = false;

  Future<void> _share() {
    final active = _activeShare;
    if (active != null) return active;
    setState(() => _preparing = true);
    late final Future<void> operation;
    operation = widget
        .shareAction(context, widget.target)
        .catchError((Object _) {
          if (!mounted) return;
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('The share card could not be prepared. Try again.'),
            ),
          );
        })
        .whenComplete(() {
          if (!mounted || !identical(_activeShare, operation)) return;
          setState(() {
            _activeShare = null;
            _preparing = false;
          });
        });
    _activeShare = operation;
    return operation;
  }

  @override
  Widget build(BuildContext context) {
    final progress = SizedBox.square(
      dimension: 18,
      child: CircularProgressIndicator(
        key: const ValueKey('episode-share-preparing'),
        strokeWidth: 2,
        color: widget.iconOnly ? Colors.white : null,
      ),
    );
    if (widget.iconOnly) {
      return IconButton(
        key: const ValueKey('episode-share-action'),
        tooltip: _preparing ? 'Preparing share card' : 'Share',
        onPressed: _preparing ? null : _share,
        icon: _preparing ? progress : const Icon(Icons.share_rounded),
      );
    }
    return OutlinedButton.icon(
      key: const ValueKey('episode-share-action'),
      onPressed: _preparing ? null : _share,
      icon: _preparing ? progress : const Icon(Icons.share_rounded),
      label: Text(_preparing ? 'Preparing…' : 'Share'),
    );
  }
}

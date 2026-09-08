import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_models.dart';
import '../application/notification_controller.dart';

Future<void> showAnnouncementDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const _AnnouncementDialog(),
);

class _AnnouncementDialog extends ConsumerStatefulWidget {
  const _AnnouncementDialog();

  @override
  ConsumerState<_AnnouncementDialog> createState() =>
      _AnnouncementDialogState();
}

class _AnnouncementDialogState extends ConsumerState<_AnnouncementDialog> {
  final _title = TextEditingController();
  final _message = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    if (_busy || _title.text.trim().isEmpty || _message.text.trim().isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(notificationRepositoryProvider)
          .publishAnnouncement(_title.text.trim(), _message.text.trim());
      if (mounted) {
        Navigator.pop(context);
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The announcement could not be published.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Publish announcement'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('announcement-title'),
          controller: _title,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Title'),
        ),
        TextField(
          key: const ValueKey('announcement-message'),
          controller: _message,
          maxLength: 300,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Message'),
        ),
        if (_error != null) Text(_error!),
        if (_busy) const LinearProgressIndicator(),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('announcement-publish'),
        onPressed: _busy ? null : _publish,
        child: const Text('Publish'),
      ),
    ],
  );
}

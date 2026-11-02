import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../profile/presentation/widgets/profile_avatar.dart';
import '../../social_media/domain/social_media_asset.dart';
import '../../social_media/presentation/social_media_picker.dart';
import '../application/message_controller.dart';
import '../data/message_image_upload.dart';
import '../data/message_send_timing.dart';
import '../data/message_image_download.dart';
import '../domain/message_models.dart';

class PrivateConversationScreen extends ConsumerStatefulWidget {
  const PrivateConversationScreen({
    required this.publicProfileId,
    this.initialPeer,
    this.onMessageSent,
    super.key,
  });

  final String publicProfileId;
  final MessagePeer? initialPeer;
  final ValueChanged<PrivateTextMessage>? onMessageSent;

  @override
  ConsumerState<PrivateConversationScreen> createState() =>
      _PrivateConversationScreenState();
}

class _PrivateConversationScreenState
    extends ConsumerState<PrivateConversationScreen>
    with WidgetsBindingObserver {
  static const _nearLatestThreshold = 120.0;
  static const _scrollDuration = Duration(milliseconds: 180);
  static const _conversationBackground = Color(0xFF020304);
  static final _conversationTheme = AppTheme.dark.copyWith(
    scaffoldBackgroundColor: _conversationBackground,
    appBarTheme: AppTheme.dark.appBarTheme.copyWith(
      backgroundColor: _conversationBackground,
    ),
    inputDecorationTheme: AppTheme.dark.inputDecorationTheme.copyWith(
      filled: false,
      fillColor: Colors.transparent,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    ),
  );

  final _text = TextEditingController();
  final _focus = FocusNode();
  final _historyScroll = ScrollController();
  SocialMediaAsset? _selectedMedia;
  var _hasDraft = false;
  List<PreparedPrivateMessageImage> _selectedImages = const [];
  List<ApprovedPrivateMessageImage?> _approvedImages = const [];
  var _imageGeneration = 0;
  var _processingImage = false;
  List<double>? _uploadProgress;
  String? _imageError;
  PrivateTextMessage? _replyingTo;
  PrivateTextMessage? _editingMessage;
  final _selectedMessageIds = <String>{};
  var _scrollGeneration = 0;
  var _keyboardAnchorScheduled = false;
  var _awaitingFirstKeyboardInset = false;
  Stopwatch? _composerTapTiming;
  Timer? _uploadProgressTimer;
  List<double>? _pendingUploadProgress;
  var _publishingImages = false;
  var _imageSendFailed = false;
  late final MessageRealtimeController _realtime;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _focus.addListener(_handleComposerFocus);
    _text.addListener(_handleDraftChange);
    _realtime = ref.read(messageRealtimeProvider.notifier);
    scheduleMicrotask(() {
      if (mounted) {
        _realtime.setActiveConversation(widget.publicProfileId);
      }
    });
    scheduleMicrotask(_refresh);
  }

  @override
  void didChangeMetrics() {
    if (!_awaitingFirstKeyboardInset || _keyboardAnchorScheduled) return;
    _keyboardAnchorScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _keyboardAnchorScheduled = false;
      if (!mounted || !_awaitingFirstKeyboardInset) return;
      final inset = View.of(context).viewInsets.bottom;
      if (inset > 0) {
        _awaitingFirstKeyboardInset = false;
        MessageInteractionTiming.mark(
          _composerTapTiming,
          'composer first keyboard inset',
        );
        _composerTapTiming = null;
      }
    });
  }

  void _handleComposerFocus() {
    if (_focus.hasFocus) {
      MessageInteractionTiming.mark(_composerTapTiming, 'composer focused');
      _awaitingFirstKeyboardInset = true;
      // Anchor once without adding a second animation on top of the platform
      // keyboard. Subsequent inset frames keep the latest item visible.
      _jumpToLatestAfterLayout();
    } else {
      _awaitingFirstKeyboardInset = false;
      _composerTapTiming = null;
    }
  }

  void _handleDraftChange() {
    final hasDraft = _text.text.trim().isNotEmpty;
    if (_hasDraft == hasDraft || !mounted) return;
    setState(() => _hasDraft = hasDraft);
  }

  bool get _isNearLatest {
    if (!_historyScroll.hasClients) return true;
    final position = _historyScroll.position;
    return position.pixels - position.minScrollExtent <= _nearLatestThreshold;
  }

  void _animateToLatest() {
    if (!_historyScroll.hasClients) return;
    final position = _historyScroll.position;
    final target = position.minScrollExtent;
    if ((target - position.pixels).abs() < 0.5) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(target);
      return;
    }
    unawaited(
      _historyScroll.animateTo(
        target,
        duration: _scrollDuration,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _jumpToLatestAfterLayout() {
    final generation = _scrollGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          generation != _scrollGeneration ||
          !_historyScroll.hasClients) {
        return;
      }
      _historyScroll.jumpTo(_historyScroll.position.minScrollExtent);
    });
  }

  void _handleConversationChange(
    PrivateConversationState? previous,
    PrivateConversationState next,
  ) {
    if (!next.loaded) return;
    if (previous == null || !previous.loaded) {
      _jumpToLatestAfterLayout();
      return;
    }
    final previousLatest = previous.items.isEmpty
        ? null
        : previous.items.first.id;
    final nextLatest = next.items.isEmpty ? null : next.items.first.id;
    if (nextLatest != previousLatest &&
        next.items.isNotEmpty &&
        next.items.first.deliveryState == PrivateMessageDeliveryState.pending &&
        next.items.first.isMine) {
      _jumpToLatestAfterLayout();
      return;
    }
    if (nextLatest != null &&
        nextLatest != previousLatest &&
        (_isNearLatest || next.items.first.isMine)) {
      final generation = _scrollGeneration;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || generation != _scrollGeneration) return;
        _animateToLatest();
      });
    }
  }

  Future<void> _loadOlder(PrivateConversationController controller) async {
    // The reversed list appends older records away from the bottom anchor, so
    // Flutter preserves the visible position without a compensating jump.
    await controller.loadOlder();
  }

  void _resetScrollLifecycle() {
    _scrollGeneration++;
  }

  void _refresh() {
    if (mounted) {
      unawaited(
        ref
            .read(privateConversationProvider(widget.publicProfileId).notifier)
            .refresh(),
      );
    }
  }

  @override
  void didUpdateWidget(covariant PrivateConversationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.publicProfileId == widget.publicProfileId) return;
    _resetScrollLifecycle();
    _text.clear();
    _clearContextualState();
    _selectedMedia = null;
    _clearImage();
    _realtime.setActiveConversation(widget.publicProfileId);
    scheduleMicrotask(_refresh);
  }

  Future<void> _send() async {
    final editing = _editingMessage;
    if (editing != null) {
      final updated = await ref
          .read(privateConversationProvider(widget.publicProfileId).notifier)
          .edit(editing.id, _text.text);
      if (!mounted || updated == null) return;
      setState(() {
        _editingMessage = null;
        _text.clear();
      });
      _focus.requestFocus();
      return;
    }
    if (_selectedImages.isNotEmpty) {
      await _sendImages();
      return;
    }
    final selectedMedia = _selectedMedia;
    final draft = _text.text;
    if (selectedMedia == null &&
        (draft.trim().isEmpty || draft.trim().length > 2000)) {
      return;
    }
    final reply = _replyingTo;
    final controller = ref.read(
      privateConversationProvider(widget.publicProfileId).notifier,
    );
    final timing = MessageSendTiming.start();
    final request = runZoned(
      () => selectedMedia == null
          ? controller.send(draft, replyToMessageId: reply?.id)
          : controller.sendMedia(selectedMedia, replyToMessageId: reply?.id),
      zoneValues: {messageSendTimingZoneKey: timing},
    );
    if (timing != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) timing.mark('T2 first frame after pending publication');
      });
    }
    if (selectedMedia == null && draft.trim().isNotEmpty) {
      setState(() {
        _text.clear();
        _replyingTo = null;
      });
      _focus.requestFocus();
    }
    final message = await request;
    if (!mounted || message == null) return;
    if (selectedMedia != null && identical(_selectedMedia, selectedMedia)) {
      setState(() => _selectedMedia = null);
    }
    widget.onMessageSent?.call(message);
    if (identical(_replyingTo, reply)) setState(() => _replyingTo = null);
    _focus.requestFocus();
  }

  Future<void> _pickMedia() async {
    final selected = await showSocialMediaPicker(context);
    if (!mounted || selected == null) return;
    setState(() {
      _clearImage();
      _selectedMedia = selected;
    });
  }

  Future<void> _retryImagePreparation(int index) async {
    final selected = _selectedImages[index];
    final retry = selected.retryPreparation;
    if (retry == null || _processingImage || _uploadProgress != null) return;
    final generation = _imageGeneration;
    setState(() => _processingImage = true);
    try {
      final ready = await retry();
      if (!mounted || generation != _imageGeneration) return;
      setState(() {
        _processingImage = false;
        _selectedImages = [..._selectedImages]..[index] = ready;
        _imageError = ready.preparationError;
      });
    } catch (_) {
      if (!mounted || generation != _imageGeneration) return;
      setState(() {
        _processingImage = false;
        _imageError = 'This photo could not be prepared. Remove it or retry.';
      });
    }
  }

  Future<void> _pickImage() async {
    final generation = ++_imageGeneration;
    final selectionTiming = MessageInteractionTiming.start(
      'photo picker requested',
    );
    setState(() {
      _processingImage = true;
      _imageError = null;
    });
    try {
      final picker = ref.read(privateMessageImagePickerProvider);
      final List<PreparedPrivateMessageImage> selected;
      if (picker is MultiPrivateMessageImagePicker) {
        selected = await (picker as MultiPrivateMessageImagePicker).pickMany();
      } else {
        final image = await picker.pick();
        selected = image == null ? const [] : [image];
      }
      if (!mounted || generation != _imageGeneration) return;
      MessageInteractionTiming.mark(selectionTiming, 'photo selected');
      setState(() {
        _processingImage = selected.any((image) => image.isPreparationPending);
        if (selected.isNotEmpty) {
          _selectedMedia = null;
          _selectedImages = selected;
          _approvedImages = List.filled(selected.length, null);
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || generation != _imageGeneration) return;
        MessageInteractionTiming.mark(selectionTiming, 'local preview visible');
        unawaited(_completeImagePreparation(generation));
      });
    } on MessageImageUploadFailure catch (error) {
      if (mounted && generation == _imageGeneration) {
        setState(() {
          _processingImage = false;
          _imageError = error.message;
        });
      }
    }
  }

  Future<void> _completeImagePreparation(int generation) async {
    final current = _selectedImages;
    if (!current.any((image) => image.isPreparationPending)) return;
    for (var index = 0; index < current.length; index++) {
      final complete = current[index].completePreparation;
      if (complete == null) continue;
      final ready = await complete();
      if (!mounted || generation != _imageGeneration) return;
      setState(() {
        _selectedImages = [..._selectedImages]..[index] = ready;
        _imageError ??= ready.preparationError;
      });
    }
    if (mounted && generation == _imageGeneration) {
      setState(() => _processingImage = false);
    }
  }

  Future<void> _chooseAttachment() async {
    final timing = MessageInteractionTiming.start('attachment tapped');
    var menuFrameLogged = false;
    final choice = await showModalBottomSheet<_MessageAttachment>(
      context: context,
      requestFocus: false,
      isScrollControlled: true,
      sheetAnimationStyle: AnimationStyle.noAnimation,
      builder: (context) {
        if (!menuFrameLogged) {
          menuFrameLogged = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            MessageInteractionTiming.mark(timing, 'attachment menu visible');
          });
        }
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  key: const ValueKey('choose-message-photo'),
                  leading: const Icon(Icons.photo_outlined),
                  title: const Text('Photo'),
                  onTap: () => Navigator.pop(context, _MessageAttachment.photo),
                ),
                ListTile(
                  key: const ValueKey('choose-message-gif-sticker'),
                  leading: const Icon(Icons.gif_box_outlined),
                  title: const Text('GIF or Sticker'),
                  onTap: () =>
                      Navigator.pop(context, _MessageAttachment.socialMedia),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    if (choice != null) _focus.unfocus();
    switch (choice) {
      case _MessageAttachment.photo:
        await _pickImage();
      case _MessageAttachment.socialMedia:
        await _pickMedia();
      case null:
        return;
    }
  }

  Future<void> _sendImages() async {
    final selected = _selectedImages;
    if (selected.isEmpty) return;
    for (final image in selected) {
      if (image.preparationError != null) {
        setState(() => _imageError = image.preparationError);
        return; // Never silently publish a partial group.
      }
    }
    final generation = _imageGeneration;
    final approved = List<ApprovedPrivateMessageImage?>.from(_approvedImages);
    final repository = ref.read(messageImageUploadRepositoryProvider);
    final uploadTiming = MessageInteractionTiming.start('photo upload started');
    try {
      setState(() {
        _publishingImages = true;
        _imageSendFailed = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && generation == _imageGeneration) {
          MessageInteractionTiming.mark(uploadTiming, 'photo pending visible');
        }
      });
      if (approved.any((image) => image == null)) {
        setState(() {
          _uploadProgress = List.filled(selected.length, 0);
          _imageError = null;
        });
        var nextIndex = 0;
        Future<void> uploadWorker() async {
          while (nextIndex < selected.length) {
            final index = nextIndex++;
            if (approved[index] != null) continue;
            approved[index] = await repository.upload(
              recipientPublicProfileId: widget.publicProfileId,
              image: selected[index],
              onProgress: (progress) =>
                  _queueUploadProgress(generation, index, progress.clamp(0, 1)),
              isCancelled: () => !mounted || generation != _imageGeneration,
            );
          }
        }

        await Future.wait(
          List.generate(selected.length.clamp(1, 3), (_) => uploadWorker()),
        );
        if (!mounted || generation != _imageGeneration) return;
        _cancelQueuedUploadProgress();
        MessageInteractionTiming.mark(uploadTiming, 'photo upload completed');
        setState(() {
          _approvedImages = approved;
          _uploadProgress = List.filled(selected.length, 1);
        });
      }
      final acknowledgementTiming = MessageInteractionTiming.start(
        'photo acknowledgement started',
      );
      final message = await ref
          .read(privateConversationProvider(widget.publicProfileId).notifier)
          .sendImages(
            approved
                .whereType<ApprovedPrivateMessageImage>()
                .map((image) => image.uploadId)
                .toList(growable: false),
            replyToMessageId: _replyingTo?.id,
          );
      MessageInteractionTiming.mark(
        acknowledgementTiming,
        'photo acknowledgement completed',
      );
      if (!mounted || generation != _imageGeneration || message == null) {
        if (mounted && generation == _imageGeneration) {
          setState(() {
            _uploadProgress = null;
            _imageSendFailed = true;
            _imageError = 'Photos not sent. Tap Send to retry.';
          });
        }
        return;
      }
      setState(() => _clearImage());
      widget.onMessageSent?.call(message);
      if (_replyingTo != null) setState(() => _replyingTo = null);
      _focus.requestFocus();
    } on MessageImageUploadCancelled {
      _cancelQueuedUploadProgress();
      // The user removed the local selection; no message is created.
    } on MessageImageUploadFailure catch (error) {
      _cancelQueuedUploadProgress();
      await _cancelApprovedImages(repository, approved);
      if (mounted && generation == _imageGeneration) {
        setState(() {
          _uploadProgress = null;
          _imageSendFailed = true;
          _imageError = error.message;
        });
      }
    } catch (_) {
      _cancelQueuedUploadProgress();
      await _cancelApprovedImages(repository, approved);
      if (mounted && generation == _imageGeneration) {
        setState(() {
          _uploadProgress = null;
          _imageSendFailed = true;
          _imageError = 'Photos not sent. Check your connection and try again.';
        });
      }
    }
  }

  void _queueUploadProgress(int generation, int index, double progress) {
    if (!mounted || generation != _imageGeneration) return;
    final visible = _uploadProgress;
    if (visible == null) return;
    final pending = _pendingUploadProgress ?? List<double>.from(visible);
    pending[index] = progress;
    _pendingUploadProgress = pending;
    if (_uploadProgressTimer != null) return;
    _uploadProgressTimer = Timer(const Duration(milliseconds: 16), () {
      _uploadProgressTimer = null;
      final next = _pendingUploadProgress;
      _pendingUploadProgress = null;
      if (!mounted || generation != _imageGeneration || next == null) return;
      setState(() => _uploadProgress = next);
    });
  }

  void _cancelQueuedUploadProgress() {
    _uploadProgressTimer?.cancel();
    _uploadProgressTimer = null;
    _pendingUploadProgress = null;
  }

  void _clearImage() {
    _imageGeneration++;
    _cancelQueuedUploadProgress();
    _selectedImages = const [];
    _approvedImages = const [];
    _processingImage = false;
    _uploadProgress = null;
    _imageError = null;
    _publishingImages = false;
    _imageSendFailed = false;
  }

  Future<void> _cancelApprovedImages(
    MessageImageUploadRepository repository,
    List<ApprovedPrivateMessageImage?> approved,
  ) async {
    await Future.wait(
      approved.whereType<ApprovedPrivateMessageImage>().map(
        (image) => repository.cancel(image.uploadId),
      ),
    );
  }

  void _removeSelectedImage(int index) {
    if (index < 0 || index >= _selectedImages.length) return;
    _imageGeneration++;
    _cancelQueuedUploadProgress();
    setState(() {
      _selectedImages = [..._selectedImages]..removeAt(index);
      _approvedImages = List.filled(_selectedImages.length, null);
      _processingImage = false;
      _uploadProgress = null;
      _imageError = null;
      _publishingImages = false;
      _imageSendFailed = false;
    });
  }

  void _cancelPendingImages() {
    setState(_clearImage);
  }

  void _clearContextualState() {
    _replyingTo = null;
    _editingMessage = null;
    _selectedMessageIds.clear();
  }

  Future<void> _showMessageActions(
    PrivateTextMessage message,
    PrivateConversationState conversation,
  ) async {
    final choice = await showModalBottomSheet<_MessageActionChoice>(
      context: context,
      showDragHandle: true,
      builder: (context) =>
          _MessageActionSheet(message: message, canSend: conversation.canSend),
    );
    if (!mounted || choice == null) return;
    final controller = ref.read(
      privateConversationProvider(widget.publicProfileId).notifier,
    );
    switch (choice.action) {
      case _MessageAction.react:
        await controller.react(
          message.id,
          message.myReaction == choice.reaction ? null : choice.reaction,
        );
      case _MessageAction.reply:
        setState(() {
          _editingMessage = null;
          _replyingTo = message;
        });
        _focus.requestFocus();
      case _MessageAction.edit:
        setState(() {
          _replyingTo = null;
          _editingMessage = message;
          _selectedMedia = null;
          _clearImage();
          _text.text = message.body;
          _text.selection = TextSelection.collapsed(offset: _text.text.length);
        });
        _focus.requestFocus();
      case _MessageAction.info:
        await _showMessageInfo(controller, message);
      case _MessageAction.forward:
        await _showForwardTargets(controller, message);
      case _MessageAction.pin:
        await controller.setPin(message.id, !message.pinned);
      case _MessageAction.star:
        await controller.setStar(message.id, !message.starred);
      case _MessageAction.select:
        setState(() => _selectedMessageIds.add(message.id));
      case _MessageAction.download:
        await _downloadMessageImage(message);
      case _MessageAction.delete:
        await _showDeleteOptions(controller, message);
    }
  }

  Future<void> _showMessageInfo(
    PrivateConversationController controller,
    PrivateTextMessage message,
  ) async {
    final info = await controller.info(message.id);
    if (!mounted || info == null) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Message info'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MessageInfoRow(
              label: 'Sent',
              value: _messageInfoTime(info.sentAt),
            ),
            _MessageInfoRow(
              label: 'Delivered',
              value: info.deliveredAt == null
                  ? '—'
                  : _messageInfoTime(info.deliveredAt!),
            ),
            _MessageInfoRow(
              label: 'Read',
              value: info.readAt == null ? '—' : _messageInfoTime(info.readAt!),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _showForwardTargets(
    PrivateConversationController controller,
    PrivateTextMessage message,
  ) async {
    final targets = await controller.forwardTargets();
    if (!mounted) return;
    final target = await showModalBottomSheet<MessagePeer>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Forward to')),
            if (targets.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No available connections.'),
              ),
            for (final peer in targets)
              ListTile(
                leading: ProfileAvatar(
                  identityKey: peer.publicProfileId,
                  name: peer.displayName,
                  avatarRef: peer.avatarRef,
                  size: 36,
                ),
                title: Text(peer.displayName),
                onTap: () => Navigator.pop(context, peer),
              ),
          ],
        ),
      ),
    );
    if (!mounted || target == null) return;
    final sent = await controller.forward(message.id, target.publicProfileId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(sent ? 'Message forwarded.' : 'Message not forwarded.'),
      ),
    );
  }

  Future<void> _showDeleteOptions(
    PrivateConversationController controller,
    PrivateTextMessage message,
  ) async {
    final canDeleteForEveryone =
        message.isMine &&
        DateTime.now().difference(message.createdAt) <=
            const Duration(minutes: 15);
    final scope = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('delete-message-for-me'),
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete for me'),
              onTap: () => Navigator.pop(context, 'ME'),
            ),
            if (canDeleteForEveryone)
              ListTile(
                key: const ValueKey('delete-message-for-everyone'),
                leading: const Icon(Icons.delete_forever_outlined),
                title: const Text('Delete for everyone'),
                onTap: () => Navigator.pop(context, 'EVERYONE'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || scope == null) return;
    await controller.deleteMessage(message.id, scope);
  }

  Future<void> _downloadMessageImage(PrivateTextMessage message) async {
    final image = message.image;
    if (image == null) return;
    try {
      await ref.read(messageImageDownloaderProvider).save(image.mediaRef);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Photo saved to Pictures/TOBY TV.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Photo could not be saved.')),
        );
      }
    }
  }

  Future<void> _bulkStar(PrivateConversationController controller) async {
    final selected = [..._selectedMessageIds];
    for (final id in selected) {
      await controller.setStar(id, true);
    }
    if (mounted) setState(() => _selectedMessageIds.clear());
  }

  Future<void> _bulkDelete(PrivateConversationController controller) async {
    final selected = [..._selectedMessageIds];
    for (final id in selected) {
      await controller.deleteMessage(id, 'ME');
    }
    if (mounted) setState(() => _selectedMessageIds.clear());
  }

  @override
  void dispose() {
    _resetScrollLifecycle();
    WidgetsBinding.instance.removeObserver(this);
    _focus.removeListener(_handleComposerFocus);
    _text.removeListener(_handleDraftChange);
    _imageGeneration++;
    _uploadProgressTimer?.cancel();
    _realtime.setActiveConversation(null);
    _historyScroll.dispose();
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      privateConversationProvider(widget.publicProfileId),
      _handleConversationChange,
    );
    ref.listen(messagingOwnerProvider, (previous, next) {
      if (previous != next) {
        _resetScrollLifecycle();
        _text.clear();
        _clearContextualState();
        _clearImage();
        if (_selectedMedia != null) {
          scheduleMicrotask(() {
            if (mounted) setState(() => _selectedMedia = null);
          });
        }
        if (next != null) scheduleMicrotask(_refresh);
      }
    });
    final state = ref.watch(
      privateConversationProvider(widget.publicProfileId),
    );
    final controller = ref.read(
      privateConversationProvider(widget.publicProfileId).notifier,
    );
    final peer = state.peer ?? widget.initialPeer;
    final imageBusy = _processingImage || _uploadProgress != null;
    final selecting = _selectedMessageIds.isNotEmpty;
    final canPublish =
        _hasDraft ||
        _selectedMedia != null ||
        _selectedImages.isNotEmpty ||
        _editingMessage != null;
    return Theme(
      data: _conversationTheme,
      child: Scaffold(
        backgroundColor: _conversationBackground,
        appBar: AppBar(
          leading: selecting
              ? IconButton(
                  key: const ValueKey('exit-message-selection'),
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _selectedMessageIds.clear()),
                )
              : null,
          title: selecting
              ? Text('${_selectedMessageIds.length} selected')
              : Row(
                  children: [
                    if (peer != null) ...[
                      Semantics(
                        label: '${peer.displayName} conversation',
                        child: ProfileAvatar(
                          identityKey: peer.publicProfileId,
                          name: peer.displayName,
                          avatarRef: peer.avatarRef,
                          size: 32,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(child: Text(peer?.displayName ?? 'Conversation')),
                  ],
                ),
          actions: selecting
              ? [
                  IconButton(
                    key: const ValueKey('bulk-star-messages'),
                    tooltip: 'Star selected',
                    onPressed: () => unawaited(_bulkStar(controller)),
                    icon: const Icon(Icons.star_outline),
                  ),
                  IconButton(
                    key: const ValueKey('bulk-delete-messages'),
                    tooltip: 'Delete selected for me',
                    onPressed: () => unawaited(_bulkDelete(controller)),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ]
              : null,
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (state.loading) const LinearProgressIndicator(),
              if (state.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(child: Text(state.error!)),
                      if (!state.loaded)
                        TextButton(
                          onPressed: controller.refresh,
                          child: const Text('Retry'),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: RepaintBoundary(
                  child: ListView.builder(
                    key: const ValueKey('private-message-history'),
                    controller: _historyScroll,
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    itemCount:
                        state.items.length +
                        (_publishingImages ? 1 : 0) +
                        (state.nextCursor != null ? 1 : 0) +
                        (state.loaded &&
                                state.items.isEmpty &&
                                !_publishingImages
                            ? 1
                            : 0),
                    itemBuilder: (context, index) {
                      if (_publishingImages && index == 0) {
                        return _PendingMessageImagesBubble(
                          images: _selectedImages,
                          progress: _uploadProgress,
                          failed: _imageSendFailed,
                          onRetry: _imageSendFailed && state.canSend
                              ? () => unawaited(_sendImages())
                              : null,
                          onCancel: _cancelPendingImages,
                        );
                      }
                      final contentIndex = index - (_publishingImages ? 1 : 0);
                      final hasOlderControl = state.nextCursor != null;
                      if (contentIndex < state.items.length) {
                        final message = state.items[contentIndex];
                        return _MessageBubble(
                          key: ValueKey(message.id),
                          message: message,
                          receiptStatus: message.isMine
                              ? state.peerReceipt.statusFor(message)
                              : null,
                          selected: _selectedMessageIds.contains(message.id),
                          onTap: selecting
                              ? () => setState(() {
                                  if (!_selectedMessageIds.remove(message.id)) {
                                    _selectedMessageIds.add(message.id);
                                  }
                                })
                              : null,
                          onLongPress: () => selecting
                              ? setState(
                                  () => _selectedMessageIds.add(message.id),
                                )
                              : unawaited(_showMessageActions(message, state)),
                          onRetry:
                              message.deliveryState ==
                                  PrivateMessageDeliveryState.failed
                              ? () => unawaited(
                                  controller.send(
                                    message.body,
                                    replyToMessageId: message.replyTo?.id,
                                  ),
                                )
                              : null,
                        );
                      }
                      if (hasOlderControl &&
                          contentIndex == state.items.length) {
                        return TextButton(
                          onPressed: state.loadingMore
                              ? null
                              : () => unawaited(_loadOlder(controller)),
                          child: state.loadingMore
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Load older messages'),
                        );
                      }
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Start the conversation.',
                          textAlign: TextAlign.center,
                        ),
                      );
                    },
                  ),
                ),
              ),
              if (selecting)
                const SizedBox.shrink()
              else if (state.loaded && !state.canSend)
                const Padding(
                  key: ValueKey('messaging-restricted'),
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Messaging is unavailable for this profile.',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.055),
                    border: Border(
                      top: BorderSide(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_editingMessage case final message?)
                        _ComposerContextBanner(
                          key: const ValueKey('editing-message-banner'),
                          title: 'Editing message',
                          preview: message.body,
                          onClose: () => setState(() {
                            _editingMessage = null;
                            _text.clear();
                          }),
                        )
                      else if (_replyingTo case final message?)
                        _ComposerContextBanner(
                          key: const ValueKey('replying-message-banner'),
                          title:
                              'Replying to ${message.isMine ? 'yourself' : peer?.displayName ?? 'message'}',
                          preview: _messageSafePreview(message),
                          onClose: () => setState(() => _replyingTo = null),
                        ),
                      if (_selectedMedia case final media?)
                        _SelectedMessageMedia(
                          asset: media,
                          onRemove: state.sending
                              ? null
                              : () => setState(() => _selectedMedia = null),
                        ),
                      if (_selectedImages.isNotEmpty && !_publishingImages)
                        _SelectedMessageImages(
                          images: _selectedImages,
                          busy: imageBusy || state.sending,
                          progress: _uploadProgress,
                          onRemove: _removeSelectedImage,
                          onRetry: _retryImagePreparation,
                        ),
                      if (_processingImage)
                        const Padding(
                          key: ValueKey('message-image-processing'),
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('Preparing photo…'),
                        ),
                      if (_imageError != null)
                        Padding(
                          key: const ValueKey('message-image-error'),
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(_imageError!),
                        ),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.055),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.11),
                          ),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              key: const ValueKey('message-media-picker'),
                              tooltip: 'Add photo, GIF, or sticker',
                              onPressed:
                                  state.sending ||
                                      imageBusy ||
                                      !state.canSend ||
                                      _editingMessage != null
                                  ? null
                                  : _chooseAttachment,
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                            Expanded(
                              child: TextField(
                                key: const ValueKey('message-composer'),
                                controller: _text,
                                focusNode: _focus,
                                // A pending acknowledgement must not prevent
                                // composing the next message. Only publishing
                                // is serialized, never text entry or focus.
                                enabled: state.canSend,
                                maxLength: 2000,
                                minLines: 1,
                                maxLines: 4,
                                onTap: () {
                                  _composerTapTiming ??=
                                      MessageInteractionTiming.start(
                                        'composer tapped',
                                      );
                                },
                                decoration: const InputDecoration(
                                  hintText: 'Type a message...',
                                  counterText: '',
                                ),
                                onSubmitted: (_) =>
                                    imageBusy ||
                                        !state.canSend ||
                                        (state.sending &&
                                            _selectedMedia != null)
                                    ? null
                                    : _send(),
                              ),
                            ),
                            IconButton(
                              key: const ValueKey('send-message'),
                              tooltip: 'Send',
                              onPressed:
                                  imageBusy ||
                                      !state.canSend ||
                                      (state.sending &&
                                          (_selectedMedia != null ||
                                              _editingMessage != null))
                                  ? null
                                  : !canPublish
                                  ? null
                                  : _send,
                              icon:
                                  state.sending &&
                                      (_selectedMedia != null ||
                                          _editingMessage != null)
                                  ? const SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.send_rounded),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    required this.selected,
    this.receiptStatus,
    this.onTap,
    this.onLongPress,
    this.onRetry,
  });

  final PrivateTextMessage message;
  final PrivateMessageReceiptStatus? receiptStatus;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final sticker = message.type == PrivateMessageType.sticker;
    final framedMedia =
        message.type == PrivateMessageType.image ||
        message.type == PrivateMessageType.gif;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: ColoredBox(
        color: selected
            ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.14)
            : Colors.transparent,
        child: Align(
          alignment: message.isMine
              ? Alignment.centerRight
              : Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 520),
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: sticker
                ? const EdgeInsets.all(4)
                : framedMedia
                ? const EdgeInsets.fromLTRB(3, 3, 3, 7)
                : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: sticker
                  ? Colors.transparent
                  : framedMedia
                  ? Colors.black
                  : message.isMine
                  ? Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.32)
                  : const Color(0xFF171A1F),
              borderRadius: BorderRadius.circular(14),
              border: framedMedia
                  ? Border.all(color: Colors.white.withValues(alpha: 0.10))
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (message.forwarded)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'Forwarded',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                if (message.replyTo case final reply?)
                  _ReplyQuote(preview: reply),
                if (message.deletedForEveryone)
                  const Text(
                    'This message was deleted',
                    key: ValueKey('deleted-message-tombstone'),
                    style: TextStyle(fontStyle: FontStyle.italic),
                  )
                else if (message.type == PrivateMessageType.text)
                  Text(message.body)
                else if (message.type == PrivateMessageType.image)
                  _PrivateMessageImage(message: message)
                else
                  _PrivateMessageMedia(message: message),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _messageTime(message.createdAt),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    if (message.deliveryState ==
                        PrivateMessageDeliveryState.pending) ...[
                      const SizedBox(width: 5),
                      const Text(
                        'Sending',
                        key: ValueKey('message-pending-state'),
                      ),
                    ] else if (message.deliveryState ==
                        PrivateMessageDeliveryState.failed) ...[
                      const SizedBox(width: 5),
                      TextButton(
                        key: const ValueKey('message-retry-action'),
                        onPressed: onRetry,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Retry'),
                      ),
                    ] else if (receiptStatus != null) ...[
                      const SizedBox(width: 5),
                      Text(
                        _receiptLabel(receiptStatus!),
                        key: ValueKey('message-receipt-${message.id}'),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                    if (message.editedAt != null) ...[
                      const SizedBox(width: 5),
                      Text(
                        'Edited',
                        key: ValueKey('message-edited-${message.id}'),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                    if (message.pinned) ...[
                      const SizedBox(width: 5),
                      const Icon(Icons.push_pin_outlined, size: 13),
                    ],
                  ],
                ),
                if (message.reactions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 4,
                      children: [
                        for (final reaction in message.reactions)
                          Container(
                            key: ValueKey(
                              'message-reaction-${message.id}-${reaction.reaction}',
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: reaction.reactedByViewer
                                  ? Theme.of(
                                      context,
                                    ).colorScheme.primaryContainer
                                  : Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${reaction.reaction} ${reaction.count}',
                            ),
                          ),
                      ],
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

class _SelectedMessageMedia extends StatelessWidget {
  const _SelectedMessageMedia({required this.asset, required this.onRemove});

  final SocialMediaAsset asset;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Stack(
      children: [
        ConstrainedBox(
          key: ValueKey('selected-message-media-${asset.mediaId}'),
          constraints: BoxConstraints(
            maxWidth: asset.type == SocialMediaAssetType.sticker ? 140 : 220,
            maxHeight: asset.type == SocialMediaAssetType.sticker ? 140 : 180,
          ),
          child: SocialMediaPreview(asset: asset),
        ),
        Positioned(
          right: 0,
          top: 0,
          child: IconButton.filledTonal(
            key: const ValueKey('remove-message-media'),
            tooltip: 'Remove media',
            onPressed: onRemove,
            icon: const Icon(Icons.close),
          ),
        ),
      ],
    ),
  );
}

class _PrivateMessageMedia extends StatelessWidget {
  const _PrivateMessageMedia({required this.message});

  final PrivateTextMessage message;

  @override
  Widget build(BuildContext context) {
    final media = message.media!;
    return ConstrainedBox(
      key: ValueKey('private-message-media-${message.id}'),
      constraints: BoxConstraints(
        maxWidth: media.type == SocialMediaAssetType.sticker ? 180 : 280,
        maxHeight: media.type == SocialMediaAssetType.sticker ? 180 : 240,
      ),
      child: SocialMediaPreview(asset: media),
    );
  }
}

class _PrivateMessageImage extends StatelessWidget {
  const _PrivateMessageImage({required this.message});

  final PrivateTextMessage message;

  @override
  Widget build(BuildContext context) {
    final images = message.images.isNotEmpty
        ? message.images
        : [message.image!];
    if (images.length > 1) {
      return _MessageImageGallery(images: images, messageId: message.id);
    }
    final image = images.single;
    final decodeWidth = (280 * MediaQuery.devicePixelRatioOf(context)).round();
    return GestureDetector(
      onTap: () => _openMessageGallery(context, images),
      child: ConstrainedBox(
        key: ValueKey('private-message-image-${message.id}'),
        constraints: const BoxConstraints(maxWidth: 280, maxHeight: 300),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: AspectRatio(
            aspectRatio: image.width / image.height,
            child: Image.network(
              image.mediaRef,
              cacheWidth: decodeWidth,
              fit: BoxFit.contain,
              semanticLabel: image.altText ?? 'Photo message',
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const ColoredBox(
                      color: Color(0xFF111214),
                      child: Center(child: CircularProgressIndicator()),
                    ),
              errorBuilder: (context, error, stackTrace) => const ColoredBox(
                key: ValueKey('private-message-image-fallback'),
                color: Color(0xFF111214),
                child: Center(child: Icon(Icons.broken_image_outlined)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageImageGallery extends StatelessWidget {
  const _MessageImageGallery({required this.images, required this.messageId});

  final List<PrivateMessageImageAsset> images;
  final String messageId;

  @override
  Widget build(BuildContext context) {
    final visible = images.take(4).toList(growable: false);
    final pixelWidth = (210 * MediaQuery.devicePixelRatioOf(context)).round();
    return Semantics(
      button: true,
      label: '${images.length} photos. Open gallery.',
      child: GestureDetector(
        key: ValueKey('private-message-gallery-$messageId'),
        onTap: () => _openMessageGallery(context, images),
        child: SizedBox(
          width: 270,
          height: 228,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (var index = 0; index < visible.length; index++)
                Transform.translate(
                  offset: Offset(
                    (index - (visible.length - 1) / 2) * 13,
                    (visible.length - 1 - index) * -5,
                  ),
                  child: Transform.rotate(
                    angle: (index - (visible.length - 1) / 2) * 0.045,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: SizedBox(
                        width: 205,
                        height: 210,
                        child: Image.network(
                          visible[index].previewRef,
                          cacheWidth: pixelWidth,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const ColoredBox(
                            color: Color(0xFF111214),
                            child: Center(
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (images.length > visible.length)
                Positioned(
                  right: 20,
                  bottom: 14,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.76),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Text('+${images.length - visible.length}'),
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

void _openMessageGallery(
  BuildContext context,
  List<PrivateMessageImageAsset> images,
) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _MessageGalleryViewer(images: images),
    ),
  );
}

class _MessageGalleryViewer extends StatefulWidget {
  const _MessageGalleryViewer({required this.images});

  final List<PrivateMessageImageAsset> images;

  @override
  State<_MessageGalleryViewer> createState() => _MessageGalleryViewerState();
}

class _MessageGalleryViewerState extends State<_MessageGalleryViewer> {
  var _index = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('private-message-gallery-viewer'),
    backgroundColor: Colors.black,
    body: SafeArea(
      child: Stack(
        children: [
          PageView.builder(
            itemCount: widget.images.length,
            onPageChanged: (index) => setState(() => _index = index),
            itemBuilder: (context, index) => InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Center(
                child: Image.network(
                  widget.images[index].mediaRef,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white70,
                    size: 44,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 8,
            top: 8,
            child: IconButton(
              key: const ValueKey('close-message-gallery'),
              tooltip: 'Close gallery',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close, color: Colors.white, size: 30),
            ),
          ),
          if (widget.images.length > 1)
            Positioned(
              top: 18,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Text(
                  '${_index + 1} / ${widget.images.length}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _PendingMessageImagesBubble extends StatelessWidget {
  const _PendingMessageImagesBubble({
    required this.images,
    required this.progress,
    required this.failed,
    required this.onCancel,
    this.onRetry,
  });

  final List<PreparedPrivateMessageImage> images;
  final List<double>? progress;
  final bool failed;
  final VoidCallback onCancel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      key: const ValueKey('pending-message-images-bubble'),
      constraints: const BoxConstraints(maxWidth: 360),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _SelectedMessageImages(
            images: images,
            busy: true,
            progress: progress,
            onRemove: (_) => onCancel(),
            onRetry: (_) {},
          ),
          const SizedBox(height: 4),
          if (failed)
            TextButton(
              key: const ValueKey('pending-message-images-retry'),
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: Colors.redAccent,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Not sent · Retry'),
            )
          else
            const Text(
              'Sending',
              key: ValueKey('pending-message-images-state'),
            ),
        ],
      ),
    ),
  );
}

class _SelectedMessageImages extends StatelessWidget {
  const _SelectedMessageImages({
    required this.images,
    required this.busy,
    required this.onRemove,
    required this.onRetry,
    this.progress,
  });

  final List<PreparedPrivateMessageImage> images;
  final bool busy;
  final List<double>? progress;
  final ValueChanged<int> onRemove;
  final ValueChanged<int> onRetry;

  @override
  Widget build(BuildContext context) {
    final values = progress;
    final combinedProgress = values == null || values.isEmpty
        ? null
        : values.reduce((a, b) => a + b) / values.length;
    return SizedBox(
      key: const ValueKey('selected-message-images'),
      height: 112,
      child: Stack(
        children: [
          ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(right: 8),
            itemCount: images.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) => Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    key: index == 0
                        ? const ValueKey('selected-message-image')
                        : null,
                    width: 88,
                    height: 104,
                    child: images[index].preparationError == null
                        ? Image.memory(
                            images[index].bytes,
                            cacheWidth:
                                (88 * MediaQuery.devicePixelRatioOf(context))
                                    .round(),
                            cacheHeight:
                                (104 * MediaQuery.devicePixelRatioOf(context))
                                    .round(),
                            fit: BoxFit.cover,
                          )
                        : ColoredBox(
                            color: const Color(0xFF17191C),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.broken_image_outlined,
                                  size: 24,
                                ),
                                TextButton(
                                  onPressed: busy ? null : () => onRetry(index),
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
                Positioned(
                  right: 2,
                  top: 2,
                  child: IconButton.filled(
                    key: index == 0
                        ? const ValueKey('remove-message-image')
                        : ValueKey('remove-message-image-$index'),
                    tooltip: busy
                        ? 'Cancel photo upload'
                        : 'Remove photo ${index + 1}',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onRemove(index),
                    icon: const Icon(Icons.close, size: 16),
                  ),
                ),
              ],
            ),
          ),
          if (combinedProgress case final value?)
            Positioned(
              left: 0,
              right: 8,
              bottom: 0,
              child: LinearProgressIndicator(
                key: const ValueKey('message-image-upload-progress'),
                value: value < 1 ? value : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _MessageActionSheet extends StatelessWidget {
  const _MessageActionSheet({required this.message, required this.canSend});

  static const reactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
  final PrivateTextMessage message;
  final bool canSend;

  @override
  Widget build(BuildContext context) {
    final editEligible =
        message.isMine &&
        message.type == PrivateMessageType.text &&
        !message.deletedForEveryone &&
        DateTime.now().difference(message.createdAt) <=
            const Duration(seconds: 60);
    final actions = <(_MessageAction, IconData, String)>[
      if (canSend && !message.deletedForEveryone)
        (_MessageAction.reply, Icons.reply_outlined, 'Reply'),
      if (editEligible) (_MessageAction.edit, Icons.edit_outlined, 'Edit'),
      if (message.isMine)
        (_MessageAction.info, Icons.info_outline, 'Message info'),
      if (canSend &&
          !message.deletedForEveryone &&
          message.type != PrivateMessageType.image)
        (_MessageAction.forward, Icons.forward_outlined, 'Forward'),
      (
        _MessageAction.pin,
        message.pinned ? Icons.push_pin : Icons.push_pin_outlined,
        message.pinned ? 'Unpin' : 'Pin',
      ),
      (
        _MessageAction.star,
        message.starred ? Icons.star : Icons.star_outline,
        message.starred ? 'Unstar' : 'Star',
      ),
      (_MessageAction.select, Icons.check_circle_outline, 'Select'),
      if (message.type == PrivateMessageType.image &&
          !message.deletedForEveryone)
        (_MessageAction.download, Icons.download_outlined, 'Download'),
      (_MessageAction.delete, Icons.delete_outline, 'Delete'),
    ];
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!message.deletedForEveryone) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final reaction in reactions)
                    IconButton(
                      key: ValueKey('react-$reaction'),
                      tooltip: 'React $reaction',
                      onPressed: () => Navigator.pop(
                        context,
                        _MessageActionChoice(
                          _MessageAction.react,
                          reaction: reaction,
                        ),
                      ),
                      icon: Text(
                        reaction,
                        style: const TextStyle(fontSize: 24),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
          ],
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final action in actions)
                  ListTile(
                    key: ValueKey('message-action-${action.$1.name}'),
                    dense: true,
                    leading: Icon(action.$2),
                    title: Text(action.$3),
                    onTap: () =>
                        Navigator.pop(context, _MessageActionChoice(action.$1)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ComposerContextBanner extends StatelessWidget {
  const _ComposerContextBanner({
    super.key,
    required this.title,
    required this.preview,
    required this.onClose,
  });

  final String title;
  final String preview;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(left: 12),
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 3,
        ),
      ),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.labelMedium),
              Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        IconButton(
          key: const ValueKey('cancel-composer-context'),
          onPressed: onClose,
          icon: const Icon(Icons.close),
        ),
      ],
    ),
  );
}

class _ReplyQuote extends StatelessWidget {
  const _ReplyQuote({required this.preview});

  final PrivateMessageReplyPreview preview;

  @override
  Widget build(BuildContext context) => Container(
    key: ValueKey('reply-quote-${preview.id}'),
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      preview.label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}

class _MessageInfoRow extends StatelessWidget {
  const _MessageInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(value),
      ],
    ),
  );
}

enum _MessageAction {
  react,
  reply,
  edit,
  info,
  forward,
  pin,
  star,
  select,
  download,
  delete,
}

class _MessageActionChoice {
  const _MessageActionChoice(this.action, {this.reaction});

  final _MessageAction action;
  final String? reaction;
}

enum _MessageAttachment { photo, socialMedia }

String _receiptLabel(PrivateMessageReceiptStatus value) => switch (value) {
  PrivateMessageReceiptStatus.sent => 'Sent',
  PrivateMessageReceiptStatus.delivered => 'Delivered',
  PrivateMessageReceiptStatus.read => 'Read',
};

String _messageTime(DateTime value) {
  final local = value.toLocal();
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.hour}:$minute';
}

String _messageInfoTime(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${local.hour >= 12 ? 'PM' : 'AM'}';
}

String _messageSafePreview(PrivateTextMessage message) {
  if (message.deletedForEveryone) return 'Original message unavailable';
  return switch (message.type) {
    PrivateMessageType.text => message.body,
    PrivateMessageType.image => 'Photo',
    PrivateMessageType.gif => 'GIF',
    PrivateMessageType.sticker => 'Sticker',
  };
}

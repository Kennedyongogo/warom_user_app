import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

import '../../models/person.dart';
import '../../models/profile.dart';
import '../../services/call_launcher.dart';
import '../../services/warom_api.dart';
import '../../services/warom_auth.dart';
import '../../services/warom_realtime.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/person_widgets.dart';
import '../profile/person_profile_page.dart';

class ConversationPage extends StatefulWidget {
  final String conversationId;
  final String title;
  final Person? other;

  const ConversationPage({
    super.key,
    required this.conversationId,
    required this.title,
    this.other,
  });

  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _picker = ImagePicker();
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();

  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  Object? _error;
  bool _sending = false;
  bool _peerTyping = false;
  bool _recording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  Timer? _typingDebounce;
  String? _playingUrl;
  bool _isPlaying = false;

  StreamSubscription<JsonMap>? _msgSub;
  StreamSubscription<JsonMap>? _typingSub;
  StreamSubscription<PlayerState>? _playerSub;

  static const _stickers = <String>[
    '❤️', '🔥', '😍', '😘', '🥰', '🌹', '✨', '🥂',
    '💃', '🎉', '💋', '🫶', '😊', '🤗', '👑', '💎',
  ];

  static const _gifs = <({String label, String url})>[
    (label: 'Hey!', url: 'https://media.giphy.com/media/ASd0Ukj0y3qMM/giphy.gif'),
    (label: 'Hearts', url: 'https://media.giphy.com/media/26BRv0ThflsHCqDrG/giphy.gif'),
    (label: 'Wink', url: 'https://media.giphy.com/media/wrBURfbZmqqXu/giphy.gif'),
    (label: 'Cheers', url: 'https://media.giphy.com/media/g9582DNuQppxC/giphy.gif'),
    (label: 'Dance', url: 'https://media.giphy.com/media/l0MYt5jPR6QX5pnqM/giphy.gif'),
    (label: 'Kiss', url: 'https://media.giphy.com/media/G3va31oEEnIkM/giphy.gif'),
  ];

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _setupRealtime();
    _playerSub = _player.playerStateStream.listen((state) {
      if (!mounted) return;
      setState(() {
        _isPlaying = state.playing;
        if (state.processingState == ProcessingState.completed) {
          _playingUrl = null;
          _isPlaying = false;
        }
      });
    });
    _input.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _typingSub?.cancel();
    _playerSub?.cancel();
    _recordTimer?.cancel();
    _typingDebounce?.cancel();
    _recorder.dispose();
    _player.dispose();
    _input.removeListener(_onInputChanged);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _setupRealtime() async {
    await WaromRealtime.instance.connect();
    WaromRealtime.instance.joinConversation(widget.conversationId);

    _msgSub = WaromRealtime.instance.chatMessages.listen((payload) {
      if (!mounted) return;
      final convId = '${payload['conversation_id'] ?? ''}';
      if (convId != widget.conversationId) return;
      final raw = payload['message'];
      if (raw is! Map) return;
      final msg = Map<String, dynamic>.from(raw);
      _upsertMessage(msg);
      WaromApi.instance.markRead(widget.conversationId).catchError((_) {});
    });

    _typingSub = WaromRealtime.instance.chatTyping.listen((payload) {
      if (!mounted) return;
      final convId = '${payload['conversation_id'] ?? ''}';
      final userId = '${payload['user_id'] ?? ''}';
      final myId = WaromAuth.instance.user?['id']?.toString();
      if (convId != widget.conversationId || userId == myId) return;
      setState(() => _peerTyping = payload['is_typing'] == true);
    });
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
    WaromRealtime.instance.sendTyping(widget.conversationId, _input.text.isNotEmpty);
    _typingDebounce?.cancel();
    if (_input.text.isNotEmpty) {
      _typingDebounce = Timer(const Duration(seconds: 3), () {
        WaromRealtime.instance.sendTyping(widget.conversationId, false);
      });
    }
  }

  Future<void> _loadMessages() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await WaromApi.instance.messages(widget.conversationId);
      list.sort((a, b) {
        final ta = DateTime.tryParse('${a['created_at'] ?? ''}') ?? DateTime(0);
        final tb = DateTime.tryParse('${b['created_at'] ?? ''}') ?? DateTime(0);
        return ta.compareTo(tb);
      });
      if (!mounted) return;
      setState(() {
        _messages = list;
        _loading = false;
      });
      _scrollToBottom();
      WaromApi.instance.markRead(widget.conversationId).catchError((_) {});
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _upsertMessage(Map<String, dynamic> msg) {
    final id = '${msg['id'] ?? ''}';
    setState(() {
      if (id.isNotEmpty) {
        final idx = _messages.indexWhere((m) => '${m['id'] ?? ''}' == id);
        if (idx >= 0) {
          _messages[idx] = msg;
          return;
        }
      }
      _messages.add(msg);
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendText() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    _input.clear();
    WaromRealtime.instance.sendTyping(widget.conversationId, false);
    await _sendPayload(body: text, messageType: 'text');
  }

  Future<void> _sendPayload({
    required String body,
    required String messageType,
    String? mediaUrl,
    String? giftId,
  }) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final created = await WaromApi.instance.sendMessage(
        widget.conversationId,
        body: body,
        messageType: messageType,
        mediaUrl: mediaUrl,
        giftId: giftId,
      );
      if (mounted) _upsertMessage(created);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAndSendPhoto(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() => _sending = true);
    try {
      final url = await WaromApi.instance.uploadMedia(picked.path, kind: 'chat');
      final created = await WaromApi.instance.sendMessage(
        widget.conversationId,
        body: 'Photo',
        messageType: 'photo',
        mediaUrl: url,
      );
      if (mounted) _upsertMessage(created);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAndSendVideo() async {
    final picked = await _picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (picked == null || !mounted) return;
    setState(() => _sending = true);
    try {
      final url = await WaromApi.instance.uploadMedia(picked.path, kind: 'chat');
      final created = await WaromApi.instance.sendMessage(
        widget.conversationId,
        body: 'Video',
        messageType: 'video',
        mediaUrl: url,
      );
      if (mounted) _upsertMessage(created);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _startVoiceRecording() async {
    try {
      final allowed = await _recorder.hasPermission();
      if (!allowed) {
        if (mounted) showInfoSnack(context, 'Microphone permission is required for voice notes.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 96000),
        path: path,
      );
      _recordTimer?.cancel();
      setState(() {
        _recording = true;
        _recordSeconds = 0;
      });
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recordSeconds++);
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _cancelVoiceRecording() async {
    _recordTimer?.cancel();
    await _recorder.stop();
    if (mounted) {
      setState(() {
        _recording = false;
        _recordSeconds = 0;
      });
    }
  }

  Future<void> _finishAndSendVoiceRecording() async {
    _recordTimer?.cancel();
    final secs = _recordSeconds;
    final path = await _recorder.stop();
    if (mounted) {
      setState(() {
        _recording = false;
        _recordSeconds = 0;
      });
    }
    if (path == null || path.isEmpty || !mounted) return;
    setState(() => _sending = true);
    try {
      final url = await WaromApi.instance.uploadMedia(path, kind: 'chat');
      final label = 'Voice note (${_formatDuration(secs)})';
      final created = await WaromApi.instance.sendMessage(
        widget.conversationId,
        body: label,
        messageType: 'voice',
        mediaUrl: url,
      );
      if (mounted) _upsertMessage(created);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _togglePlayVoice(String url) async {
    final full = resolveMediaUrl(url);
    if (_playingUrl == full && _isPlaying) {
      await _player.pause();
      return;
    }
    try {
      if (_playingUrl != full) {
        await _player.setUrl(full);
        setState(() => _playingUrl = full);
      }
      await _player.play();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _openAttachmentSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: MtaaniColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _AttachOption(
                    icon: Icons.photo_library_rounded,
                    label: 'Photo',
                    color: MtaaniColors.coralDeep,
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickAndSendPhoto(ImageSource.gallery);
                    },
                  ),
                  _AttachOption(
                    icon: Icons.camera_alt_rounded,
                    label: 'Camera',
                    color: const Color(0xFF2E7D32),
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickAndSendPhoto(ImageSource.camera);
                    },
                  ),
                  _AttachOption(
                    icon: Icons.videocam_rounded,
                    label: 'Video',
                    color: const Color(0xFF1565C0),
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickAndSendVideo();
                    },
                  ),
                  if (WaromAuth.instance.user?['account_type'] == 'user' &&
                      widget.other?.accountType == 'chatter')
                    _AttachOption(
                      icon: Icons.card_giftcard_rounded,
                      label: 'Gift',
                      color: const Color(0xFF8E24AA),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openGiftSheet();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openStickerGifSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DefaultTabController(
        length: 2,
        child: SizedBox(
          height: 360,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: MtaaniColors.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const TabBar(
                  labelColor: MtaaniColors.coralDeep,
                  unselectedLabelColor: MtaaniColors.muted,
                  indicatorColor: MtaaniColors.coralDeep,
                  tabs: [
                    Tab(text: 'Stickers'),
                    Tab(text: 'GIFs'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      GridView.builder(
                        padding: const EdgeInsets.all(16),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                        ),
                        itemCount: _stickers.length,
                        itemBuilder: (_, i) {
                          final emoji = _stickers[i];
                          return InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () {
                              Navigator.pop(ctx);
                              _sendPayload(body: emoji, messageType: 'sticker');
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                color: MtaaniColors.blush,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              alignment: Alignment.center,
                              child: Text(emoji, style: const TextStyle(fontSize: 34)),
                            ),
                          );
                        },
                      ),
                      GridView.builder(
                        padding: const EdgeInsets.all(16),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 1.4,
                        ),
                        itemCount: _gifs.length,
                        itemBuilder: (_, i) {
                          final gif = _gifs[i];
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              Navigator.pop(ctx);
                              _sendPayload(
                                body: gif.label,
                                messageType: 'gif',
                                mediaUrl: gif.url,
                              );
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.network(
                                    gif.url,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      color: MtaaniColors.blush,
                                      alignment: Alignment.center,
                                      child: Text(gif.label),
                                    ),
                                  ),
                                  Positioned(
                                    left: 8,
                                    bottom: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black54,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        gif.label,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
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

  void _openGiftSheet() {
    final receiverId = widget.other?.id;
    if (receiverId == null) {
      showInfoSnack(context, 'Recipient profile unavailable for gifts.');
      return;
    }
    if (WaromAuth.instance.user?['account_type'] != 'user' ||
        widget.other?.accountType != 'chatter') {
      showInfoSnack(context, 'Gifts can only be sent from Users to Chatters.');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SizedBox(
        height: 380,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: MtaaniColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Row(
                  children: [
                    const Icon(Icons.card_giftcard_rounded, color: MtaaniColors.coralDeep),
                    const SizedBox(width: 8),
                    Text(
                      'Send a gift to ${widget.title}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder<Map<String, dynamic>>(
                  future: WaromApi.instance.catalogue(),
                  builder: (_, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final raw = snap.data?['gifts'];
                    final gifts = raw is List
                        ? raw.map((e) => Map<String, dynamic>.from(e as Map)).toList()
                        : const <Map<String, dynamic>>[];
                    if (gifts.isEmpty) {
                      return const Center(child: Text('No gifts available yet.'));
                    }
                    return GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 0.9,
                      ),
                      itemCount: gifts.length,
                      itemBuilder: (_, i) {
                        final g = gifts[i];
                        final id = '${g['id'] ?? ''}';
                        final name = '${g['name'] ?? 'Gift'}';
                        final coins = g['coin_price'] ?? g['coins'] ?? 0;
                        final icon = '${g['icon'] ?? '🎁'}';
                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () async {
                            Navigator.pop(ctx);
                            setState(() => _sending = true);
                            try {
                              await WaromApi.instance.sendGift(
                                receiverId: receiverId,
                                giftId: id,
                                conversationId: widget.conversationId,
                              );
                              final created = await WaromApi.instance.sendMessage(
                                widget.conversationId,
                                body: '$icon Sent $name ($coins coins)',
                                messageType: 'gift',
                                giftId: id,
                              );
                              if (mounted) _upsertMessage(created);
                            } catch (e) {
                              if (mounted) showApiError(context, e);
                            } finally {
                              if (mounted) setState(() => _sending = false);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: MtaaniColors.blush,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(icon, style: const TextStyle(fontSize: 28)),
                                const SizedBox(height: 6),
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$coins coins',
                                  style: const TextStyle(
                                    color: MtaaniColors.coralDeep,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final myId = WaromAuth.instance.user?['id']?.toString();
    final hasText = _input.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        titleSpacing: 0,
        title: InkWell(
          onTap: widget.other == null
              ? null
              : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PersonProfilePage(personId: widget.other!.id),
                    ),
                  ),
          child: Row(
            children: [
              if (widget.other != null) ...[
                PersonAvatar(person: widget.other!, size: 36),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
                    ),
                    if (_peerTyping)
                      const Text(
                        'typing…',
                        style: TextStyle(
                          fontSize: 12,
                          color: MtaaniColors.coralDeep,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (widget.other != null) ...[
            IconButton(
              tooltip: 'Voice call',
              onPressed: () => CallLauncher.instance.startOutgoingToPerson(
                context,
                widget.other!,
                video: false,
              ),
              icon: const Icon(Icons.call_rounded),
            ),
            IconButton(
              tooltip: 'Video call',
              onPressed: () => CallLauncher.instance.startOutgoingToPerson(
                context,
                widget.other!,
                video: true,
              ),
              icon: const Icon(Icons.videocam_rounded),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const LoadingBody()
                : _error != null
                    ? ErrorBody(error: _error!, onRetry: _loadMessages)
                    : _messages.isEmpty
                        ? const EmptyLike(
                            icon: Icons.chat_bubble_outline_rounded,
                            title: 'Say hello',
                            message: 'Send a message, photo, voice note, sticker, or gift.',
                          )
                        : ListView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            itemCount: _messages.length,
                            itemBuilder: (context, i) {
                              final m = _messages[i];
                              final senderId = '${m['sender_id'] ?? m['from_user_id'] ?? ''}';
                              final mine = myId != null && senderId == myId;
                              return _MessageBubble(
                                message: m,
                                mine: mine,
                                playingUrl: _playingUrl,
                                isPlaying: _isPlaying,
                                onToggleVoice: _togglePlayVoice,
                              );
                            },
                          ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 10, 12),
              child: _recording ? _buildRecordingBar() : _buildComposerBar(hasText),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordingBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: MtaaniColors.blush,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          const Icon(Icons.mic_rounded, color: MtaaniColors.coralDeep),
          const SizedBox(width: 8),
          Text(
            'Recording ${_formatDuration(_recordSeconds)}',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: MtaaniColors.ink,
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: _cancelVoiceRecording,
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 4),
          IconButton.filled(
            onPressed: _finishAndSendVoiceRecording,
            style: IconButton.styleFrom(
              backgroundColor: MtaaniColors.coralDeep,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.send_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildComposerBar(bool hasText) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Attach photo, video, or gift',
          onPressed: _sending ? null : _openAttachmentSheet,
          icon: const Icon(Icons.add_circle_outline_rounded, color: MtaaniColors.coralDeep),
        ),
        IconButton(
          tooltip: 'Stickers & GIFs',
          onPressed: _sending ? null : _openStickerGifSheet,
          icon: const Icon(Icons.emoji_emotions_outlined, color: MtaaniColors.muted),
        ),
        Expanded(
          child: TextField(
            controller: _input,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _sendText(),
            decoration: const InputDecoration(
              hintText: 'Message…',
              contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
          ),
        ),
        const SizedBox(width: 6),
        if (hasText)
          IconButton.filled(
            onPressed: _sending ? null : _sendText,
            style: IconButton.styleFrom(
              backgroundColor: MtaaniColors.coralDeep,
              foregroundColor: Colors.white,
            ),
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.send_rounded),
          )
        else
          IconButton.filled(
            tooltip: 'Record voice note',
            onPressed: _sending ? null : _startVoiceRecording,
            style: IconButton.styleFrom(
              backgroundColor: MtaaniColors.coralDeep,
              foregroundColor: Colors.white,
            ),
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.mic_rounded),
          ),
      ],
    );
  }
}

class _AttachOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _AttachOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: color.withOpacity(0.12),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool mine;
  final String? playingUrl;
  final bool isPlaying;
  final Future<void> Function(String url) onToggleVoice;

  const _MessageBubble({
    required this.message,
    required this.mine,
    required this.playingUrl,
    required this.isPlaying,
    required this.onToggleVoice,
  });

  @override
  Widget build(BuildContext context) {
    final type = '${message['message_type'] ?? 'text'}'.toLowerCase();
    final body = '${message['body'] ?? message['text'] ?? ''}';
    final mediaUrl = message['media_url']?.toString();
    final at = DateTime.tryParse('${message['created_at'] ?? message['sent_at'] ?? ''}');
    final maxW = MediaQuery.sizeOf(context).width * 0.75;

    if (type == 'sticker') {
      return Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Text(body, style: const TextStyle(fontSize: 48)),
              if (at != null)
                Text(
                  DateFormat.jm().format(at.toLocal()),
                  style: const TextStyle(fontSize: 11, color: MtaaniColors.muted),
                ),
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: (type == 'photo' || type == 'gif' || type == 'video')
            ? const EdgeInsets.all(6)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: maxW),
        decoration: BoxDecoration(
          color: type == 'gift'
              ? MtaaniColors.blush
              : (mine ? MtaaniColors.coralDeep : MtaaniColors.blush),
          border: type == 'gift'
              ? Border.all(color: MtaaniColors.coralDeep.withOpacity(0.35))
              : null,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ((type == 'photo' || type == 'gif') && mediaUrl != null && mediaUrl.isNotEmpty)
              GestureDetector(
                onTap: () => _openImageViewer(context, resolveMediaUrl(mediaUrl)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    resolveMediaUrl(mediaUrl),
                    width: maxW - 12,
                    height: 200,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      height: 120,
                      child: Center(child: Icon(Icons.broken_image_outlined)),
                    ),
                  ),
                ),
              )
            else if (type == 'video' && mediaUrl != null && mediaUrl.isNotEmpty)
              GestureDetector(
                onTap: () => _openVideoPlayer(context, resolveMediaUrl(mediaUrl)),
                child: Container(
                  width: maxW - 12,
                  height: 160,
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 52),
                      SizedBox(height: 6),
                      Text(
                        'Tap to play video',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              )
            else if (type == 'voice' && mediaUrl != null && mediaUrl.isNotEmpty)
              Builder(
                builder: (_) {
                  final full = resolveMediaUrl(mediaUrl);
                  final active = playingUrl == full && isPlaying;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => onToggleVoice(mediaUrl),
                        icon: Icon(
                          active ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                          color: mine ? Colors.white : MtaaniColors.coralDeep,
                          size: 34,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          body.isEmpty ? 'Voice note' : body,
                          style: TextStyle(
                            color: mine ? Colors.white : MtaaniColors.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              )
            else if (type == 'gift')
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.card_giftcard_rounded, color: MtaaniColors.coralDeep),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      body.isEmpty ? 'Gift sent' : body,
                      style: const TextStyle(
                        color: MtaaniColors.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              )
            else
              Text(
                body,
                style: TextStyle(
                  color: mine ? Colors.white : MtaaniColors.ink,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
            if (at != null) ...[
              const SizedBox(height: 4),
              Padding(
                padding: (type == 'photo' || type == 'gif' || type == 'video')
                    ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
                    : EdgeInsets.zero,
                child: Text(
                  DateFormat.jm().format(at.toLocal()),
                  style: TextStyle(
                    fontSize: 11,
                    color: (type == 'gift' || !mine) ? MtaaniColors.muted : Colors.white70,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openImageViewer(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            Center(child: InteractiveViewer(child: Image.network(url))),
            Positioned(
              top: 40,
              right: 16,
              child: IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openVideoPlayer(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (_) => _VideoPlayerDialog(url: url),
    );
  }
}

class _VideoPlayerDialog extends StatefulWidget {
  final String url;
  const _VideoPlayerDialog({required this.url});

  @override
  State<_VideoPlayerDialog> createState() => _VideoPlayerDialogState();
}

class _VideoPlayerDialogState extends State<_VideoPlayerDialog> {
  late VideoPlayerController _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _ready = true);
        _controller.play();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: EdgeInsets.zero,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (_ready)
            GestureDetector(
              onTap: () {
                setState(() {
                  _controller.value.isPlaying
                      ? _controller.pause()
                      : _controller.play();
                });
              },
              child: AspectRatio(
                aspectRatio: _controller.value.aspectRatio,
                child: VideoPlayer(_controller),
              ),
            )
          else
            const CircularProgressIndicator(color: Colors.white),
          Positioned(
            top: 40,
            right: 16,
            child: IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
            ),
          ),
        ],
      ),
    );
  }
}

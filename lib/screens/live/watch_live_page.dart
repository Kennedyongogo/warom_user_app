import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../services/live_stream_session.dart';
import '../../services/warom_realtime.dart';
import '../../theme.dart';

class WatchLivePage extends StatefulWidget {
  final LiveViewerSession session;

  const WatchLivePage({super.key, required this.session});

  @override
  State<WatchLivePage> createState() => _WatchLivePageState();
}

class _WatchLivePageState extends State<WatchLivePage> {
  StreamSubscription? _sub;
  StreamSubscription? _chatSub;
  final _chatInput = TextEditingController();
  final _chat = <Map<String, dynamic>>[];
  bool _ready = false;
  bool _leaving = false;
  bool _endedDialogShown = false;
  Object? _error;

  LiveViewerSession get session => widget.session;

  @override
  void initState() {
    super.initState();
    _boot();
    _sub = session.changes.listen((_) {
      if (!mounted) return;
      setState(() {});
      if (session.ended && !_leaving && !_endedDialogShown) {
        _endedDialogShown = true;
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('Stream ended'),
            content: const Text('The host ended this live stream.'),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _leave();
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    });
    _chatSub = WaromRealtime.instance.liveChat.listen((msg) {
      if ('${msg['stream_id']}' != session.streamId) return;
      if (!mounted) return;
      setState(() {
        _chat.add(msg);
        if (_chat.length > 80) _chat.removeAt(0);
      });
    });
  }

  Future<void> _boot() async {
    try {
      await session.start();
      if (mounted) setState(() => _ready = true);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _chatSub?.cancel();
    _chatInput.dispose();
    session.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    try {
      await session.leave();
    } catch (_) {}
    if (mounted) Navigator.pop(context);
  }

  void _sendChat() {
    final text = _chatInput.text.trim();
    if (text.isEmpty) return;
    WaromRealtime.instance.sendLiveChat(streamId: session.streamId, body: text);
    _chatInput.clear();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Could not join: $_error',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
                    ],
                  ),
                ),
              )
            else if (!_ready || !session.connected)
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 14),
                    Text('Connecting to live…', style: TextStyle(color: Colors.white70)),
                  ],
                ),
              )
            else
              RTCVideoView(
                session.remoteRenderer,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: MtaaniColors.coralDeep,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'LIVE',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            session.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: _leaving ? null : _leave,
                          icon: const Icon(Icons.close_rounded, color: Colors.white),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: SizedBox(
                        height: 160,
                        width: MediaQuery.sizeOf(context).width * 0.72,
                        child: ListView.builder(
                          reverse: true,
                          itemCount: _chat.length,
                          itemBuilder: (_, i) {
                            final m = _chat[_chat.length - 1 - i];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '${m['username'] ?? 'viewer'}: ',
                                      style: const TextStyle(
                                        color: MtaaniColors.gold,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    TextSpan(
                                      text: '${m['body'] ?? ''}',
                                      style: const TextStyle(color: Colors.white),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _chatInput,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              hintText: 'Say something…',
                              hintStyle: const TextStyle(color: Colors.white54),
                              filled: true,
                              fillColor: Colors.black45,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                            ),
                            onSubmitted: (_) => _sendChat(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          onPressed: _sendChat,
                          style: IconButton.styleFrom(backgroundColor: MtaaniColors.coralDeep),
                          icon: const Icon(Icons.send_rounded, color: Colors.white),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

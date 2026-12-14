import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../services/live_stream_session.dart';
import '../../services/warom_realtime.dart';
import '../../theme.dart';

class HostLivePage extends StatefulWidget {
  final LiveHostSession session;

  const HostLivePage({super.key, required this.session});

  @override
  State<HostLivePage> createState() => _HostLivePageState();
}

class _HostLivePageState extends State<HostLivePage> {
  StreamSubscription? _sub;
  StreamSubscription? _chatSub;
  final _chatInput = TextEditingController();
  final _chat = <Map<String, dynamic>>[];
  bool _ready = false;
  bool _ending = false;
  Object? _error;

  LiveHostSession get session => widget.session;

  @override
  void initState() {
    super.initState();
    _boot();
    _sub = session.changes.listen((_) {
      if (mounted) setState(() {});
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

  Future<void> _end() async {
    if (_ending) return;
    setState(() => _ending = true);
    try {
      await session.end();
    } catch (_) {}
    if (mounted) Navigator.pop(context, true);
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
        if (!didPop) _end();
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
                        'Could not start camera: $_error',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
                    ],
                  ),
                ),
              )
            else if (!_ready)
              const Center(child: CircularProgressIndicator(color: Colors.white))
            else
              RTCVideoView(
                session.localRenderer,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                mirror: true,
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
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.black45,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${session.viewerCount} watching',
                            style: const TextStyle(color: Colors.white, fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: _ending ? null : _end,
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
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _LiveControl(
                          icon: session.micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                          label: session.micOn ? 'Mute' : 'Unmute',
                          onTap: () => session.toggleMic(),
                        ),
                        _LiveControl(
                          icon: session.camOn ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                          label: session.camOn ? 'Camera' : 'Cam off',
                          onTap: () => session.toggleCam(),
                        ),
                        _LiveControl(
                          icon: Icons.cameraswitch_rounded,
                          label: 'Flip',
                          onTap: () => session.switchCamera(),
                        ),
                        _LiveControl(
                          icon: Icons.stop_circle_rounded,
                          label: 'End',
                          danger: true,
                          onTap: _end,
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

class _LiveControl extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  const _LiveControl({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: danger ? MtaaniColors.coralDeep : Colors.white24,
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

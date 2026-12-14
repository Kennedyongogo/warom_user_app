import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/profile.dart';
import '../../services/live_stream_session.dart';
import '../../services/warom_api.dart';
import '../../services/warom_realtime.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/person_widgets.dart';
import 'watch_live_page.dart';

/// Users watch chatter live streams (hosts only — no go-live on the Users app).
class LivePage extends StatefulWidget {
  const LivePage({super.key});

  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  late Future<List<dynamic>> _future;
  StreamSubscription? _startedSub;
  StreamSubscription? _endedSub;

  @override
  void initState() {
    super.initState();
    _future = WaromApi.instance.liveStreams();
    WaromRealtime.instance.connect();
    _startedSub = WaromRealtime.instance.liveStarted.listen((_) => _reload());
    _endedSub = WaromRealtime.instance.liveEnded.listen((_) => _reload());
  }

  @override
  void dispose() {
    _startedSub?.cancel();
    _endedSub?.cancel();
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() => _future = WaromApi.instance.liveStreams());
  }

  Future<void> _watch(Map raw) async {
    final id = '${raw['id'] ?? ''}';
    final title = '${raw['title'] ?? 'Live'}';
    final host = raw['host'];
    final hostId = '${raw['host_id'] ?? (host is Map ? host['id'] : '')}';
    if (id.isEmpty || hostId.isEmpty) {
      showWarnSnack(context, 'This stream is missing host details');
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WatchLivePage(
          session: LiveViewerSession(
            streamId: id,
            hostId: hostId,
            title: title,
          ),
        ),
      ),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MtaaniColors.canvas,
      appBar: AppBar(
        title: const Text('Live'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingBody();
          if (snap.hasError) return ErrorBody(error: snap.error!, onRetry: _reload);
          final streams = snap.data ?? const [];
          return RefreshIndicator(
            color: MtaaniColors.coralDeep,
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
              children: [
                SoftCard(
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Watch live chatters',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Tap a stream to join. Chatters host — Users watch and chat.',
                        style: TextStyle(color: MtaaniColors.muted, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionLabel('Live now'),
                if (streams.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: EmptyLike(
                      icon: Icons.podcasts_rounded,
                      title: 'Nobody is live',
                      message: 'Check back when a chatter goes live.',
                    ),
                  )
                else
                  for (final raw in streams)
                    if (raw is Map)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SoftCard(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            onTap: () => _watch(Map<String, dynamic>.from(raw)),
                            leading: _HostAvatar(raw: Map<String, dynamic>.from(raw)),
                            title: Text(
                              '${raw['title'] ?? 'Live'}',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              _hostLabel(Map<String, dynamic>.from(raw)),
                              style: const TextStyle(color: MtaaniColors.muted),
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: MtaaniColors.coralDeep,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'LIVE',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${raw['viewer_count'] ?? 0} watching',
                                  style: const TextStyle(color: MtaaniColors.muted, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _hostLabel(Map<String, dynamic> raw) {
    final host = raw['host'];
    if (host is Map) {
      final name = '${host['display_name'] ?? host['username'] ?? ''}'.trim();
      if (name.isNotEmpty) return name;
    }
    return '${raw['host_name'] ?? 'Host'}';
  }
}

class _HostAvatar extends StatelessWidget {
  final Map<String, dynamic> raw;
  const _HostAvatar({required this.raw});

  @override
  Widget build(BuildContext context) {
    final host = raw['host'];
    String? photo;
    String name = 'H';
    if (host is Map) {
      photo = '${host['profile_picture'] ?? host['avatar_url'] ?? ''}'.trim();
      if (photo.isEmpty) {
        final photos = host['photos'];
        if (photos is List && photos.isNotEmpty) photo = '${photos.first}';
      }
      final display = '${host['display_name'] ?? host['username'] ?? 'H'}'.trim();
      if (display.isNotEmpty) name = display[0].toUpperCase();
    }
    if (photo != null && photo.isNotEmpty) {
      return CircleAvatar(
        backgroundColor: MtaaniColors.blush,
        backgroundImage: NetworkImage(resolveMediaUrl(photo)),
      );
    }
    return CircleAvatar(
      backgroundColor: MtaaniColors.blush,
      child: Text(name, style: const TextStyle(color: MtaaniColors.coralDeep, fontWeight: FontWeight.w800)),
    );
  }
}

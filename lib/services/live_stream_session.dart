import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'warom_api.dart';
import 'warom_auth.dart';
import 'warom_realtime.dart';

/// WebRTC live broadcast: host publishes camera/mic; each viewer gets a peer link.
class LiveHostSession {
  LiveHostSession({
    required this.streamId,
    required this.title,
  });

  final String streamId;
  final String title;

  final localRenderer = RTCVideoRenderer();
  final Map<String, RTCPeerConnection> _peers = {};
  final Map<String, List<RTCIceCandidate>> _pendingIce = {};

  MediaStream? _local;
  StreamSubscription? _signals;
  StreamSubscription? _peersSub;
  StreamSubscription? _viewerSub;
  bool _disposed = false;
  int viewerCount = 0;
  bool micOn = true;
  bool camOn = true;
  final _changes = StreamController<void>.broadcast();

  Stream<void> get changes => _changes.stream;

  static const _ice = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
  };

  Future<void> start() async {
    await localRenderer.initialize();
    await WaromRealtime.instance.connect();
    WaromRealtime.instance.joinLive(streamId, role: 'host');

    _local = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': {
        'facingMode': 'user',
        'width': 720,
        'height': 1280,
      },
    });
    localRenderer.srcObject = _local;

    _signals = WaromRealtime.instance.liveSignals.listen(_onSignal);
    _peersSub = WaromRealtime.instance.livePeers.listen(_onPeer);
    _viewerSub = WaromRealtime.instance.liveViewer.listen((payload) {
      if ('${payload['stream_id']}' != streamId) return;
      final count = payload['viewer_count'];
      if (count is num) {
        viewerCount = count.toInt();
        _notify();
      }
    });
    _notify();
  }

  Future<void> _onPeer(JsonMap payload) async {
    if ('${payload['stream_id']}' != streamId) return;
    if (payload['action'] == 'joined' && payload['role'] != 'host') {
      // Viewer will send an offer; nothing to do yet.
    }
  }

  Future<void> _onSignal(JsonMap payload) async {
    if (_disposed) return;
    if ('${payload['stream_id']}' != streamId) return;
    final from = '${payload['from_user_id'] ?? ''}';
    final signal = payload['signal'];
    if (from.isEmpty || signal is! Map) return;
    final type = '${signal['type']}';

    if (type == 'offer') {
      await _answerViewer(from, '${signal['sdp']}');
    } else if (type == 'ice') {
      final pc = _peers[from];
      final candidate = RTCIceCandidate(
        signal['candidate']?.toString(),
        signal['sdpMid']?.toString(),
        signal['sdpMLineIndex'] is int
            ? signal['sdpMLineIndex'] as int
            : int.tryParse('${signal['sdpMLineIndex'] ?? ''}'),
      );
      if (pc == null) {
        (_pendingIce[from] ??= []).add(candidate);
        return;
      }
      try {
        await pc.addCandidate(candidate);
      } catch (_) {}
    } else if (type == 'bye') {
      await _closePeer(from);
    }
  }

  Future<void> _answerViewer(String viewerId, String sdp) async {
    await _closePeer(viewerId);
    final pc = await createPeerConnection(_ice);
    _peers[viewerId] = pc;

    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      WaromRealtime.instance.sendLiveSignal(
        streamId: streamId,
        toUserId: viewerId,
        signal: {
          'type': 'ice',
          'candidate': c.candidate,
          'sdpMid': c.sdpMid,
          'sdpMLineIndex': c.sdpMLineIndex,
        },
      );
    };
    pc.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        _closePeer(viewerId);
      }
    };

    for (final track in _local?.getTracks() ?? const <MediaStreamTrack>[]) {
      await pc.addTrack(track, _local!);
    }

    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    final pending = _pendingIce.remove(viewerId) ?? const [];
    for (final c in pending) {
      try {
        await pc.addCandidate(c);
      } catch (_) {}
    }

    final answer = await pc.createAnswer({
      'offerToReceiveAudio': 0,
      'offerToReceiveVideo': 0,
    });
    await pc.setLocalDescription(answer);
    WaromRealtime.instance.sendLiveSignal(
      streamId: streamId,
      toUserId: viewerId,
      signal: {'type': 'answer', 'sdp': answer.sdp},
    );
    _notify();
  }

  Future<void> toggleMic() async {
    micOn = !micOn;
    for (final t in _local?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = micOn;
    }
    _notify();
  }

  Future<void> toggleCam() async {
    camOn = !camOn;
    for (final t in _local?.getVideoTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = camOn;
    }
    _notify();
  }

  Future<void> switchCamera() async {
    final video = _local?.getVideoTracks();
    if (video == null || video.isEmpty) return;
    await Helper.switchCamera(video.first);
  }

  Future<void> _closePeer(String viewerId) async {
    final pc = _peers.remove(viewerId);
    _pendingIce.remove(viewerId);
    try {
      await pc?.close();
    } catch (_) {}
    _notify();
  }

  Future<void> end() async {
    if (_disposed) return;
    _disposed = true;
    for (final id in _peers.keys.toList()) {
      WaromRealtime.instance.sendLiveSignal(
        streamId: streamId,
        toUserId: id,
        signal: {'type': 'bye'},
      );
    }
    WaromRealtime.instance.leaveLive(streamId);
    try {
      await WaromApi.instance.endLive(streamId);
    } catch (_) {}
    await dispose();
  }

  Future<void> dispose() async {
    if (_cleaned) return;
    _cleaned = true;
    _disposed = true;
    await _signals?.cancel();
    await _peersSub?.cancel();
    await _viewerSub?.cancel();
    for (final id in _peers.keys.toList()) {
      await _closePeer(id);
    }
    for (final t in _local?.getTracks() ?? const <MediaStreamTrack>[]) {
      await t.stop();
    }
    await _local?.dispose();
    _local = null;
    localRenderer.srcObject = null;
    try {
      await localRenderer.dispose();
    } catch (_) {}
    await _changes.close();
  }

  bool _cleaned = false;

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }
}

/// Viewer watches a host via a single WebRTC receive connection.
class LiveViewerSession {
  LiveViewerSession({
    required this.streamId,
    required this.hostId,
    required this.title,
  });

  final String streamId;
  final String hostId;
  final String title;

  final remoteRenderer = RTCVideoRenderer();
  RTCPeerConnection? _pc;
  final _pendingIce = <RTCIceCandidate>[];
  StreamSubscription? _signals;
  StreamSubscription? _ended;
  bool _disposed = false;
  bool _remoteSet = false;
  bool connected = false;
  bool ended = false;
  final _changes = StreamController<void>.broadcast();

  Stream<void> get changes => _changes.stream;

  static const _ice = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
    ],
  };

  Future<void> start() async {
    await remoteRenderer.initialize();
    await WaromRealtime.instance.connect();
    await WaromApi.instance.joinLive(streamId);
    WaromRealtime.instance.joinLive(streamId, role: 'viewer');

    _signals = WaromRealtime.instance.liveSignals.listen(_onSignal);
    _ended = WaromRealtime.instance.liveEnded.listen((payload) {
      if ('${payload['stream_id']}' != streamId) return;
      ended = true;
      connected = false;
      _notify();
    });

    _pc = await createPeerConnection(_ice);
    _pc!.onIceCandidate = (c) {
      if (c.candidate == null) return;
      WaromRealtime.instance.sendLiveSignal(
        streamId: streamId,
        toUserId: hostId,
        signal: {
          'type': 'ice',
          'candidate': c.candidate,
          'sdpMid': c.sdpMid,
          'sdpMLineIndex': c.sdpMLineIndex,
        },
      );
    };
    _pc!.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        remoteRenderer.srcObject = event.streams.first;
        connected = true;
        _notify();
      }
    };
    _pc!.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        connected = true;
        _notify();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        connected = false;
        _notify();
      }
    };

    // Recv-only offer to the host.
    await _pc!.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );
    await _pc!.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );
    final offer = await _pc!.createOffer();
    await _pc!.setLocalDescription(offer);
    WaromRealtime.instance.sendLiveSignal(
      streamId: streamId,
      toUserId: hostId,
      signal: {'type': 'offer', 'sdp': offer.sdp},
    );
    _notify();
  }

  Future<void> _onSignal(JsonMap payload) async {
    if (_disposed) return;
    if ('${payload['stream_id']}' != streamId) return;
    final from = '${payload['from_user_id'] ?? ''}';
    if (from != hostId) return;
    final signal = payload['signal'];
    if (signal is! Map) return;
    final type = '${signal['type']}';
    final pc = _pc;
    if (pc == null) return;

    if (type == 'answer') {
      await pc.setRemoteDescription(
        RTCSessionDescription('${signal['sdp']}', 'answer'),
      );
      _remoteSet = true;
      for (final c in _pendingIce) {
        try {
          await pc.addCandidate(c);
        } catch (_) {}
      }
      _pendingIce.clear();
    } else if (type == 'ice') {
      final candidate = RTCIceCandidate(
        signal['candidate']?.toString(),
        signal['sdpMid']?.toString(),
        signal['sdpMLineIndex'] is int
            ? signal['sdpMLineIndex'] as int
            : int.tryParse('${signal['sdpMLineIndex'] ?? ''}'),
      );
      if (!_remoteSet) {
        _pendingIce.add(candidate);
      } else {
        try {
          await pc.addCandidate(candidate);
        } catch (_) {}
      }
    } else if (type == 'bye') {
      ended = true;
      connected = false;
      _notify();
    }
  }

  Future<void> leave() async {
    if (_disposed) return;
    _disposed = true;
    WaromRealtime.instance.sendLiveSignal(
      streamId: streamId,
      toUserId: hostId,
      signal: {'type': 'bye'},
    );
    WaromRealtime.instance.leaveLive(streamId);
    try {
      await WaromApi.instance.leaveLive(streamId);
    } catch (_) {}
    await dispose();
  }

  Future<void> dispose() async {
    if (_cleaned) return;
    _cleaned = true;
    _disposed = true;
    await _signals?.cancel();
    await _ended?.cancel();
    try {
      await _pc?.close();
    } catch (_) {}
    _pc = null;
    remoteRenderer.srcObject = null;
    try {
      await remoteRenderer.dispose();
    } catch (_) {}
    await _changes.close();
  }

  bool _cleaned = false;

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  String? get myId => WaromAuth.instance.user?['id']?.toString();
}

import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../config.dart';
import 'warom_auth.dart';

typedef JsonMap = Map<String, dynamic>;

/// Socket.IO bridge for presence, chat fan-out, live streams, and WebRTC signalling.
class WaromRealtime {
  WaromRealtime._();
  static final instance = WaromRealtime._();

  io.Socket? _socket;
  final _incomingCalls = StreamController<JsonMap>.broadcast();
  final _callSignals = StreamController<JsonMap>.broadcast();
  final _callStatus = StreamController<JsonMap>.broadcast();
  final _chatMessages = StreamController<JsonMap>.broadcast();
  final _chatTyping = StreamController<JsonMap>.broadcast();
  final _liveSignals = StreamController<JsonMap>.broadcast();
  final _livePeers = StreamController<JsonMap>.broadcast();
  final _liveChat = StreamController<JsonMap>.broadcast();
  final _liveStarted = StreamController<JsonMap>.broadcast();
  final _liveEnded = StreamController<JsonMap>.broadcast();
  final _liveViewer = StreamController<JsonMap>.broadcast();

  Stream<JsonMap> get incomingCalls => _incomingCalls.stream;
  Stream<JsonMap> get callSignals => _callSignals.stream;
  Stream<JsonMap> get callStatus => _callStatus.stream;
  Stream<JsonMap> get chatMessages => _chatMessages.stream;
  Stream<JsonMap> get chatTyping => _chatTyping.stream;
  Stream<JsonMap> get liveSignals => _liveSignals.stream;
  Stream<JsonMap> get livePeers => _livePeers.stream;
  Stream<JsonMap> get liveChat => _liveChat.stream;
  Stream<JsonMap> get liveStarted => _liveStarted.stream;
  Stream<JsonMap> get liveEnded => _liveEnded.stream;
  Stream<JsonMap> get liveViewer => _liveViewer.stream;

  bool get isConnected => _socket?.connected == true;

  Future<void> connect() async {
    final token = WaromAuth.instance.token;
    if (token == null || token.isEmpty) return;
    if (_socket?.connected == true) return;

    await disconnect();

    final socket = io.io(
      kWaromApiBase,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setPath('/socket.io')
          .setAuth({'token': token})
          .enableReconnection()
          .setReconnectionAttempts(20)
          .setReconnectionDelay(1200)
          .disableAutoConnect()
          .build(),
    );

    socket.onConnect((_) {});
    socket.on('call:incoming', (data) {
      final map = _asMap(data);
      if (map != null) _incomingCalls.add(map);
    });
    socket.on('call:signal', (data) {
      final map = _asMap(data);
      if (map != null) _callSignals.add(map);
    });
    socket.on('call:status', (data) {
      final map = _asMap(data);
      if (map != null) _callStatus.add(map);
    });
    socket.on('chat:message', (data) {
      final map = _asMap(data);
      if (map != null) _chatMessages.add(map);
    });
    socket.on('chat:typing', (data) {
      final map = _asMap(data);
      if (map != null) _chatTyping.add(map);
    });
    socket.on('live:signal', (data) {
      final map = _asMap(data);
      if (map != null) _liveSignals.add(map);
    });
    socket.on('live:peer', (data) {
      final map = _asMap(data);
      if (map != null) _livePeers.add(map);
    });
    socket.on('live:chat', (data) {
      final map = _asMap(data);
      if (map != null) _liveChat.add(map);
    });
    socket.on('live:started', (data) {
      final map = _asMap(data);
      if (map != null) _liveStarted.add(map);
    });
    socket.on('live:ended', (data) {
      final map = _asMap(data);
      if (map != null) _liveEnded.add(map);
    });
    socket.on('live:viewer', (data) {
      final map = _asMap(data);
      if (map != null) _liveViewer.add(map);
    });

    _socket = socket;
    socket.connect();
  }

  void joinConversation(String conversationId) {
    _socket?.emit('chat:join', {'conversation_id': conversationId});
  }

  void sendTyping(String conversationId, bool isTyping) {
    _socket?.emit('chat:typing', {
      'conversation_id': conversationId,
      'is_typing': isTyping,
    });
  }

  void joinLive(String streamId, {required String role}) {
    _socket?.emit('live:join', {'stream_id': streamId, 'role': role});
  }

  void leaveLive(String streamId) {
    _socket?.emit('live:leave', {'stream_id': streamId});
  }

  void sendLiveSignal({
    required String streamId,
    required String toUserId,
    required JsonMap signal,
  }) {
    _socket?.emit('live:signal', {
      'stream_id': streamId,
      'to_user_id': toUserId,
      'signal': signal,
    });
  }

  void sendLiveChat({required String streamId, required String body}) {
    _socket?.emit('live:chat', {'stream_id': streamId, 'body': body});
  }

  Future<void> disconnect() async {
    final socket = _socket;
    _socket = null;
    socket?.dispose();
  }

  void sendCallSignal({
    required String toUserId,
    required String callId,
    required JsonMap signal,
  }) {
    _socket?.emit('call:signal', {
      'to_user_id': toUserId,
      'call_id': callId,
      'signal': signal,
    });
  }

  JsonMap? _asMap(dynamic data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Messages are small JSON objects with a "t" (type) field.
///
/// host -> clients: hello, partial, segment, state, end
/// client -> host : join, claim, pause, resume, start, stop, edit, confirm
typedef Msg = Map<String, dynamic>;

/// WebSocket server running on the host phone (works over its own hotspot,
/// no internet needed).
class GroupServer {
  HttpServer? _http;
  final Map<String, WebSocket> _clients = {};
  final Map<String, String> names = {};
  int _nextId = 1;

  void Function(String id, Msg m)? onMessage;
  void Function(String id)? onLeave;

  int get count => _clients.length;
  bool get running => _http != null;

  Future<void> start(int port) async {
    if (_http != null) return;
    _http = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
    _http!.listen((req) async {
      if (!WebSocketTransformer.isUpgradeRequest(req)) {
        req.response
          ..statusCode = HttpStatus.ok
          ..write('lecture_sync host')
          ..close();
        return;
      }
      final ws = await WebSocketTransformer.upgrade(req);
      ws.pingInterval = const Duration(seconds: 5);
      final id = 'c${_nextId++}';
      _clients[id] = ws;
      ws.listen(
        (data) {
          try {
            final m = jsonDecode(data as String) as Msg;
            if (m['t'] == 'join') names[id] = (m['name'] as String?) ?? id;
            onMessage?.call(id, m);
          } catch (_) {}
        },
        onDone: () => _drop(id),
        onError: (_) => _drop(id),
        cancelOnError: true,
      );
    });
  }

  void _drop(String id) {
    _clients.remove(id);
    onLeave?.call(id);
    names.remove(id);
  }

  void send(String id, Msg m) {
    final ws = _clients[id];
    if (ws == null) return;
    try {
      ws.add(jsonEncode(m));
    } catch (_) {}
  }

  void broadcast(Msg m) {
    final s = jsonEncode(m);
    for (final ws in _clients.values.toList()) {
      try {
        ws.add(s);
      } catch (_) {}
    }
  }

  Future<void> stop() async {
    for (final ws in _clients.values.toList()) {
      try {
        await ws.close();
      } catch (_) {}
    }
    _clients.clear();
    names.clear();
    await _http?.close(force: true);
    _http = null;
  }

  /// IPv4 addresses of this phone (hotspot / Wi-Fi), best guesses first.
  static Future<List<String>> localIps() async {
    final ifs = await NetworkInterface.list(
        type: InternetAddressType.IPv4, includeLoopback: false);
    final scored = <MapEntry<String, int>>[];
    for (final i in ifs) {
      for (final a in i.addresses) {
        var score = 0;
        final n = i.name.toLowerCase();
        if (n.contains('ap') || n.contains('swlan') || n.contains('softap')) {
          score += 3; // hotspot interface
        }
        if (n.contains('wlan')) score += 2;
        if (a.address.startsWith('192.168.')) score += 1;
        if (n.contains('rmnet') || n.contains('ccmni')) score -= 5; // mobile data
        scored.add(MapEntry(a.address, score));
      }
    }
    scored.sort((a, b) => b.value.compareTo(a.value));
    return scored.map((e) => e.key).toList();
  }
}

/// Client side connection with automatic reconnect.
class GroupConnection {
  GroupConnection(this.hosts, this.port);

  final List<String> hosts;
  final int port;

  WebSocket? _ws;
  bool _closed = false;
  String? connectedTo;

  void Function(Msg m)? onMessage;
  void Function(bool connected)? onStatus;

  Future<void> connect() async {
    _closed = false;
    while (!_closed) {
      for (final h in hosts) {
        if (_closed) return;
        try {
          final ws = await WebSocket.connect('ws://$h:$port')
              .timeout(const Duration(seconds: 4));
          ws.pingInterval = const Duration(seconds: 5);
          _ws = ws;
          connectedTo = h;
          onStatus?.call(true);
          final done = Completer<void>();
          ws.listen(
            (data) {
              try {
                onMessage?.call(jsonDecode(data as String) as Msg);
              } catch (_) {}
            },
            onDone: () {
              if (!done.isCompleted) done.complete();
            },
            onError: (_) {
              if (!done.isCompleted) done.complete();
            },
            cancelOnError: true,
          );
          await done.future;
          _ws = null;
          onStatus?.call(false);
        } catch (_) {
          // try next address
        }
      }
      if (!_closed) await Future.delayed(const Duration(seconds: 2));
    }
  }

  void send(Msg m) {
    try {
      _ws?.add(jsonEncode(m));
    } catch (_) {}
  }

  bool get isConnected => _ws != null;

  Future<void> close() async {
    _closed = true;
    try {
      await _ws?.close();
    } catch (_) {}
    _ws = null;
  }
}

/// QR payload: lsync://ip1,ip2:port
String makeJoinCode(List<String> ips, int port) =>
    'lsync://${ips.join(',')}:$port';

({List<String> hosts, int port})? parseJoinCode(String raw) {
  var s = raw.trim();
  if (s.startsWith('lsync://')) s = s.substring(8);
  final colon = s.lastIndexOf(':');
  var port = 8765;
  var hostPart = s;
  if (colon > 0) {
    final pp = int.tryParse(s.substring(colon + 1));
    if (pp != null) {
      port = pp;
      hostPart = s.substring(0, colon);
    }
  }
  final hosts = hostPart
      .split(',')
      .map((e) => e.trim())
      .where((e) => RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(e))
      .toList();
  if (hosts.isEmpty) return null;
  return (hosts: hosts, port: port);
}

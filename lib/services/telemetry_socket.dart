import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../core/api_config.dart';
import 'api_service.dart';

class TelemetrySocketService {
WebSocketChannel? _channel;
StreamSubscription<dynamic>? _sub;
Timer? _reconnectTimer;
final _controller = StreamController<dynamic>.broadcast();
bool _disposed = false;
bool _connecting = false;

Stream<dynamic> get stream => _controller.stream;

Future<void> connect() async {
if (_disposed || _connecting) return;
_connecting = true;
_reconnectTimer?.cancel();
_reconnectTimer = null;

try {
  final token = await ApiService.getToken();
  if (token == null || _disposed) return;

  await _sub?.cancel();
  _sub = null;
  await _channel?.sink.close();
  _channel = null;

  final uri = Uri.parse('${ApiConfig.wsUrl}?token=$token');
  final channel = WebSocketChannel.connect(uri);
  await channel.ready;

  if (_disposed) {
    await channel.sink.close();
    return;
  }

  _channel = channel;
  _sub = channel.stream.listen(
    (message) {
      if (_disposed) return;
      try {
        final decoded = message is String ? jsonDecode(message) : message;
        if (decoded is Map && decoded['type'] == 'TELEMETRY') {
          _controller.add(decoded);
        }
      } catch (_) {}
    },
    onError: (_) => _scheduleReconnect(),
    onDone: () => _scheduleReconnect(),
    cancelOnError: true,
  );
} catch (_) {
  _scheduleReconnect();
} finally {
  _connecting = false;
}
}

void _scheduleReconnect() {
if (_disposed) return;
_reconnectTimer?.cancel();
_reconnectTimer = Timer(const Duration(seconds: 5), () {
  if (!_disposed) {
    connect();
  }
});
}

void dispose() {
_disposed = true;
_reconnectTimer?.cancel();
_reconnectTimer = null;
_sub?.cancel();
_channel?.sink.close();
if (!_controller.isClosed) {
  _controller.close();
}
}
}
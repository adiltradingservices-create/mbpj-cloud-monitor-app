import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../core/api_config.dart';
import 'api_service.dart';

class TelemetrySocketService {
  WebSocketChannel? _channel;
  final _controller = StreamController<dynamic>.broadcast();
  bool _disposed = false;

  Stream<dynamic> get stream => _controller.stream;

  Future<void> connect() async {
    if (_disposed) return;
    final token = await ApiService.getToken();
    if (token == null) return;

    try {
      _channel = WebSocketChannel.connect(Uri.parse('${ApiConfig.wsUrl}?token=$token'));
      _channel!.stream.listen(
        (message) {
          final decoded = jsonDecode(message);
          if (decoded['type'] == 'TELEMETRY') {
            _controller.add(decoded);
          }
        },
        onError: (_) => _scheduleReconnect(),
        onDone: () => _scheduleReconnect(),
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    Future.delayed(const Duration(seconds: 3), connect);
  }

  void dispose() {
    _disposed = true;
    _channel?.sink.close();
    _controller.close();
  }
}
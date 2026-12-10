class ApiConfig {
  // For Windows Desktop local testing use 217.15.162.79
  // For Android Emulator use 10.0.2.2 | For Production VPS use your domain/IP
  static const String host = '217.15.162.79';
  static const String baseUrl = 'http://$host:3000/api';
  static const String wsUrl = 'ws://$host:8082';
  static const String hlsBaseUrl = 'http://$host:8888';
  static const String recordingsBaseUrl = 'http://$host:3000';
}

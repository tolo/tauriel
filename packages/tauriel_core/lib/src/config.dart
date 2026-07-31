/// Configuration for a Tauriel application.
class AppConfig {
  static const loopbackHost = '127.0.0.1';

  final String title;
  final int width;
  final int height;
  final String host;
  final int? port;
  final String? initialPage;
  final bool debug;
  final String? csrfSecret;

  const AppConfig({
    this.title = 'Tauriel App',
    this.width = 1200,
    this.height = 800,
    this.host = loopbackHost,
    this.port = 0,
    this.initialPage,
    this.debug = false,
    this.csrfSecret,
  });

  /// Validate lifecycle-critical server settings before an isolate is spawned.
  void validate() {
    if (host != loopbackHost) {
      throw ArgumentError.value(host, 'host', 'Tauriel only binds to $loopbackHost');
    }

    final fixedPort = port;
    if (fixedPort != null && fixedPort != 0 && (fixedPort < 1024 || fixedPort > 65535)) {
      throw ArgumentError.value(fixedPort, 'port', 'Fixed ports must be in the range 1024-65535');
    }

    final secret = csrfSecret;
    if (secret != null && secret.length < 32) {
      throw ArgumentError('csrfSecret must contain at least 32 characters');
    }
  }

  /// The value passed to Shelf, where zero requests an auto-assigned port.
  int get bindPort => port ?? 0;
}

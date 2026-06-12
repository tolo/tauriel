/// Configuration for a Tauriel application.
class AppConfig {
  final String title;
  final int width;
  final int height;
  final String host;
  final int port;
  final String? initialPage;
  final bool debug;

  const AppConfig({
    this.title = 'Tauriel App',
    this.width = 1200,
    this.height = 800,
    this.host = '127.0.0.1',
    this.port = 0,
    this.initialPage,
    this.debug = false,
  });
}

import 'package:tauriel_core/tauriel_core.dart';
// import 'package:tauriel_ffi/tauriel_ffi.dart';

void main() async {
  final app = TaurielApp(
    config: AppConfig(
      title: 'My App',
      width: 1200,
      height: 800,
      initialPage: '/home',
    ),
  );

  // Register commands (called from HTMX via POST /command/<name>)
  app.command('greet', (ctx) async {
    final name = ctx.param('name');
    return HtmlResponse('<p>Hello, $name!</p>');
  });

  // Emit events (pushed to webview via SSE)
  // app.emit('notification', {'message': 'App started', 'type': 'info'});

  // Run with native webview shell
  // final shell = FfiShell(app: app);
  // await shell.run();

  // For now, run as HTTP server only
  final port = await app.serve();
  print('Tauriel app running at http://127.0.0.1:$port');
}

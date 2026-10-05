import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:test/test.dart';

// ignore: avoid_relative_lib_imports
import '../templates/default/lib/todo_app.dart';

const _testSecret = '0123456789abcdef0123456789abcdef';

String get _templateRoot {
  final current = Directory.current.path;
  final workspaceTemplate = p.join(current, 'apps', 'tauriel_cli', 'templates', 'default');
  if (Directory(workspaceTemplate).existsSync()) return workspaceTemplate;
  return p.join(current, 'templates', 'default');
}

Future<({String cookie, String token})> _csrf(Handler handler) async {
  final response = await handler(Request('GET', Uri.parse('http://localhost/')));
  final setCookie = response.headers['set-cookie'];
  if (setCookie == null) throw StateError('starter page did not set a CSRF cookie');
  final signed = setCookie.split(';').first.substring('__csrf='.length);
  return (cookie: signed, token: signed.substring(0, signed.indexOf('.')));
}

Future<Response> _post(
  Handler handler,
  ({String cookie, String token}) csrf,
  String command,
  Map<String, String> fields,
) async {
  return await handler(
    Request(
      'POST',
      Uri.parse('http://localhost/command/$command'),
      headers: {
        'content-type': 'application/x-www-form-urlencoded',
        'cookie': '__csrf=${csrf.cookie}',
        'x-csrf-token': csrf.token,
        'x-tauriel-request-id': 'template-test-request',
      },
      body: fields.entries
          .map((entry) => '${Uri.encodeQueryComponent(entry.key)}=${Uri.encodeQueryComponent(entry.value)}')
          .join('&'),
    ),
  );
}

TaurielApp _testApp() {
  return TaurielApp(
    config: const AppConfig(debug: true, csrfSecret: _testSecret),
    renderer: TrellisRenderer.development(templatesPath: p.join(_templateRoot, 'templates')),
  );
}

void main() {
  test('default template demonstrates todo crud commands and Trellis fragments', () async {
    final app = _testApp();
    final store = TodoStore(initialTodos: const []);
    expect(store.add(List.filled(121, 'x').join()), isFalse);
    configureTodoApp(app, store: store);
    final handler = app.buildHandler();
    final csrf = await _csrf(handler);
    addTearDown(app.close);

    final addResponse = await _post(handler, csrf, 'todo-add', {'title': 'Ship the starter'});
    final addBody = await addResponse.readAsString();
    expect(addResponse.statusCode, 200);
    expect(addResponse.headers['content-type'], 'text/html; charset=utf-8');
    expect(addBody, allOf(contains('id="todo-list"'), contains('Ship the starter')));
    expect(store.todos, hasLength(1));

    final id = store.todos.single.id.toString();
    final toggleResponse = await _post(handler, csrf, 'todo-toggle', {'id': id});
    final toggleBody = await toggleResponse.readAsString();
    expect(toggleResponse.statusCode, 200);
    expect(toggleBody, allOf(contains('Ship the starter'), contains('is-complete')));
    expect(store.todos.single.completed, isTrue);

    final filteredToggle = await _post(handler, csrf, 'todo-toggle', {'id': id, 'q': 'no match'});
    final filteredBody = await filteredToggle.readAsString();
    expect(filteredBody, allOf(contains('Nothing here yet'), isNot(contains('Ship the starter'))));

    final deleteResponse = await _post(handler, csrf, 'todo-delete', {'id': id});
    final deleteBody = await deleteResponse.readAsString();
    expect(deleteResponse.statusCode, 200);
    expect(deleteBody, allOf(contains('Nothing here yet'), isNot(contains('Ship the starter'))));
    expect(store.todos, isEmpty);
  });

  test('default template includes refresh named sse badge focus scroll and data-permanent filter', () async {
    final app = _testApp();
    final store = TodoStore();
    configureTodoApp(app, store: store);
    final handler = app.buildHandler();
    final csrf = await _csrf(handler);
    addTearDown(app.close);

    final eventFuture = app.events.stream.take(3).toList();
    final response = await _post(handler, csrf, 'todo-add', {'title': 'Prove live updates'});
    expect(response.statusCode, 200);
    await response.readAsString();
    final events = await eventFuture.timeout(const Duration(seconds: 2));

    expect(events.map((event) => event.type), ['refresh', 'stream-action', 'todo-count']);
    expect(
      events[0].data,
      isA<Map<String, Object>>().having((data) => data['requestId'], 'request id', 'template-test-request'),
    );
    expect(
      events[1].data,
      isA<Map<String, Object>>()
          .having((data) => data['action'], 'action', 'update')
          .having((data) => data['target'], 'target', 'todo-count'),
    );
    expect(
      events[2].data,
      isA<Map<String, Object>>().having((data) => data['count'], 'remaining count', store.remainingCount),
    );

    final template = File(p.join(_templateRoot, 'templates', 'todos.html')).readAsStringSync();
    final source = File(p.join(_templateRoot, 'lib', 'todo_app.dart')).readAsStringSync();
    final browserSource = File(p.join(_templateRoot, 'web', 'app.js')).readAsStringSync();
    expect(
      template,
      allOf([
        contains('hx-sse:connect="/events"'),
        // htmx 4 removed hx-ext: extensions are global once registered, so the attribute is dead markup.
        isNot(contains('hx-ext=')),
        contains('id="todo-count"'),
        contains('id="todo-filter"'),
        contains('type="search"'),
        contains('data-permanent'),
        contains('hx-include="#todo-filter"'),
        contains('hx-push-url="true"'),
        contains('src="/app.js"'),
        // Without an icon link the webview requests /favicon.ico and logs a 404 on every launch.
        contains('<link rel="icon" href="/favicon.svg"'),
        contains('data-reset-on-success'),
      ]),
    );
    expect(File(p.join(_templateRoot, 'web', 'favicon.svg')).existsSync(), isTrue);
    expect(store.todos.length, greaterThanOrEqualTo(12), reason: 'the fixture must be long enough to exercise scroll');
    expect(
      source,
      allOf(contains('app.refresh('), contains("app.streamAction('update'"), contains("app.emit('todo-count'")),
    );
    expect(browserSource, allOf(contains("addEventListener('todo-count'"), contains("getElementById('todo-count')")));
    // The add form swaps the list, not itself, so the page must clear the input after a successful add.
    expect(
      browserSource,
      allOf(
        contains("addEventListener('htmx:finally:request'"),
        contains('data-reset-on-success'),
        contains('form.reset()'),
      ),
    );
  });
}

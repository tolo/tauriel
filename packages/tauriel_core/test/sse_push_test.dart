import 'dart:async';
import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:test/test.dart';

void main() {
  group('S01 named event broadcast', () {
    test('every active listener receives the same SSE frame under 100 ms', () async {
      final bus = EventBus();
      addTearDown(bus.close);
      final first = bus.stream.map((event) => event.toSse()).first;
      final second = bus.stream.map((event) => event.toSse()).first;
      final stopwatch = Stopwatch()..start();

      bus.emit('todo-count', {'count': 2});

      final events = await Future.wait([first, second]);
      stopwatch.stop();
      expect(events, everyElement('event: todo-count\ndata: {"count":2}\n\n'));
      expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 100)));
    });

    test('refresh reaches an observable SSE frame under 100 ms', () async {
      final bus = EventBus();
      addTearDown(bus.close);
      final frame = bus.stream.map((event) => event.toSse()).first;
      final stopwatch = Stopwatch()..start();

      bus.refresh();

      expect(await frame, 'event: refresh\ndata: {}\n\n');
      stopwatch.stop();
      expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 100)));
    });

    test('rejects unsupported payloads before emitting a frame', () async {
      final bus = EventBus();
      addTearDown(bus.close);
      var received = 0;
      final subscription = bus.stream.listen((_) => received++);
      addTearDown(subscription.cancel);

      expect(() => bus.emit('invalid', Object()), throwsArgumentError);
      await Future<void>.delayed(Duration.zero);

      expect(received, 0);
    });
  });

  group('S02 replay-free disconnect and reconnect', () {
    test('a reconnected listener receives future events only', () async {
      final bus = EventBus();
      addTearDown(bus.close);
      final connectedEvents = bus.stream.take(2).toList();
      var disconnectedCount = 0;
      final disconnected = bus.stream.listen((_) => disconnectedCount++);
      await disconnected.cancel();

      bus.emit('first', true);
      final reconnectedEvent = bus.stream.first;
      bus.emit('second', true);

      expect((await connectedEvents).map((event) => event.type), ['first', 'second']);
      expect((await reconnectedEvent).type, 'second');
      expect(disconnectedCount, 0);
    });
  });

  group('S03 refresh and capped stream actions', () {
    test('refresh carries an optional originating request id', () async {
      final app = TaurielApp(config: const AppConfig());
      addTearDown(app.close);
      final withRequestId = app.events.stream.first;

      app.refresh(
        request: Request(
          'POST',
          Uri.parse('http://localhost/command/save'),
          headers: {taurielRequestIdHeader: 'req-123'},
        ),
      );

      expect((await withRequestId).toSse(), contains('data: {"requestId":"req-123"}'));

      final withoutRequestId = app.events.stream.first;
      app.refresh();
      expect((await withoutRequestId).toSse(), 'event: refresh\ndata: {}\n\n');
    });

    test('helpers serialize the capped action, target, and HTML vocabulary', () async {
      final app = TaurielApp(config: const AppConfig());
      addTearDown(app.close);
      final actions = <String, void Function()>{
        'append': () => app.append(target: 'todos', html: '<li>A</li>'),
        'prepend': () => app.prepend(target: 'todos', html: '<li>A</li>'),
        'before': () => app.before(target: 'todos', html: '<li>A</li>'),
        'after': () => app.after(target: 'todos', html: '<li>A</li>'),
        'replace': () => app.replace(target: 'todos', html: '<li>A</li>'),
        'update': () => app.update(target: 'todos', html: '<li>A</li>'),
        'remove': () => app.remove(target: 'todos'),
        'morph': () => app.morph(target: 'todos', html: '<li>A</li>'),
      };

      for (final entry in actions.entries) {
        final eventFuture = app.events.stream.first;
        entry.value();
        final event = await eventFuture;
        expect(event.type, 'stream-action');
        expect(event.data, containsPair('action', entry.key));
        expect(event.data, containsPair('target', 'todos'));
        if (entry.key == 'remove') {
          expect(event.data, isNot(contains('html')));
        } else {
          expect(event.data, containsPair('html', '<li>A</li>'));
        }
      }

      final refreshFuture = app.events.stream.first;
      app.streamAction('refresh');
      expect((await refreshFuture).toSse(), 'event: refresh\ndata: {}\n\n');
    });

    test('invalid stream actions throw before emitting a frame', () async {
      final app = TaurielApp(config: const AppConfig());
      addTearDown(app.close);
      var received = 0;
      final subscription = app.events.stream.listen((_) => received++);
      addTearDown(subscription.cancel);

      expect(() => app.streamAction('slide', target: 'todos', html: '<li>A</li>'), throwsArgumentError);
      await Future<void>.delayed(Duration.zero);

      expect(received, 0);
    });
  });

  group('S04 partial payload contract', () {
    test('resolves targets and swaps in document order', () {
      final payload = HxPartialPayload([
        const HxPartial(id: 'todos', html: 'A'),
        const HxPartial(target: '.count', swap: 'outerHTML', html: 'B'),
      ]);

      expect(payload.partials.map((partial) => partial.resolvedTarget), ['#todos', '.count']);
      expect(payload.partials.map((partial) => partial.swap), ['innerHTML', 'outerHTML']);
      expect(
        payload.toHtml(),
        '<hx-partial id="todos">A</hx-partial>'
        '<hx-partial hx-target=".count" hx-swap="outerHTML">B</hx-partial>',
      );
    });

    test('hx-target wins over id', () {
      const partial = HxPartial(id: 'ignored', target: '.count', html: 'B');

      expect(partial.resolvedTarget, '.count');
    });

    test('rejects an empty S04 partial payload', () {
      expect(() => HxPartialPayload(const []), throwsArgumentError);
    });
  });

  group('S06 streamed events route', () {
    test('GET /events streams frames through the event route slot', () async {
      final app = TaurielApp(config: const AppConfig());
      addTearDown(app.close);
      app.setRouteHandler(TaurielRouteSlot.appAssets, (request) => Response.ok('asset fallback'));
      final response = await app.buildHandler()(Request('GET', Uri.parse('http://localhost/events')));
      final frames = StreamIterator(utf8.decoder.bind(response.read()));
      addTearDown(frames.cancel);

      expect(response.context['shelf.io.buffer_output'], isFalse);
      expect(await frames.moveNext().timeout(const Duration(milliseconds: 100)), isTrue);
      expect(frames.current, ': connected\n\n');
      final namedEvent = frames.moveNext();

      app.emit('todo-count', {'count': 2});

      expect(response.statusCode, 200);
      expect(response.headers['content-type'], contains('text/event-stream'));
      expect(await namedEvent.timeout(const Duration(milliseconds: 100)), isTrue);
      expect(frames.current, 'event: todo-count\ndata: {"count":2}\n\n');
    });

    test('events route immediately handshakes before a subsequent named event', () async {
      final app = TaurielApp(config: const AppConfig());
      addTearDown(app.close);
      final response = await app.buildHandler()(Request('GET', Uri.parse('http://localhost/events')));
      final frames = StreamIterator(utf8.decoder.bind(response.read()));
      addTearDown(frames.cancel);

      expect(await frames.moveNext().timeout(const Duration(milliseconds: 100)), isTrue);
      expect(frames.current, ': connected\n\n');

      final namedEvent = frames.moveNext();
      app.emit('todo-count', {'count': 7});
      expect(await namedEvent.timeout(const Duration(milliseconds: 100)), isTrue);
      expect(frames.current, 'event: todo-count\ndata: {"count":7}\n\n');
    });

    test('non-GET requests are rejected by security before the event route slot', () async {
      final app = TaurielApp(config: const AppConfig());
      addTearDown(app.close);

      final response = await app.buildHandler()(Request('POST', Uri.parse('http://localhost/events')));

      expect(response.statusCode, 403);
    });
  });
}

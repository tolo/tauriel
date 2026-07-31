import 'package:tauriel_core/tauriel_core.dart';

/// In-memory state for the starter application's todo list.
final class TodoStore {
  TodoStore({Iterable<String>? initialTodos}) {
    for (final title in initialTodos ?? _starterTodos) {
      add(title);
    }
  }

  final List<TodoItem> _todos = [];
  var _nextId = 1;

  List<TodoItem> get todos => List.unmodifiable(_todos);

  int get remainingCount => _todos.where((todo) => !todo.completed).length;

  bool add(String title) {
    final normalized = title.trim();
    if (normalized.isEmpty || normalized.length > 120) return false;
    _todos.insert(0, TodoItem(id: _nextId++, title: normalized));
    return true;
  }

  bool toggle(int id) {
    final todo = _find(id);
    if (todo == null) return false;
    todo.completed = !todo.completed;
    return true;
  }

  bool delete(int id) => _todos.remove(_find(id));

  Map<String, dynamic> model({String filter = ''}) {
    final query = filter.trim().toLowerCase();
    final visible = query.isEmpty ? _todos : _todos.where((todo) => todo.title.toLowerCase().contains(query));
    final items = visible.map((todo) => todo.toTemplateModel()).toList(growable: false);
    return {
      'todos': items,
      'hasTodos': items.isNotEmpty,
      'empty': items.isEmpty,
      'filter': filter,
      'remainingCount': remainingCount,
      'totalCount': _todos.length,
    };
  }

  TodoItem? _find(int id) {
    for (final todo in _todos) {
      if (todo.id == id) return todo;
    }
    return null;
  }
}

/// One todo item owned by [TodoStore].
final class TodoItem {
  TodoItem({required this.id, required this.title});

  final int id;
  final String title;
  bool completed = false;

  Map<String, Object> toTemplateModel() => {
    'id': id,
    'title': title,
    'completed': completed,
    'marker': completed ? '✓' : '',
    'cssClass': completed ? 'todo-item is-complete' : 'todo-item',
    'toggleLabel': completed ? 'Mark $title incomplete' : 'Mark $title complete',
    'deleteLabel': 'Delete $title',
  };
}

/// Registers the page and command surface demonstrated by the starter app.
TodoStore configureTodoApp(TaurielApp app, {TodoStore? store}) {
  final todos = store ?? TodoStore();

  app.page(
    '/',
    template: 'todos',
    htmxFragment: 'todo-list',
    model: (request) => todos.model(filter: request.url.queryParameters['q'] ?? ''),
  );

  app.command('todo-add', (context) async {
    final changed = todos.add(context.param('title'));
    if (changed) _announceMutation(app, context, todos);
    return _renderList(app, context, todos);
  });

  app.command('todo-toggle', (context) async {
    final changed = todos.toggle(int.tryParse(context.param('id')) ?? -1);
    if (changed) _announceMutation(app, context, todos);
    return _renderList(app, context, todos);
  });

  app.command('todo-delete', (context) async {
    final changed = todos.delete(int.tryParse(context.param('id')) ?? -1);
    if (changed) _announceMutation(app, context, todos);
    return _renderList(app, context, todos);
  });

  return todos;
}

Future<HtmlResponse> _renderList(TaurielApp app, CommandContext context, TodoStore store) {
  return app.renderer.renderFragment(
    context.request,
    template: 'todos',
    fragment: 'todo-list',
    model: store.model(filter: context.param('q')),
  );
}

void _announceMutation(TaurielApp app, CommandContext context, TodoStore store) {
  app.refresh(request: context.request);
  app.streamAction('update', target: 'todo-count', html: '${store.remainingCount}', request: context.request);
  app.emit('todo-count', {'count': store.remainingCount});
}

const _starterTodos = [
  'Read the generated app',
  'Add a command handler',
  'Render a Trellis fragment',
  'Watch SSE refresh every window',
  'Preserve filter state',
  'Try the dark appearance',
  'Inspect the local asset routes',
  'Keep state inside the server isolate',
  'Build a second page',
  'Write a focused test',
  'Run dart analyze',
  'Ship something thoughtful',
];

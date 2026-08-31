#import <AppKit/AppKit.h>

#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <errno.h>
#include <libgen.h>
#include <mach-o/dyld.h>
#include <pthread.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

typedef void *webview_t;
typedef webview_t (*webview_create_fn)(int, void *);
typedef int (*webview_action_fn)(webview_t);
typedef int (*webview_string_fn)(webview_t, const char *);
typedef int (*webview_size_fn)(webview_t, int, int, int);

static webview_t shell_webview;
static webview_action_fn webview_terminate_fn;
static pid_t serve_pid = -1;

static void terminate_webview(void *context) {
  (void)context;
  if (shell_webview != NULL && webview_terminate_fn != NULL) {
    webview_terminate_fn(shell_webview);
  }
}

static void activate_application(void *context) {
  (void)context;
  [NSApp activateIgnoringOtherApps:YES];
}

static void install_main_menu(const char *title) {
  NSString *app_name = [NSString stringWithUTF8String:title];
  NSMenu *main_menu = [[NSMenu alloc] initWithTitle:@""];

  NSMenuItem *app_menu_item = [[NSMenuItem alloc] initWithTitle:@""
                                                         action:nil
                                                  keyEquivalent:@""];
  NSMenu *app_menu = [[NSMenu alloc] initWithTitle:app_name];
  NSMenuItem *quit_item =
      [app_menu addItemWithTitle:[@"Quit " stringByAppendingString:app_name]
                          action:@selector(terminate:)
                   keyEquivalent:@"q"];
  quit_item.keyEquivalentModifierMask = NSEventModifierFlagCommand;
  app_menu_item.submenu = app_menu;
  [main_menu addItem:app_menu_item];

  NSMenuItem *edit_menu_item = [[NSMenuItem alloc] initWithTitle:@"Edit"
                                                          action:nil
                                                   keyEquivalent:@""];
  NSMenu *edit_menu = [[NSMenu alloc] initWithTitle:@"Edit"];
  NSMenuItem *copy_item = [edit_menu addItemWithTitle:@"Copy"
                                               action:@selector(copy:)
                                        keyEquivalent:@"c"];
  copy_item.keyEquivalentModifierMask = NSEventModifierFlagCommand;
  NSMenuItem *paste_item = [edit_menu addItemWithTitle:@"Paste"
                                                action:@selector(paste:)
                                         keyEquivalent:@"v"];
  paste_item.keyEquivalentModifierMask = NSEventModifierFlagCommand;
  edit_menu_item.submenu = edit_menu;
  [main_menu addItem:edit_menu_item];

  NSApp.mainMenu = main_menu;
}

static void *stdin_watchdog(void *context) {
  (void)context;
  char buffer[64];
  while (read(STDIN_FILENO, buffer, sizeof(buffer)) > 0) {
  }
  dispatch_async_f(dispatch_get_main_queue(), NULL, terminate_webview);
  return NULL;
}

struct parent_watch {
  int queue;
  pid_t pid;
};

static int create_parent_watch(pid_t parent_pid) {
  int queue = kqueue();
  if (queue == -1) {
    fprintf(stderr, "tauriel_shell: kqueue: %s\n", strerror(errno));
    return -1;
  }

  struct kevent change;
  EV_SET(&change, parent_pid, EVFILT_PROC, EV_ADD | EV_ENABLE | EV_ONESHOT,
         NOTE_EXIT, 0, NULL);
  if (kevent(queue, &change, 1, NULL, 0, NULL) == -1) {
    fprintf(stderr, "tauriel_shell: watch parent %d: %s\n", parent_pid,
            strerror(errno));
    close(queue);
    return -1;
  }
  return queue;
}

static void *parent_watchdog(void *raw_watch) {
  struct parent_watch *watch = raw_watch;
  struct kevent event;
  int count = kevent(watch->queue, NULL, 0, &event, 1, NULL);
  if (count == 1 && event.ident == (uintptr_t)watch->pid &&
      event.filter == EVFILT_PROC && (event.fflags & NOTE_EXIT) != 0) {
    dispatch_async_f(dispatch_get_main_queue(), NULL, terminate_webview);
  } else if (count == -1) {
    fprintf(stderr, "tauriel_shell: parent watch: %s\n", strerror(errno));
  }
  return NULL;
}

static void *drain_serve_output(void *raw_stream) {
  FILE *stream = raw_stream;
  char buffer[4096];
  while (fgets(buffer, sizeof(buffer), stream) != NULL) {
    fputs(buffer, stderr);
  }
  fclose(stream);
  return NULL;
}

static char *start_serve_command(const char *command) {
  int output_pipe[2];
  if (pipe(output_pipe) == -1) {
    fprintf(stderr, "tauriel_shell: serve command pipe: %s\n", strerror(errno));
    return NULL;
  }

  serve_pid = fork();
  if (serve_pid == -1) {
    fprintf(stderr, "tauriel_shell: serve command fork: %s\n", strerror(errno));
    close(output_pipe[0]);
    close(output_pipe[1]);
    return NULL;
  }
  if (serve_pid == 0) {
    close(output_pipe[0]);
    if (dup2(output_pipe[1], STDOUT_FILENO) == -1) {
      _exit(126);
    }
    close(output_pipe[1]);
    execl("/bin/sh", "sh", "-c", command, (char *)NULL);
    _exit(127);
  }

  close(output_pipe[1]);
  FILE *output = fdopen(output_pipe[0], "r");
  if (output == NULL) {
    fprintf(stderr, "tauriel_shell: serve command output: %s\n",
            strerror(errno));
    close(output_pipe[0]);
    return NULL;
  }

  char reported_url[4096];
  if (fgets(reported_url, sizeof(reported_url), output) == NULL) {
    fprintf(stderr,
            "tauriel_shell: serve command exited before reporting a URL\n");
    fclose(output);
    return NULL;
  }
  char *terminator = strpbrk(reported_url, "\r\n");
  if (terminator == NULL) {
    fprintf(stderr,
            "tauriel_shell: serve command URL must be newline-terminated and "
            "shorter than %zu bytes\n",
            sizeof(reported_url));
    fclose(output);
    return NULL;
  }
  *terminator = '\0';
  if (reported_url[0] == '\0') {
    fprintf(stderr, "tauriel_shell: serve command reported an empty URL\n");
    fclose(output);
    return NULL;
  }

  pthread_t drain_thread;
  if (pthread_create(&drain_thread, NULL, drain_serve_output, output) != 0) {
    fprintf(stderr, "tauriel_shell: unable to drain serve command output\n");
    fclose(output);
    return NULL;
  }
  pthread_detach(drain_thread);
  return strdup(reported_url);
}

static void stop_serve_command(void) {
  if (serve_pid <= 0) {
    return;
  }
  if (kill(serve_pid, SIGTERM) == -1 && errno != ESRCH) {
    fprintf(stderr, "tauriel_shell: terminate serve command: %s\n",
            strerror(errno));
  }
  for (int attempt = 0; attempt < 20; attempt++) {
    pid_t result = waitpid(serve_pid, NULL, WNOHANG);
    if (result == serve_pid || (result == -1 && errno == ECHILD)) {
      serve_pid = -1;
      return;
    }
    usleep(100000);
  }
  kill(serve_pid, SIGKILL);
  waitpid(serve_pid, NULL, 0);
  serve_pid = -1;
}

static bool parse_positive_int(const char *value, int *result) {
  char *end = NULL;
  long parsed = strtol(value, &end, 10);
  if (value[0] == '\0' || end == NULL || *end != '\0' || parsed <= 0 ||
      parsed > 32767) {
    return false;
  }
  *result = (int)parsed;
  return true;
}

static void print_usage(void) {
  fprintf(stderr, "usage: tauriel_shell (--url <url> | --serve-cmd <command>) "
                  "[--title <title>] "
                  "[--width <pixels>] [--height <pixels>] [--debug]\n");
}

int main(int argc, char **argv) {
  const char *url = NULL;
  const char *serve_command = NULL;
  const char *title = "Tauriel";
  int width = 800;
  int height = 600;
  bool debug = false;

  for (int index = 1; index < argc; index++) {
    if (strcmp(argv[index], "--debug") == 0) {
      debug = true;
      continue;
    }
    if (index + 1 >= argc) {
      print_usage();
      return 2;
    }
    const char *value = argv[++index];
    if (strcmp(argv[index - 1], "--url") == 0) {
      url = value;
    } else if (strcmp(argv[index - 1], "--serve-cmd") == 0) {
      serve_command = value;
    } else if (strcmp(argv[index - 1], "--title") == 0) {
      title = value;
    } else if (strcmp(argv[index - 1], "--width") == 0) {
      if (!parse_positive_int(value, &width)) {
        fprintf(stderr, "tauriel_shell: invalid width: %s\n", value);
        return 2;
      }
    } else if (strcmp(argv[index - 1], "--height") == 0) {
      if (!parse_positive_int(value, &height)) {
        fprintf(stderr, "tauriel_shell: invalid height: %s\n", value);
        return 2;
      }
    } else {
      print_usage();
      return 2;
    }
  }

  if ((url == NULL) == (serve_command == NULL)) {
    print_usage();
    return 2;
  }
  char *reported_url = NULL;
  if (serve_command != NULL) {
    reported_url = start_serve_command(serve_command);
    if (reported_url == NULL) {
      stop_serve_command();
      return 1;
    }
    url = reported_url;
  }

  pid_t parent_pid = getppid();
  if (parent_pid <= 1) {
    fprintf(stderr, "tauriel_shell: parent process is unavailable\n");
    stop_serve_command();
    free(reported_url);
    return 1;
  }
  int parent_queue = create_parent_watch(parent_pid);
  if (parent_queue == -1) {
    stop_serve_command();
    free(reported_url);
    return 1;
  }

  char executable_path[4096];
  uint32_t executable_path_size = sizeof(executable_path);
  if (_NSGetExecutablePath(executable_path, &executable_path_size) != 0) {
    fprintf(stderr, "tauriel_shell: executable path is too long\n");
    close(parent_queue);
    stop_serve_command();
    free(reported_url);
    return 1;
  }
  char absolute_path[4096];
  if (realpath(executable_path, absolute_path) == NULL) {
    fprintf(stderr, "tauriel_shell: resolve executable path: %s\n",
            strerror(errno));
    close(parent_queue);
    stop_serve_command();
    free(reported_url);
    return 1;
  }
  char library_path[4352];
  snprintf(library_path, sizeof(library_path), "%s/libwebview.dylib",
           dirname(absolute_path));

  void *library = dlopen(library_path, RTLD_NOW | RTLD_LOCAL);
  if (library == NULL) {
    fprintf(stderr, "tauriel_shell: dlopen %s: %s\n", library_path, dlerror());
    close(parent_queue);
    stop_serve_command();
    free(reported_url);
    return 1;
  }
  webview_create_fn webview_create =
      (webview_create_fn)dlsym(library, "webview_create");
  webview_string_fn webview_set_title =
      (webview_string_fn)dlsym(library, "webview_set_title");
  webview_size_fn webview_set_size =
      (webview_size_fn)dlsym(library, "webview_set_size");
  webview_string_fn webview_navigate =
      (webview_string_fn)dlsym(library, "webview_navigate");
  webview_action_fn webview_run =
      (webview_action_fn)dlsym(library, "webview_run");
  webview_action_fn webview_destroy =
      (webview_action_fn)dlsym(library, "webview_destroy");
  webview_terminate_fn = (webview_action_fn)dlsym(library, "webview_terminate");
  if (webview_create == NULL || webview_set_title == NULL ||
      webview_set_size == NULL || webview_navigate == NULL ||
      webview_run == NULL || webview_destroy == NULL ||
      webview_terminate_fn == NULL) {
    fprintf(stderr,
            "tauriel_shell: libwebview.dylib is missing required symbols\n");
    dlclose(library);
    close(parent_queue);
    stop_serve_command();
    free(reported_url);
    return 1;
  }

  [NSApplication sharedApplication];
  install_main_menu(title);
  shell_webview = webview_create(debug ? 1 : 0, NULL);
  if (shell_webview == NULL) {
    fprintf(stderr, "tauriel_shell: webview_create failed\n");
    dlclose(library);
    close(parent_queue);
    stop_serve_command();
    free(reported_url);
    return 1;
  }
  int result = webview_set_title(shell_webview, title);
  if (result == 0) {
    result = webview_set_size(shell_webview, width, height, 0);
  }
  if (result == 0) {
    result = webview_navigate(shell_webview, url);
  }
  if (result != 0) {
    fprintf(stderr, "tauriel_shell: configure webview failed: %d\n", result);
    webview_destroy(shell_webview);
    shell_webview = NULL;
    dlclose(library);
    close(parent_queue);
    stop_serve_command();
    free(reported_url);
    return 1;
  }

  struct parent_watch parent_watch = {.queue = parent_queue, .pid = parent_pid};
  pthread_t stdin_thread;
  pthread_t parent_thread;
  if (pthread_create(&stdin_thread, NULL, stdin_watchdog, NULL) != 0 ||
      pthread_create(&parent_thread, NULL, parent_watchdog, &parent_watch) !=
          0) {
    fprintf(stderr, "tauriel_shell: unable to start parent watchdogs\n");
    webview_destroy(shell_webview);
    shell_webview = NULL;
    dlclose(library);
    close(parent_queue);
    stop_serve_command();
    free(reported_url);
    return 1;
  }
  pthread_detach(stdin_thread);
  pthread_detach(parent_thread);

  dispatch_async_f(dispatch_get_main_queue(), NULL, activate_application);
  fprintf(stderr, "TAURIEL_SHELL_WINDOW_OPEN pid=%d parent=%d url=%s\n",
          getpid(), parent_pid, url);
  fflush(stderr);
  result = webview_run(shell_webview);
  webview_destroy(shell_webview);
  shell_webview = NULL;
  dlclose(library);
  stop_serve_command();
  free(reported_url);
  return result == 0 ? 0 : 1;
}

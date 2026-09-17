#include <condition_variable>
#include <mutex>
#include <pthread.h>
#include <queue>
#include <stdint.h>
#include <stdio.h>
#include <string>
#include <thread>
#include <utility>

#include "include/dart_api.h"
#include "include/dart_engine.h"

extern "C" const uint8_t kDartSnapshotData[];
extern "C" const uint8_t kDartSnapshotText[];
extern "C" void A2A4SwiftReport(const char* message);

namespace {
std::mutex queue_mutex;
std::condition_variable queue_ready;
std::queue<Dart_Isolate> messages;
std::mutex cancel_mutex;
std::condition_variable cancel_ready;
bool cancel_requested = false;

struct RequestInputs {
  std::string command_method;
  std::string command_uri;
  std::string events_uri;
  std::string cookie_header;
  std::string csrf_header;
};

void Report(const char* message) {
  printf("%s workerMain=%s\n", message, pthread_main_np() == 0 ? "false" : "true");
  fflush(stdout);
  A2A4SwiftReport(message);
}

void ScheduleMessage(Dart_Isolate isolate, void*) {
  {
    std::lock_guard<std::mutex> lock(queue_mutex);
    messages.push(isolate);
  }
  queue_ready.notify_one();
}

void HandleMessageError(Dart_Handle error, Dart_Isolate) {
  Report(Dart_GetError(error));
}

void Run(RequestInputs inputs) {
  char* error = nullptr;
  DartEngine_MessageScheduler scheduler{ScheduleMessage, nullptr};
  DartEngine_SetDefaultMessageScheduler(scheduler);
  DartEngine_SetHandleMessageErrorCallback(HandleMessageError);
  if (!DartEngine_Init(&error)) {
    Report(error);
    return;
  }

  DartEngine_SnapshotData snapshot{};
  snapshot.script_uri = "tauriel://stage-a/a2_a4_probe.dart";
  snapshot.kind = DartEngine_SnapshotKind_AOT;
  snapshot.snapshot_data = kDartSnapshotData;
  snapshot.snapshot_text = kDartSnapshotText;
  Dart_Isolate isolate = DartEngine_CreateIsolate(snapshot, &error);
  if (isolate == nullptr) {
    Report(error);
    return;
  }
  DartEngine_SetMessageScheduler(scheduler, isolate);

  DartEngine_AcquireIsolate(isolate);
  Dart_EnterScope();
  Dart_Port port = Dart_GetMainPortId();
  Dart_SetCurrentThreadOwnsIsolate();
  const bool pinned = Dart_GetCurrentThreadOwnsIsolate(port);
  Dart_Handle arguments[] = {
      Dart_NewStringFromCString(inputs.command_method.c_str()),
      Dart_NewStringFromCString(inputs.command_uri.c_str()),
      Dart_NewStringFromCString(inputs.events_uri.c_str()),
      Dart_NewStringFromCString(inputs.cookie_header.c_str()),
      Dart_NewStringFromCString(inputs.csrf_header.c_str()),
  };
  Dart_Handle result = Dart_Invoke(Dart_RootLibrary(), Dart_NewStringFromCString("runStageA"), 5, arguments);
  if (Dart_IsError(result)) {
    Report(Dart_GetError(result));
    return;
  }
  Dart_Handle microtasks = DartEngine_DrainMicrotasksQueue();
  if (Dart_IsError(microtasks)) {
    Report(Dart_GetError(microtasks));
    return;
  }
  Dart_ExitScope();
  DartEngine_ReleaseIsolate();
  Report(pinned ? "A2_PIN_API true" : "A2_PIN_API false");

  while (true) {
    Dart_Isolate next = nullptr;
    {
      std::unique_lock<std::mutex> lock(queue_mutex);
      queue_ready.wait(lock, [] { return !messages.empty(); });
      next = messages.front();
      messages.pop();
    }
    DartEngine_HandleMessage(next);
  }
}
}  // namespace

extern "C" void TaurielProbeReport(const char* message) { Report(message); }

extern "C" void TaurielProbeWaitForCancel() {
  std::unique_lock<std::mutex> lock(cancel_mutex);
  cancel_ready.wait(lock, [] { return cancel_requested; });
}

extern "C" void A2A4CancelSse() {
  {
    std::lock_guard<std::mutex> lock(cancel_mutex);
    cancel_requested = true;
  }
  cancel_ready.notify_one();
}

extern "C" void A2A4Start(const char* command_method,
                            const char* command_uri,
                            const char* events_uri,
                            const char* cookie_header,
                            const char* csrf_header) {
  {
    std::lock_guard<std::mutex> lock(cancel_mutex);
    cancel_requested = false;
  }
  RequestInputs inputs{
      command_method,
      command_uri,
      events_uri,
      cookie_header,
      csrf_header,
  };
  std::thread(Run, std::move(inputs)).detach();
}

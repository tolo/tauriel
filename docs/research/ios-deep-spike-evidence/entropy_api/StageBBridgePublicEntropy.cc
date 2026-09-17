#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <pthread.h>
#include <queue>
#include <string>
#include <thread>
#include <utility>

#include <Security/SecRandom.h>

#include "dart_engine.h"
#include "include/dart_api.h"

extern "C" const uint8_t kDartSnapshotData[];
extern "C" const uint8_t kDartSnapshotText[];

extern "C" void StageBSwiftLog(const char *message);
extern "C" void StageBSwiftReady(bool aot, bool entropy);
extern "C" void StageBSwiftResponse(int64_t id, int32_t status,
                                    const char *mime);
extern "C" void StageBSwiftChunk(int64_t id, const uint8_t *bytes,
                                 intptr_t length);
extern "C" void StageBSwiftFinish(int64_t id);
extern "C" void StageBSwiftLocalhostPort(int32_t port, int32_t generation);

namespace {
enum class WorkKind { kDartMessage, kRequest, kCancel, kLifecycle };

struct Work {
  WorkKind kind;
  Dart_Isolate isolate = nullptr;
  int64_t id = 0;
  int32_t state = 0;
  std::string method;
  std::string uri;
};

std::mutex queue_mutex;
std::condition_variable queue_ready;
std::queue<Work> work_queue;
Dart_Isolate stage_b_isolate = nullptr;

bool PlatformEntropy(uint8_t *buffer, intptr_t length) {
  if (buffer == nullptr || length < 0) {
    return false;
  }
  return SecRandomCopyBytes(kSecRandomDefault, static_cast<size_t>(length),
                            buffer) == errSecSuccess;
}

void Log(const std::string &message) {
  std::string line =
      message + " workerMain=" + (pthread_main_np() == 0 ? "false" : "true");
  std::printf("%s\n", line.c_str());
  std::fflush(stdout);
  StageBSwiftLog(line.c_str());
}

void Enqueue(Work work) {
  {
    std::lock_guard<std::mutex> lock(queue_mutex);
    work_queue.push(std::move(work));
  }
  queue_ready.notify_one();
}

void ScheduleMessage(Dart_Isolate isolate, void *) {
  Work work{WorkKind::kDartMessage};
  work.isolate = isolate;
  Enqueue(std::move(work));
}

void HandleMessageError(Dart_Handle error, Dart_Isolate) {
  Log(std::string("B_DART_MESSAGE_ERROR detail=") + Dart_GetError(error));
}

bool Invoke(const char *function_name, int argument_count,
            Dart_Handle *arguments) {
  DartEngine_AcquireIsolate(stage_b_isolate);
  Dart_EnterScope();
  Dart_Handle result =
      Dart_Invoke(Dart_RootLibrary(), Dart_NewStringFromCString(function_name),
                  argument_count, arguments);
  if (Dart_IsError(result)) {
    Log(std::string("B_DART_INVOKE_ERROR function=") + function_name +
        " detail=" + Dart_GetError(result));
    Dart_ExitScope();
    DartEngine_ReleaseIsolate();
    return false;
  }
  Dart_Handle microtasks = DartEngine_DrainMicrotasksQueue();
  if (Dart_IsError(microtasks)) {
    Log(std::string("B_DART_MICROTASK_ERROR function=") + function_name +
        " detail=" + Dart_GetError(microtasks));
    Dart_ExitScope();
    DartEngine_ReleaseIsolate();
    return false;
  }
  Dart_ExitScope();
  DartEngine_ReleaseIsolate();
  return true;
}

void Run(std::string mode) {
  char *error = nullptr;
  DartEngine_MessageScheduler scheduler{ScheduleMessage, nullptr};
  DartEngine_SetDefaultMessageScheduler(scheduler);
  DartEngine_SetHandleMessageErrorCallback(HandleMessageError);
  if (!DartEngine_InitWithEntropySource(PlatformEntropy, &error)) {
    Log(std::string("B1_ENGINE_INIT REFUTED detail=") +
        (error == nullptr ? "unknown" : error));
    return;
  }

  DartEngine_SnapshotData snapshot{};
  snapshot.script_uri = "tauriel://stage-b/stage_b_probe.dart";
  snapshot.kind = DartEngine_SnapshotKind_AOT;
  snapshot.snapshot_data = kDartSnapshotData;
  snapshot.snapshot_text = kDartSnapshotText;
  stage_b_isolate = DartEngine_CreateIsolate(snapshot, &error);
  if (stage_b_isolate == nullptr) {
    Log(std::string("B1_CREATE_ISOLATE REFUTED detail=") +
        (error == nullptr ? "unknown" : error));
    return;
  }

  DartEngine_SetMessageScheduler(scheduler, stage_b_isolate);
  Log(std::string("B1_ENGINE_READY aot=") +
      (Dart_IsPrecompiledRuntime() ? "true" : "false") +
      " entropyCallback=public-platform linkedSnapshot=true");

  DartEngine_AcquireIsolate(stage_b_isolate);
  Dart_EnterScope();
  Dart_Port port = Dart_GetMainPortId();
  Dart_SetCurrentThreadOwnsIsolate();
  bool owns_isolate = Dart_GetCurrentThreadOwnsIsolate(port);
  Dart_Handle argument = Dart_NewStringFromCString(mode.c_str());
  Dart_Handle result =
      Dart_Invoke(Dart_RootLibrary(), Dart_NewStringFromCString("startStageB"),
                  1, &argument);
  if (Dart_IsError(result)) {
    Log(std::string("B1_START REFUTED detail=") + Dart_GetError(result));
    Dart_ExitScope();
    DartEngine_ReleaseIsolate();
    return;
  }
  Dart_Handle microtasks = DartEngine_DrainMicrotasksQueue();
  if (Dart_IsError(microtasks)) {
    Log(std::string("B1_START_MICROTASK REFUTED detail=") +
        Dart_GetError(microtasks));
    Dart_ExitScope();
    DartEngine_ReleaseIsolate();
    return;
  }
  Dart_ExitScope();
  DartEngine_ReleaseIsolate();
  Log(std::string("B1_THREAD_OWNERSHIP ownsIsolate=") +
      (owns_isolate ? "true" : "false"));

  while (true) {
    Work work{WorkKind::kDartMessage};
    {
      std::unique_lock<std::mutex> lock(queue_mutex);
      queue_ready.wait(lock, [] { return !work_queue.empty(); });
      work = std::move(work_queue.front());
      work_queue.pop();
    }
    switch (work.kind) {
    case WorkKind::kDartMessage:
      DartEngine_HandleMessage(work.isolate);
      break;
    case WorkKind::kRequest: {
      DartEngine_AcquireIsolate(stage_b_isolate);
      Dart_EnterScope();
      Dart_Handle arguments[] = {
          Dart_NewInteger(work.id),
          Dart_NewStringFromCString(work.method.c_str()),
          Dart_NewStringFromCString(work.uri.c_str()),
      };
      Dart_Handle invoke_result = Dart_Invoke(
          Dart_RootLibrary(), Dart_NewStringFromCString("handleSchemeRequest"),
          3, arguments);
      if (Dart_IsError(invoke_result)) {
        Log(std::string("B2_REQUEST_INVOKE_ERROR detail=") +
            Dart_GetError(invoke_result));
      }
      DartEngine_DrainMicrotasksQueue();
      Dart_ExitScope();
      DartEngine_ReleaseIsolate();
      break;
    }
    case WorkKind::kCancel: {
      DartEngine_AcquireIsolate(stage_b_isolate);
      Dart_EnterScope();
      Dart_Handle argument = Dart_NewInteger(work.id);
      Dart_Handle invoke_result = Dart_Invoke(
          Dart_RootLibrary(), Dart_NewStringFromCString("cancelSchemeRequest"),
          1, &argument);
      if (Dart_IsError(invoke_result)) {
        Log(std::string("B3_CANCEL_INVOKE_ERROR detail=") +
            Dart_GetError(invoke_result));
      }
      DartEngine_DrainMicrotasksQueue();
      Dart_ExitScope();
      DartEngine_ReleaseIsolate();
      break;
    }
    case WorkKind::kLifecycle: {
      DartEngine_AcquireIsolate(stage_b_isolate);
      Dart_EnterScope();
      Dart_Handle argument = Dart_NewInteger(work.state);
      Dart_Handle invoke_result = Dart_Invoke(
          Dart_RootLibrary(), Dart_NewStringFromCString("handleLifecycle"), 1,
          &argument);
      if (Dart_IsError(invoke_result)) {
        Log(std::string("B3_LIFECYCLE_INVOKE_ERROR detail=") +
            Dart_GetError(invoke_result));
      }
      DartEngine_DrainMicrotasksQueue();
      Dart_ExitScope();
      DartEngine_ReleaseIsolate();
      break;
    }
    }
  }
}
} // namespace

extern "C" __attribute__((visibility("default"))) void
StageBReport(const char *message) {
  Log(message);
}
extern "C" __attribute__((visibility("default"))) void
StageBReady(bool aot, bool entropy) {
  StageBSwiftReady(aot, entropy);
}
extern "C" __attribute__((visibility("default"))) void
StageBResponse(int64_t id, int32_t status, const char *mime) {
  StageBSwiftResponse(id, status, mime);
}
extern "C" __attribute__((visibility("default"))) void
StageBChunk(int64_t id, const uint8_t *bytes, intptr_t length) {
  StageBSwiftChunk(id, bytes, length);
}
extern "C" __attribute__((visibility("default"))) void
StageBFinish(int64_t id) {
  StageBSwiftFinish(id);
}
extern "C" __attribute__((visibility("default"))) void
StageBLocalhostPort(int32_t port, int32_t generation) {
  StageBSwiftLocalhostPort(port, generation);
}

extern "C" void StageBStart(const char *mode) {
  std::thread(Run, std::string(mode)).detach();
}

extern "C" void StageBRequest(int64_t id, const char *method, const char *uri) {
  Work work{WorkKind::kRequest};
  work.id = id;
  work.method = method;
  work.uri = uri;
  Enqueue(std::move(work));
}

extern "C" void StageBCancel(int64_t id) {
  Work work{WorkKind::kCancel};
  work.id = id;
  Enqueue(std::move(work));
}

extern "C" void StageBLifecycle(int32_t state) {
  Work work{WorkKind::kLifecycle};
  work.state = state;
  Enqueue(std::move(work));
}

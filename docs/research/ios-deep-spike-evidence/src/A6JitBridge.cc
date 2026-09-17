#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>

#include "include/dart_api.h"
#include "include/dart_engine.h"

namespace {
char* Copy(const char* kind, const char* value) {
  char* output = nullptr;
  asprintf(&output, "%s=%s dartOnMain=%s", kind, value, pthread_main_np() == 0 ? "false" : "true");
  return output;
}
}  // namespace

extern "C" char* A6JitRun(const char* kernel_path) {
  char* error = nullptr;
  if (!DartEngine_Init(&error)) return Copy("error", error);
  DartEngine_SnapshotData snapshot = DartEngine_KernelFromFile(kernel_path, &error);
  if (error != nullptr) return Copy("error", error);
  Dart_Isolate isolate = DartEngine_CreateIsolate(snapshot, &error);
  if (isolate == nullptr) return Copy("error", error);
  DartEngine_AcquireIsolate(isolate);
  Dart_EnterScope();
  Dart_Handle result = Dart_Invoke(Dart_RootLibrary(), Dart_NewStringFromCString("getValue"), 0, nullptr);
  if (Dart_IsError(result)) return Copy("error", Dart_GetError(result));
  const char* value = nullptr;
  Dart_Handle conversion = Dart_StringToCString(result, &value);
  if (Dart_IsError(conversion)) return Copy("error", Dart_GetError(conversion));
  char* output = Copy("dartValue", value);
  Dart_ExitScope();
  DartEngine_ReleaseIsolate();
  DartEngine_Shutdown();
  return output;
}

extern "C" void A6JitFree(char* value) { free(value); }

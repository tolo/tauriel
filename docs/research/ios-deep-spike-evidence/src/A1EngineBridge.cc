#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "include/dart_api.h"
#include "include/dart_engine.h"

extern "C" const uint8_t kDartSnapshotData[];
extern "C" const uint8_t kDartSnapshotText[];

namespace {
char* CopyResult(const char* route, const char* value) {
  char* output = nullptr;
  asprintf(&output, "route=%s dartValue=%s dartOnMain=%s", route, value,
           pthread_main_np() == 0 ? "false" : "true");
  return output;
}

char* CopyError(const char* step, const char* error) {
  char* output = nullptr;
  asprintf(&output, "ERROR step=%s detail=%s", step, error == nullptr ? "unknown" : error);
  return output;
}
}  // namespace

extern "C" char* A1EngineRun() {
  char* error = nullptr;
  if (!DartEngine_Init(&error)) return CopyError("DartEngine_Init", error);

  DartEngine_SnapshotData snapshot{};
  snapshot.script_uri = "tauriel://a1/program1.dart";
  snapshot.kind = DartEngine_SnapshotKind_AOT;
  snapshot.snapshot_data = kDartSnapshotData;
  snapshot.snapshot_text = kDartSnapshotText;

  Dart_Isolate isolate = DartEngine_CreateIsolate(snapshot, &error);
  if (isolate == nullptr) return CopyError("DartEngine_CreateIsolate", error);

  DartEngine_AcquireIsolate(isolate);
  Dart_EnterScope();
  Dart_Handle result = Dart_Invoke(Dart_RootLibrary(), Dart_NewStringFromCString("getValue"), 0, nullptr);
  if (Dart_IsError(result)) {
    char* output = CopyError("Dart_Invoke", Dart_GetError(result));
    Dart_ExitScope();
    DartEngine_ReleaseIsolate();
    return output;
  }
  const char* value = nullptr;
  Dart_Handle conversion = Dart_StringToCString(result, &value);
  if (Dart_IsError(conversion)) {
    char* output = CopyError("Dart_StringToCString", Dart_GetError(conversion));
    Dart_ExitScope();
    DartEngine_ReleaseIsolate();
    return output;
  }
  char* output = CopyResult("dart_engine_static", value);
  Dart_ExitScope();
  DartEngine_ReleaseIsolate();
  DartEngine_Shutdown();
  return output;
}

extern "C" void A1Free(char* value) { free(value); }

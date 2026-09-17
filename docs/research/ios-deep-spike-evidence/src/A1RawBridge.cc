#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "include/dart_api.h"

extern "C" const uint8_t kDartSnapshotData[];
extern "C" const uint8_t kDartSnapshotText[];

namespace {
char* Result(const char* value) {
  char* output = nullptr;
  asprintf(&output, "route=libdart_aotruntime dartValue=%s dartOnMain=%s", value,
           pthread_main_np() == 0 ? "false" : "true");
  return output;
}

char* Error(const char* step, const char* detail) {
  char* output = nullptr;
  asprintf(&output, "ERROR step=%s detail=%s", step, detail == nullptr ? "unknown" : detail);
  return output;
}
}  // namespace

extern "C" char* A1RawRun() {
  const char* flags[] = {"--precompilation"};
  char* error = Dart_SetVMFlags(1, flags);
  if (error != nullptr) return Error("Dart_SetVMFlags", error);

  Dart_InitializeParams params{};
  params.version = DART_INITIALIZE_PARAMS_CURRENT_VERSION;
  error = Dart_Initialize(&params);
  if (error != nullptr) return Error("Dart_Initialize", error);

  Dart_IsolateFlags isolate_flags;
  Dart_IsolateFlagsInitialize(&isolate_flags);
  Dart_Isolate isolate = Dart_CreateIsolateGroup(
      "tauriel://a1/program1.dart", "main", kDartSnapshotData, kDartSnapshotText,
      &isolate_flags, nullptr, nullptr, &error);
  if (isolate == nullptr) return Error("Dart_CreateIsolateGroup", error);

  Dart_EnterScope();
  Dart_Handle result = Dart_Invoke(Dart_RootLibrary(), Dart_NewStringFromCString("getValue"), 0, nullptr);
  if (Dart_IsError(result)) return Error("Dart_Invoke", Dart_GetError(result));
  const char* value = nullptr;
  Dart_Handle conversion = Dart_StringToCString(result, &value);
  if (Dart_IsError(conversion)) return Error("Dart_StringToCString", Dart_GetError(conversion));
  char* output = Result(value);
  Dart_ExitScope();
  Dart_ShutdownIsolate();
  Dart_Cleanup();
  return output;
}

extern "C" void A1RawFree(char* value) { free(value); }

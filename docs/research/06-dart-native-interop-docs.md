# Dart Native Interop Research (2026-02-26)

## Executive Summary

Dart's native interop ecosystem is mature and production-ready for macOS AppKit integration. The stack consists of:
1. **`dart:ffi`** — Low-level C FFI (stable, builtin)
2. **`package:ffigen`** — Automatic bindings generator for C and Objective-C (stable, actively maintained)
3. **`package:objective_c`** — Dart-side helpers for Objective-C memory management (stable)
4. **Build hooks** + **native assets** — Experimental but functional (Dart 3.10+) for packaging and distributing compiled `.dylib` files

---

## 1. `package:objective_c` — Objective-C Runtime Bindings

**Publisher:** dart.dev
**Status:** Stable
**Latest Version:** Check [pub.dev/packages/objective_c](https://pub.dev/packages/objective_c)
**Repository:** https://github.com/dart-lang/native

### API Overview

The package provides memory management helpers and runtime bindings for Objective-C interop. It is **not** useful on its own — it exists as a support library for `package:ffigen`.

### Key Concepts

**Memory Management Mismatch:**
- Dart uses garbage collection
- Objective-C uses reference counting
- This is a common source of bugs (segfaults, use-after-free)

**Reference Counting from Dart:**
- References are **automatically retained** when the Dart wrapper object is created
- References are **automatically released** when the Dart object is garbage collected
- Manual control available via:
  - `retain()` and `release()` methods on wrapper objects
  - `retainAndReturnPointer()` method
  - Constructor options: `retain` and `release` parameters

**Debugging Memory Issues:**
- Enable asserts: when wrapper objects are created/destroyed, asserts verify the Objective-C object still exists
- This provides much better stack traces than raw segfaults
- Run with asserts enabled during development: `dart run --enable-asserts`

### Example Memory Pattern

```dart
import 'package:objective_c/objective_c.dart';

final player = AVAudioPlayer.alloc()
    .initWithContentsOfURL(fileUrl);
// Reference retained automatically

// When [player] goes out of scope and is garbage collected,
// reference is automatically released
```

---

## 2. `package:ffigen` — Bindings Generator

**Publisher:** dart.dev
**Status:** Stable, actively maintained
**Latest Version:** Check [pub.dev/packages/ffigen](https://pub.dev/packages/ffigen)
**Repository:** https://github.com/dart-lang/native
**Full Docs:** https://github.com/dart-lang/native/blob/main/pkgs/ffigen/doc/README.md

### Supported Languages

- **C** (primary, fully supported)
- **Objective-C** (well-supported via separate `language: 'objc'` config)
- **C++** — NOT supported (C headers only)

### How It Works

1. Parses C/Objective-C header files using **LLVM/Clang** backend
2. Generates Dart FFI bindings automatically
3. Handles:
   - Functions and globals
   - Structs and unions
   - Enums
   - Objective-C classes, protocols, categories
   - Type mappings and custom renaming

### Installation Requirements

**Prerequisites:**
- LLVM 9+ installed on system
- On macOS: Xcode command line tools (`xcode-select --install`)
- On Linux: `libclang-dev` (apt/dnf)
- On Windows: Visual Studio + LLVM

**Verify macOS SDK path:**
```bash
xcrun --show-sdk-path --sdk macosx
```

### Configuration (Dart API Recommended)

FFIgen can be configured via YAML (deprecated) or **Dart code** (recommended).

**Create `tool/generate_code.dart`:**

```dart
import 'package:ffigen/ffigen.dart';

final config = FfiGenerator(
  headers: Headers(
    entryPoints: [
      Uri.file(
        '$macSdkPath/System/Library/Frameworks/AppKit.framework/Headers/AppKit.h',
      ),
    ],
  ),
  objectiveC: ObjectiveC(
    interfaces: Interfaces.includeSet({'NSWindow', 'NSApplication'}),
  ),
  output: Output(
    dartFile: Uri.file('lib/appkit_bindings.dart'),
    objectiveCFile: Uri.file('lib/appkit_bindings.m'),
  ),
);

void main() => config.generate();
```

**Run generation:**
```bash
dart run tool/generate_code.dart
```

### Objective-C Specific Configuration

```dart
final config = FfiGenerator(
  headers: Headers(
    entryPoints: [
      Uri.file('$macSdkPath/System/Library/Frameworks/WebKit.framework/Headers/WebKit.h'),
    ],
  ),
  objectiveC: ObjectiveC(
    // Include specific classes
    interfaces: Interfaces.includeSet({
      'WKWebView',
      'WKWebViewConfiguration',
      'WKNavigationDelegate',
      'WKUIDelegate',
    }),
    // Exclude methods/properties
    instanceMethods: InstanceMethods.excludeSet({'foo:', 'bar:'}),
    // Rename classes and methods
    rename: {'WKWebView': 'WebKitView'},
    renameMember: {
      'WKWebView': {'loadHTMLString:baseURL:': 'loadHTML'},
    },
  ),
  output: Output(
    dartFile: Uri.file('lib/webkit_bindings.dart'),
    objectiveCFile: Uri.file('lib/webkit_bindings.m'),
  ),
);
```

### Important: Objective-C Glue Code

FFIgen may generate a `.m` (Objective-C) file. This is **required** for:
- Blocks
- Protocols
- Complex API patterns

**If generated, you MUST compile it into your package**, otherwise runtime exceptions occur.

### Example: AVAudioPlayer Usage

Full example: https://github.com/dart-lang/native/tree/main/pkgs/ffigen/example/objective_c

```dart
import 'dart:ffi';
import 'package:objective_c/objective_c.dart';
import 'avf_audio_bindings.dart';

const _dylibPath = '/System/Library/Frameworks/AVFAudio.framework/Versions/Current/AVFAudio';

void main(List<String> args) {
  // Load framework dylib
  DynamicLibrary.open(_dylibPath);

  for (final file in args) {
    // Convert Dart String → NSString
    final fileStr = NSString(file);

    // Convert to NSURL
    final fileUrl = NSURL.fileURLWithPath(fileStr);

    // Allocate + initialize (two-step Objective-C object creation)
    final player = AVAudioPlayer.alloc().initWithContentsOfURL(fileUrl);

    if (player != null) {
      // Call Objective-C method
      player.play();
    }
  }
}
```

### Key Patterns

**String conversion (NSString ↔ Dart String):**
```dart
// Dart → Objective-C
final nsStr = NSString('hello');

// Objective-C → Dart
final dartStr = nsStr.toDartString();
```

**Objective-C object lifecycle (alloc + init):**
```dart
// Most Objective-C classes require two-step initialization
final obj = ClassName.alloc().initWith...(...);

// Some provide convenience constructors (new*)
final obj = ClassName.newWithSomething(...);
```

**Error handling:**
```dart
// Many init methods can fail (return null)
final player = AVAudioPlayer.alloc().initWithContentsOfURL(fileUrl);
if (player == null) {
  print('Failed to initialize');
}
```

---

## 3. WKWebView, NSWindow, NSStatusBar Examples

**Status:** Feasible with `package:ffigen` + `package:objective_c`, but no unified example package exists yet.

### Configuration Template for WebKit

```dart
final config = FfiGenerator(
  headers: Headers(
    entryPoints: [
      Uri.file('$macSdkPath/System/Library/Frameworks/WebKit.framework/Headers/WebKit.h'),
    ],
  ),
  objectiveC: ObjectiveC(
    interfaces: Interfaces.includeSet({
      'WKWebView',
      'WKWebViewConfiguration',
      'WKNavigationDelegate',
      'WKUIDelegate',
      'WKPreferences',
      'WKWindowFeatures',
    }),
  ),
  output: Output(
    dartFile: Uri.file('lib/webkit_bindings.dart'),
    objectiveCFile: Uri.file('lib/webkit_bindings.m'),
  ),
);
```

### Configuration Template for AppKit

```dart
final config = FfiGenerator(
  headers: Headers(
    entryPoints: [
      Uri.file('$macSdkPath/System/Library/Frameworks/AppKit.framework/Headers/AppKit.h'),
    ],
  ),
  objectiveC: ObjectiveC(
    interfaces: Interfaces.includeSet({
      'NSWindow',
      'NSApplication',
      'NSStatusBar',
      'NSStatusItem',
      'NSMenu',
      'NSMenuItem',
      'NSView',
      'NSViewController',
    }),
  ),
  output: Output(
    dartFile: Uri.file('lib/appkit_bindings.dart'),
    objectiveCFile: Uri.file('lib/appkit_bindings.m'),
  ),
);
```

### Thread Safety Constraints

**Critical:** AppKit methods **must be called from the main thread**.

Known issue: https://github.com/dart-lang/sdk/issues/38315
Topic: "os dialogs fail when called via dart:ffi on macOS (thread pinning Dart standalone)"

**Pattern for main thread calls:**
```dart
// Use @Native annotations with callbacks to ensure main thread execution
// OR marshal calls through the Dart event loop to the main thread
// This requires careful coordination with the native thread model
```

**Current limitation:** The Dart runtime on macOS standalone may not pin to the main thread automatically. Consider:
- Using Dart's async/await with proper thread marshaling
- Wrapping AppKit calls in main-thread dispatch
- Using the Objective-C glue code (`.m` files) to handle thread coordination

---

## 4. Dart Native Assets & Build Hooks

**Status:** Experimental (Dart 3.10+), actively developed
**Publisher:** labs.dart.dev (experimental)
**Key Packages:**
- [`package:native_assets_cli`](https://pub.dev/packages/native_assets_cli) — CLI spec + implementation
- [`package:hooks`](https://pub.dev/packages/hooks) — Hook utilities
- [`package:code_assets`](https://pub.dev/packages/code_assets) — CodeAsset type support
- [`package:native_toolchain_c`](https://pub.dev/packages/native_toolchain_c) — C compiler toolchain

### Current Status (Feb 2026)

- **Stable in Dart:** Build hooks and code assets supported since Dart 3.10
- **Latest docs:** Updated 2026-02-12 (reflects Dart 3.11.0+)
- **Experimental:** API may change. Prefer Dart dev/master for CI
- **Future:** Native Assets v1.x milestone ~18% complete (as of Nov 2025)

### What It Does

Allows packages to:
1. Compile C/C++/Rust libraries during the Dart build process
2. Bundle compiled `.dylib` files with the package
3. Reference assets at runtime via asset IDs (`package:name/asset-name`)
4. Use `@Native` annotations instead of manual `DynamicLibrary.open()` calls

### Example Hook Structure

**Project layout:**
```
my_package/
  lib/
    example.dart        # Dart code using @Native
  src/
    example.c           # C source
  hook/
    build.dart          # Build hook
  pubspec.yaml
```

**`pubspec.yaml`:**
```yaml
environment:
  sdk: '^3.10.0'

dependencies:
  ffi: any
  objective_c: any

dev_dependencies:
  ffigen: any
  hooks: any
  code_assets: any
  native_toolchain_c: any
```

**`hook/build.dart`:**
```dart
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';
import 'package:logging/logging.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    final packageName = input.packageName;

    final cBuilder = CBuilder.library(
      name: packageName,
      assetName: '$packageName.dart',
      sources: ['src/$packageName.c'],
    );

    await cBuilder.run(
      input: input,
      output: output,
      logger: Logger('')
        ..level = Level.ALL
        ..onRecord.listen((record) => print(record.message)),
    );
  });
}
```

### Using Built Assets at Runtime

**Dart code with `@Native`:**
```dart
import 'package:ffi/ffi.dart';
import 'dart:ffi';

@Native<Int Function(Int, Int)>(
  assetId: 'package:my_package/my_library',
  isLeaf: true,
)
external int add(int a, int b);

void main() {
  print('Result: ${add(40, 2)}');
}
```

**Benefits over manual `DynamicLibrary.open()`:**
- No hardcoded dylib paths
- Automatic bundling and distribution
- Works across platforms (same code, different `.dylib`/`.dll`/`.so`)

### Build Hook Input/Output

**`BuildInput` (read-only):**
- `packageName` — Current package name
- `targetOS` — Platform (macos, linux, windows, ios, android)
- `targetArchitecture` — CPU arch (x64, arm64, etc.)
- `sharedOutputDirectory` — Where to place compiled assets
- `dependencies` — Metadata from dependency hooks

**`BuildOutputBuilder` (write-only):**
- `addAsset(CodeAsset(...))` — Register a compiled asset
- Assets must be placed in `sharedOutputDirectory`

### Automatic Hook Execution

Hooks run automatically during:
- `dart run`
- `dart build`
- `dart test`
- `flutter run` / `flutter build` (with `--enable-experiment=native-assets`)

Assets are cached and only rebuilt if inputs change.

---

## 5. Dart FFI Best Practices — macOS AppKit Integration

### Memory Safety

**Core principles:**
1. Match Dart lifetimes to Objective-C reference counting
2. Use `package:objective_c` helpers for memory management
3. Enable asserts during development to catch dangling pointers

**Pattern:**
```dart
import 'package:objective_c/objective_c.dart';

// Dart holds the reference
final nsString = NSString('test');

// When [nsString] leaves scope, Dart's GC releases the Objective-C reference
// No manual cleanup needed
```

### Thread Safety

**AppKit constraint:** UI operations must happen on the main thread.

**Current workaround:**
```dart
// FFIgen-generated bindings may not automatically marshal to main thread
// You may need to wrap calls in Objective-C code that dispatches to main

// Or use the Dart event loop + native callbacks
// This is an active area of development (see dart-lang/sdk#38315)
```

**Status:** The Dart team is improving main-thread pinning for macOS standalone. Check SDK release notes for improvements.

### Error Handling

**Pattern 1: Null return on failure**
```dart
final result = SomeClass.alloc().initWithPath(path);
if (result == null) {
  // Initialization failed
}
```

**Pattern 2: NSError output parameter**
```dart
// Generated bindings may include NSError** parameters
// Example: initWithContentsOfURL:error:
final error = Pointer<Pointer<NSError>>.allocate();
final result = Player.alloc().initWithURL(url, error);
if (result == null) {
  final err = error.value;
  print('Error: ${err.ref.description.toDartString()}');
  malloc.free(error);
}
```

### Loading System Frameworks

**Pattern:**
```dart
import 'dart:ffi';

const _frameworkPath = '/System/Library/Frameworks/WebKit.framework/Versions/Current/WebKit';

void loadFramework() {
  DynamicLibrary.open(_frameworkPath);
}
```

**Helper function:**
```dart
String getFrameworkPath(String frameworkName) {
  return '/System/Library/Frameworks/$frameworkName.framework/Versions/Current/$frameworkName';
}

// Usage
DynamicLibrary.open(getFrameworkPath('WebKit'));
DynamicLibrary.open(getFrameworkPath('AppKit'));
DynamicLibrary.open(getFrameworkPath('Foundation'));
```

### Linking to Your Own `.dylib`

**In `hook/build.dart`:**
```dart
// CBuilder compiles C code and outputs a .dylib
final cBuilder = CBuilder.library(
  name: 'my_native_lib',
  assetName: 'my_native_lib.dart',
  sources: ['src/native.c'],
);
```

**In Dart code (with native assets):**
```dart
@Native<Void Function()>(assetId: 'package:my_pkg/my_native_lib')
external void nativeFunction();
```

**In Dart code (manual `DynamicLibrary.open`):**
```dart
final dylib = DynamicLibrary.open(
  '$outputDir/libmy_native_lib.dylib',
);
final fn = dylib
    .lookup<NativeFunction<Void Function()>>('native_function')
    .asFunction<void Function()>();
fn();
```

---

## 6. Dart FFI Type Mapping Reference

### Common C ↔ Dart Type Mappings

| C Type | Dart FFI Type | Notes |
|--------|---------------|-------|
| `void` | `Void` | Marker only, can't instantiate |
| `int` | `Int32` or `Int64` (ABI-specific) |  |
| `long` | `Long` | ABI-specific (use `IntPtr` for pointer-sized) |
| `unsigned int` | `Uint32` | |
| `float` | `Float` | 32-bit |
| `double` | `Double` | 64-bit |
| `char*` | `Pointer<Utf8>` | UTF-8 C strings |
| `const char*` | `Pointer<Utf8>` | Read-only UTF-8 strings |
| `void*` | `Pointer<Void>` | Generic pointer |
| `int*` | `Pointer<Int32>` | Pointer to int |
| `struct foo` | `foo` (generated) | Generated struct wrapper |
| `void (*)(int)` | `NativeFunction<Void Function(Int32)>` | Function pointers |

### NSString (Objective-C String) Conversion

```dart
import 'package:objective_c/objective_c.dart';

// Dart String → NSString
final nsStr = NSString('hello');

// NSString → Dart String
final dartStr = nsStr.toDartString();

// Free the NSString when done (automatic via GC, but can be explicit)
nsStr.release();
```

---

## 7. Relevant Documentation Links

### Official Dart Documentation
- [Dart FFI Guide](https://dart.dev/interop/c-interop) — Core FFI reference
- [Dart Objective-C Interop](https://dart.dev/interop/objective-c-interop) — Main reference for macOS
- [Dart Build Hooks](https://dart.dev/tools/hooks) — Native assets bundling

### Package Documentation
- [`package:ffigen` API Docs](https://pub.dev/documentation/ffigen/latest/)
- [`package:objective_c` API Docs](https://pub.dev/packages/objective_c)
- [`package:native_assets_cli` API Docs](https://pub.dev/documentation/native_assets_cli/latest/)
- [`package:hooks` API Docs](https://pub.dev/documentation/hooks/latest/)
- [`package:code_assets` API Docs](https://pub.dev/documentation/code_assets/latest/)

### Examples & Repositories
- [FFIgen Example (AVAudioPlayer)](https://github.com/dart-lang/native/tree/main/pkgs/ffigen/example/objective_c)
- [Dart Native Repository](https://github.com/dart-lang/native) — FFIgen, objective_c, native_assets_cli
- [Dart FFI Samples](https://github.com/dart-lang/samples/tree/main/ffi) — Hello world, primitives, structs

### Active Issues & Discussion
- [dart-lang/sdk#50565](https://github.com/dart-lang/sdk/issues/50565) — Native assets feature tracking
- [dart-lang/sdk#38315](https://github.com/dart-lang/sdk/issues/38315) — Thread pinning / AppKit main thread calls
- [flutter#129757](https://github.com/flutter/flutter/issues/129757) — Flutter native assets

---

## Summary & Recommendations for DartClaw

### For Native GUI Integration (AppKit/WebKit)

1. **Use `package:ffigen` to generate bindings** for AppKit/WebKit headers
   - Dart API config (recommended)
   - Filter to specific classes (NSWindow, WKWebView, NSStatusBar)
   - Generate `.m` glue code if needed

2. **Use `package:objective_c` for memory management** (automatic)
   - Handles Objective-C reference counting
   - Enable asserts during development

3. **Handle main-thread constraints**
   - AppKit calls require main thread
   - Check dart-lang/sdk#38315 for status updates
   - May need Objective-C wrapper code to marshal calls

4. **For packaging compiled libraries:**
   - Use build hooks + native assets (Dart 3.10+, experimental)
   - Or manual `DynamicLibrary.open()` with hardcoded paths (simpler for now)

5. **Testing:**
   - Run with `--enable-asserts` to catch memory bugs early
   - Verify main-thread dispatch works on target macOS versions

### Versioning & Stability

- **Stable:** `dart:ffi`, `package:objective_c`, `package:ffigen`
- **Experimental:** Native assets, build hooks (API may change; use dev/master SDK for CI)
- **Recommended minimum Dart SDK:** 3.11.0 (as of Feb 2026)

---

Generated: 2026-02-26
Sources: dart.dev, pub.dev, github.com/dart-lang/native

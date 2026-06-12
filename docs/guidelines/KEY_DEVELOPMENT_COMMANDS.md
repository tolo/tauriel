# Key Development Commands

## Build

```bash
# Install / sync dependencies (workspace root)
dart pub get

# AOT compile CLI
dart compile exe apps/tauriel_cli/bin/tauriel.dart -o tauriel
```

## Code Quality

> **Line width: 120 chars** — enforced in analysis_options.yaml.

```bash
# Format a file or directory
dart format <file_or_dir>

# Static analysis + lint
dart analyze
```

## Testing

```bash
# All core tests
dart test packages/tauriel_core

# Specific package
dart test packages/tauriel_ffi

# Single test file
dart test packages/tauriel_core/test/some_test.dart
```

## Running (Development)

```bash
# Via CLI
dart run tauriel_cli:tauriel run

# Or directly via the example app
dart run templates/default/lib/main.dart
```

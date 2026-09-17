import 'dart:math';

@pragma('vm:entry-point', 'call')
String getValue() {
  try {
    return 'entropy=${Random.secure().nextInt(256)}';
  } catch (error) {
    return 'ERROR_ENTROPY $error';
  }
}

void main() {}

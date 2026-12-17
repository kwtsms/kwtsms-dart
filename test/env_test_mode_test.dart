// FILE:      test/env_test_mode_test.dart
// WHAT:      Unit tests for KWTSMS_TEST_MODE parsing in KwtSMS.fromEnv.
// WHY:       1, true, yes, on (any case, spaces ignored) = test mode; everything else = live.
// USAGE:     dart test test/env_test_mode_test.dart
// DEPENDS:   package:test. No network, no credentials.

import 'dart:io';

import 'package:kwtsms/kwtsms.dart';
import 'package:test/test.dart';

bool parse(String value) {
  final dir = Directory.systemTemp.createTempSync('kwtsms_env_');
  final file = File('${dir.path}/test.env')
    ..writeAsStringSync(
        'KWTSMS_USERNAME=u\nKWTSMS_PASSWORD=p\nKWTSMS_TEST_MODE=$value\n');
  try {
    return KwtSMS.fromEnv(envFile: file.path).testMode;
  } finally {
    dir.deleteSync(recursive: true);
  }
}

void main() {
  // The process environment wins over the file: skip when it is set.
  final envSet = Platform.environment.containsKey('KWTSMS_TEST_MODE');

  group('KWTSMS_TEST_MODE', () {
    for (final v in ['1', 'true', 'yes', 'on', 'Yes', ' TRUE ']) {
      test('"$v" -> test mode', () => expect(parse(v), isTrue));
    }
    for (final v in ['no', '0', 'off', '']) {
      test('"$v" -> live', () => expect(parse(v), isFalse));
    }
  }, skip: envSet ? 'KWTSMS_TEST_MODE set in the environment' : false);
}

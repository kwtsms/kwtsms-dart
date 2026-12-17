// FILE:    tool/live_test.dart
// WHAT:    Release live check: verify + one test=1 send through this package; prints parsed values and their types.
// USAGE:   run by .github/workflows/live-test.yml only (needs KWTSMS_USERNAME, KWTSMS_PASSWORD, KWTSMS_TEST_NUMBER).
import 'dart:io';

import 'package:kwtsms/kwtsms.dart';

Future<void> main() async {
  final sms = KwtSMS.fromEnv();
  if (!sms.testMode) {
    stderr.writeln('refused: test mode is off');
    exit(2);
  }
  final v = await sms.verify();
  print('verify ok=${v.ok} balance=${v.balance} (${v.balance.runtimeType})');
  final r = await sms.send(Platform.environment['KWTSMS_TEST_NUMBER']!,
      'kwtSMS Dart release live test');
  print(
      'send result=${r.result} code=${r.code} msgId=${r.msgId} numbers=${r.numbers} '
      'pointsCharged=${r.pointsCharged} (${r.pointsCharged.runtimeType}) balanceAfter=${r.balanceAfter}');
  if (r.result != 'OK') exit(1);
}

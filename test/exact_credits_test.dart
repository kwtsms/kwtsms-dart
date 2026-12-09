// FILE:      test/exact_credits_test.dart
// CREATED:   2026-12-09 15:35 +03
// TASK:      #2172
// AUTHOR:    M Alhassoun
// WHAT:      Offline test: verify(), balance() and send() read the *-exact credit fields.
// WHY:       The API sends decimal credits as *-exact next to rounded integers.
// USAGE:     dart test test/exact_credits_test.dart
// DEPENDS:   dart:io HttpOverrides, package:test. No network, no credentials.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kwtsms/kwtsms.dart';
import 'package:test/test.dart';

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient(this.answer);
  final Map<String, dynamic> answer;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _FakeRequest(answer);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest implements HttpClientRequest {
  _FakeRequest(this._answer);
  final Map<String, dynamic> _answer;

  @override
  final HttpHeaders headers = _FakeHeaders();

  @override
  int contentLength = -1;

  @override
  void add(List<int> data) {}

  @override
  Future<HttpClientResponse> close() async =>
      _FakeResponse(jsonEncode(_answer));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHeaders implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  _FakeResponse(this._json);
  final String _json;

  @override
  int get statusCode => 200;

  @override
  StreamSubscription<List<int>> listen(void Function(List<int> event)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(utf8.encode(_json)).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Generated pass-through number, same pattern as mock_bulk_test.dart.
final _mobile = '9659${1000000.toString()}';

const _balanceExact = {
  'result': 'OK',
  'available': 44,
  'purchased': 0,
  'available-exact': 44.5,
  'purchased-exact': 0,
};
const _sendExact = {
  'result': 'OK',
  'msg-id': 'e0ee7c696a883ee63e5e77f95c08339c',
  'numbers': 1,
  'points-charged': 3,
  'points-charged-exact': 2.5,
  'balance-after': 44,
  'balance-after-exact': 44.5,
};
const _sendPlain = {
  'result': 'OK',
  'msg-id': 'abc',
  'numbers': 1,
  'points-charged': 3,
  'balance-after': 44,
};

Future<T> _with<T>(Map<String, dynamic> answer, Future<T> Function() body) =>
    HttpOverrides.runZoned(body,
        createHttpClient: (_) => _FakeHttpClient(answer));

KwtSMS _client() =>
    KwtSMS('dart_username', 'dart_password', testMode: true, logFile: '');

void main() {
  test('verify() uses available-exact', () async {
    final sms = _client();
    final r = await _with(_balanceExact, () => sms.verify());
    expect(r.balance, 44.5);
    expect(sms.cachedBalance, 44.5);
  });

  test('balance() uses available-exact', () async {
    final sms = _client();
    expect(await _with(_balanceExact, () => sms.balance()), 44.5);
  });

  test('send() uses points-charged-exact and balance-after-exact', () async {
    final sms = _client();
    final r = await _with(_sendExact, () => sms.send(_mobile, 'Hello'));
    expect(r.pointsCharged, 2.5);
    expect(r.balanceAfter, 44.5);
  });

  test('answers without *-exact keys keep the plain values', () async {
    final sms = _client();
    final r = await _with(_sendPlain, () => sms.send(_mobile, 'Hello'));
    expect(r.pointsCharged, 3);
    expect(r.balanceAfter, 44);
  });
}

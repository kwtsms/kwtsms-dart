// Offline tests of the unknown outcome result and clientRef of send().
// An in-process fake HttpClient replays one scripted outcome per request, so
// nothing here touches the network.
//
// Usage: dart test test/unknown_outcome_test.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kwtsms/kwtsms.dart';
import 'package:test/test.dart';

const _action =
    'The message may have been accepted. Check the Sending Queue or message reports in your kwtSMS account before you send it again.';

const _okBody =
    '{"result":"OK","msg-id":"abc","numbers":1,"points-charged":1,"balance-after":99}';

String _many(int n) =>
    List.generate(n, (i) => '9655${(1000000 + i)}').join(',');

/// Sends every request to a local plain HTTP server.
class _LocalClient implements HttpClient {
  _LocalClient(this.port)
      : _real =
            HttpOverrides.runWithHttpOverrides(HttpClient.new, _NoOverrides());
  final int port;
  final HttpClient _real;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> postUrl(Uri url) =>
      _real.postUrl(Uri.parse('http://127.0.0.1:$port${url.path}'));

  @override
  void close({bool force = false}) => _real.close(force: force);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoOverrides extends HttpOverrides {}

/// One scripted outcome. [onPost] runs in postUrl (connect phase), [onClose]
/// in close() (request already written).
class _Step {
  _Step.reply(int status, String body)
      : onPost = null,
        onClose = (() async => _FakeResponse(status, body));
  _Step.connectFails(Object error)
      : onPost = (() => throw error),
        onClose = null;
  _Step.closeFails(Object error)
      : onPost = null,
        onClose = (() => throw error);
  _Step.delayed(Completer<void> gate, String body)
      : onPost = null,
        onClose = (() async {
          await gate.future;
          return _FakeResponse(200, body);
        });

  final Never Function()? onPost;
  final Future<HttpClientResponse> Function()? onClose;
}

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient(this.steps);
  final List<_Step> steps;
  int requests = 0;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    final step = steps[requests < steps.length ? requests : steps.length - 1];
    requests++;
    step.onPost?.call();
    return _FakeRequest(step);
  }

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest implements HttpClientRequest {
  _FakeRequest(this._step);
  final _Step _step;

  @override
  final HttpHeaders headers = _FakeHeaders();

  @override
  int contentLength = -1;

  @override
  bool followRedirects = true;

  @override
  void add(List<int> data) {}

  @override
  Future<HttpClientResponse> close() => _step.onClose!();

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
  _FakeResponse(this._status, this._body);
  final int _status;
  final String _body;

  @override
  int get statusCode => _status;

  @override
  StreamSubscription<List<int>> listen(void Function(List<int> event)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(utf8.encode(_body)).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _number = '96550000001';

KwtSMS _client() =>
    KwtSMS('dart_username', 'dart_password', testMode: true, logFile: '');

Future<T> _run<T>(_FakeHttpClient fake, Future<T> Function() body) =>
    HttpOverrides.runZoned(body, createHttpClient: (_) => fake);

void _expectUnknown(SendResult r) {
  expect(r.result, 'ERROR');
  expect(r.code, 'UNKNOWN_OUTCOME');
  expect(r.action, _action);
}

void main() {
  group('unknown outcome', () {
    test('timeout after the request was written is unknown, no second request',
        () async {
      final fake = _FakeHttpClient([
        _Step.closeFails(TimeoutException('timed out')),
        _Step.reply(200, _okBody),
      ]);
      final r = await _run(fake, () => _client().send(_number, 'Hi'));
      _expectUnknown(r);
      expect(fake.requests, 1);
    });

    test('connection reset after the request was written is unknown', () async {
      final fake = _FakeHttpClient(
          [_Step.closeFails(const SocketException('Connection reset'))]);
      final r = await _run(fake, () => _client().send(_number, 'Hi'));
      _expectUnknown(r);
      expect(fake.requests, 1);
    });

    test('502 HTML body is unknown', () async {
      final fake = _FakeHttpClient([
        _Step.reply(502, '<html>Bad Gateway</html>'),
        _Step.reply(200, _okBody)
      ]);
      final r = await _run(fake, () => _client().send(_number, 'Hi'));
      _expectUnknown(r);
      expect(fake.requests, 1);
    });

    test('JSON 502 without a result key is unknown', () async {
      final fake = _FakeHttpClient([
        _Step.reply(502, '{"message":"bad gateway"}'),
        _Step.reply(200, _okBody)
      ]);
      final r = await _run(fake, () => _client().send(_number, 'Hi'));
      _expectUnknown(r);
      expect(fake.requests, 1);
    });

    test('JSON 200 without a result key is unknown', () async {
      final fake = _FakeHttpClient([_Step.reply(200, '{"message":"hi"}')]);
      final r = await _run(fake, () => _client().send(_number, 'Hi'));
      _expectUnknown(r);
    });

    test('JSON that is not an object is unknown', () async {
      final fake = _FakeHttpClient([_Step.reply(200, '[1,2]')]);
      final r = await _run(fake, () => _client().send(_number, 'Hi'));
      _expectUnknown(r);
    });

    test('other exception type after the write is unknown, not re-sent in bulk',
        () async {
      final numbers =
          List.generate(1050, (i) => '9655${(1000000 + i).toString()}');
      final fake = _FakeHttpClient([
        _Step.reply(200, _okBody),
        _Step.closeFails(const TlsException('read failed')),
        _Step.reply(200, _okBody),
      ]);
      final r = await _run(fake, () => _client().sendBulk(numbers, 'Hi bulk'));
      expect(fake.requests, 3);
      expect(r.errors.length, 1);
      expect(r.errors.first.batch, 2);
      expect(r.errors.first.code, 'UNKNOWN_OUTCOME');
    });

    test('connection refused keeps the plain network error', () async {
      final fake = _FakeHttpClient(
          [_Step.connectFails(const SocketException('Connection refused'))]);
      final r = await _run(fake, () => _client().send(_number, 'Hi'));
      expect(r.result, 'ERROR');
      expect(r.code, isNot('UNKNOWN_OUTCOME'));
      expect(r.description, contains('Connection refused'));
    });

    test('other endpoints keep the plain error', () async {
      final fake =
          _FakeHttpClient([_Step.reply(502, '<html>Bad Gateway</html>')]);
      final r = await _run(fake, () => _client().verify());
      expect(r.ok, isFalse);
    });

    test('bulk continues after an unknown chunk and does not retry it',
        () async {
      final numbers =
          List.generate(1050, (i) => '9655${(1000000 + i).toString()}');
      final fake = _FakeHttpClient([
        _Step.reply(200, _okBody),
        _Step.closeFails(TimeoutException('timed out')),
        _Step.reply(200, _okBody),
      ]);
      final r = await _run(fake, () => _client().sendBulk(numbers, 'Hi bulk'));
      expect(fake.requests, 3);
      expect(r.result, 'PARTIAL');
      expect(r.errors.length, 1);
      expect(r.errors.first.batch, 2);
      expect(r.errors.first.code, 'UNKNOWN_OUTCOME');
      expect(r.errors.first.action, _action);
    });
  });

  test('a redirect or a null result is unknown, a coded 5xx is not', () async {
    for (final (status, body, code) in [
      (307, _okBody, 'UNKNOWN_OUTCOME'),
      (302, '{"result":"ERROR","code":"ERR003"}', 'UNKNOWN_OUTCOME'),
      (200, '{"result":null}', 'UNKNOWN_OUTCOME'),
      (500, _okBody, 'UNKNOWN_OUTCOME'),
      (502, '{"result":"ERROR","code":"X1"}', 'UNKNOWN_OUTCOME'),
      (502, '{"result":"ERROR","code":"ERR003"}', 'ERR003'),
    ]) {
      final fake = _FakeHttpClient([_Step.reply(status, body)]);
      final r = await _run(fake, () => _client().send(_number, 'Hi'));
      expect(r.code, code, reason: '$status $body');
      expect(fake.requests, 1);
    }
  });

  test('a send does not follow a redirect', () async {
    var hits = 0;
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((q) async {
      hits++;
      await q.drain<void>();
      q.response.statusCode = 303;
      q.response.headers.set('Location', '/again');
      await q.response.close();
    });
    final r = await HttpOverrides.runZoned(() => _client().send(_number, 'Hi'),
        createHttpClient: (_) => _LocalClient(server.port));
    await server.close(force: true);
    expect(r.code, 'UNKNOWN_OUTCOME');
    expect(hits, 1);
  });

  test('bulk with nothing accepted and one lost batch is unknown', () async {
    final fake = _FakeHttpClient([
      _Step.reply(200, '{"result":"ERROR","code":"ERR010"}'),
      _Step.closeFails(const SocketException('reset')),
    ]);
    final r = await _run(fake, () => _client().send(_many(501), 'Hi'));
    expect((r.result, r.code, r.action), ('ERROR', 'UNKNOWN_OUTCOME', _action));
  });

  group('clientRef', () {
    test('same reference with other content sends nothing', () async {
      final fake = _FakeHttpClient([_Step.reply(200, _okBody)]);
      final c = _client();
      await _run(fake, () async {
        expect((await c.send(_number, 'Hi', clientRef: 'r1')).result, 'OK');
        for (final r in [
          await c.send(_number, 'Other', clientRef: 'r1'),
          await c.send('96550000002', 'Hi', clientRef: 'r1'),
          await c.send(_number, 'Hi', sender: 'OTHER', clientRef: 'r1'),
        ]) {
          expect((r.result, r.code), ('ERROR', 'REFERENCE_REUSED'));
        }
      });
      expect(fake.requests, 1);
    });

    test('order and duplicates of the numbers do not matter', () async {
      final fake = _FakeHttpClient([_Step.reply(200, _okBody)]);
      final c = _client();
      await _run(fake, () async {
        await c.send('96550000001,96550000002', 'Hi', clientRef: 'r1');
        final again = await c.send('96550000002,96550000001,+96550000002', 'Hi',
            clientRef: 'r1');
        expect(again.alreadySent, isTrue);
      });
      expect(fake.requests, 1);
    });

    test('more than 500 numbers sends nothing', () async {
      final fake = _FakeHttpClient([_Step.reply(200, _okBody)]);
      final c = _client();
      final r =
          await _run(fake, () => c.send(_many(501), 'Hi', clientRef: 'r1'));
      expect((r.result, r.code), ('ERROR', 'ERR_INVALID_INPUT'));
      expect(fake.requests, 0);
      final ok =
          await _run(fake, () => c.send(_many(500), 'Hi', clientRef: 'r1'));
      expect(ok.result, 'OK');
    });

    test('the limit never drops a running send', () async {
      final gate = Completer<void>();
      final fake = _FakeHttpClient(
          [_Step.delayed(gate, _okBody), _Step.reply(200, _okBody)]);
      final c = _client();
      await _run(fake, () async {
        final slow = c.send(_number, 'Hi', clientRef: 'slow');
        for (var i = 0; i < 1005; i++) {
          await c.send(_number, 'Hi', clientRef: 'n$i');
        }
        expect((await c.send(_number, 'Hi', clientRef: 'slow')).code,
            'SEND_IN_PROGRESS');
        gate.complete();
        await slow;
      });
      expect(fake.requests, 1006);
    });

    test('repeat after OK sends once', () async {
      final fake = _FakeHttpClient([_Step.reply(200, _okBody)]);
      final c = _client();
      final both = await _run(
          fake,
          () async => [
                await c.send(_number, 'Hi', clientRef: 'r1'),
                await c.send(_number, 'Hi', clientRef: 'r1'),
              ]);
      expect(fake.requests, 1);
      expect(both[0].alreadySent, isFalse);
      expect(both[1].result, 'OK');
      expect(both[1].msgId, 'abc');
      expect(both[1].alreadySent, isTrue);
      expect(both[1].note, isNotNull);
    });

    test('repeat after unknown returns unknown without sending', () async {
      final fake =
          _FakeHttpClient([_Step.closeFails(TimeoutException('timed out'))]);
      final c = _client();
      final both = await _run(
          fake,
          () async => [
                await c.send(_number, 'Hi', clientRef: 'r1'),
                await c.send(_number, 'Hi', clientRef: 'r1'),
              ]);
      _expectUnknown(both[1]);
      expect(fake.requests, 1);
    });

    test('parallel calls with the same ref send once', () async {
      final gate = Completer<void>();
      final fake = _FakeHttpClient([_Step.delayed(gate, _okBody)]);
      final c = _client();
      final both = await _run(fake, () async {
        final first = c.send(_number, 'Hi', clientRef: 'r1');
        final second = await c.send(_number, 'Hi', clientRef: 'r1');
        gate.complete();
        return [await first, second];
      });
      expect(fake.requests, 1);
      expect(both[0].result, 'OK');
      expect(both[1].result, 'ERROR');
      expect(both[1].code, 'SEND_IN_PROGRESS');
    });

    test('an API error does not keep the ref', () async {
      final fake = _FakeHttpClient([
        _Step.reply(200,
            '{"result":"ERROR","code":"ERR003","description":"Wrong username or password."}'),
        _Step.reply(200, _okBody),
      ]);
      final c = _client();
      final both = await _run(
          fake,
          () async => [
                await c.send(_number, 'Hi', clientRef: 'r1'),
                await c.send(_number, 'Hi', clientRef: 'r1'),
              ]);
      expect(both[0].code, 'ERR003');
      expect(both[1].result, 'OK');
      expect(fake.requests, 2);
    });

    test('ref over 128 characters is rejected and nothing is sent', () async {
      final fake = _FakeHttpClient([_Step.reply(200, _okBody)]);
      final c = _client();
      final long =
          await _run(fake, () => c.send(_number, 'Hi', clientRef: 'x' * 129));
      expect(long.result, 'ERROR');
      expect(fake.requests, 0);
      final edge =
          await _run(fake, () => c.send(_number, 'Hi', clientRef: 'x' * 128));
      expect(edge.result, 'OK');
    });

    test('memory is bounded at 1000 refs', () async {
      final fake = _FakeHttpClient([_Step.reply(200, _okBody)]);
      final c = _client();
      await _run(fake, () async {
        for (var i = 0; i < 1005; i++) {
          await c.send(_number, 'Hi', clientRef: 'r$i');
        }
        expect(fake.requests, 1005);
        await c.send(_number, 'Hi', clientRef: 'r0'); // dropped, goes out again
        expect(fake.requests, 1006);
        await c.send(_number, 'Hi', clientRef: 'r1004'); // still kept
        expect(fake.requests, 1006);
      });
    });
  });

  group('blocked numbers', () {
    const many = 1050;
    List<String> numbers() =>
        List.generate(many, (i) => '9655${(1000000 + i).toString()}');
    String okWith(String extra) =>
        '{"result":"OK","msg-id":"abc","numbers":1,"points-charged":1,"balance-after":99,$extra}';

    test('ERR038 is final: its text, one request, reference free', () async {
      final fake = _FakeHttpClient([
        _Step.reply(
            406, '{"result":"ERROR","code":"ERR038","description":"Blocked."}'),
      ]);
      final c = _client();
      final both = await _run(
          fake,
          () async => [
                await c.send(_number, 'Hi', clientRef: 'r1'),
                await c.send(_number, 'Hi', clientRef: 'r1'),
              ]);
      expect(both[0].result, 'ERROR');
      expect(both[0].code, 'ERR038');
      expect(both[0].action,
          'The number does not accept SMS from kwtSMS. Nothing was charged. Do not send to this number again.');
      expect(both[1].code, 'ERR038');
      expect(fake.requests, 2);
    });

    test('OK answer gives the blocked numbers, unknown field ignored',
        () async {
      final fake = _FakeHttpClient([
        _Step.reply(
            200, okWith('"blocked-numbers":["96550000002"],"new-field":{}')),
      ]);
      final c = _client();
      final both = await _run(
          fake,
          () async => [
                await c.send(_number, 'Hi', clientRef: 'r1'),
                await c.send(_number, 'Hi', clientRef: 'r1'),
              ]);
      expect(both[0].result, 'OK');
      expect(both[0].blockedNumbers, ['96550000002']);
      expect(both[0].toJson()['blocked-numbers'], ['96550000002']);
      expect(both[1].alreadySent, isTrue);
      expect(both[1].blockedNumbers, ['96550000002']);
    });

    test('blocked-numbers that is not a list is ignored', () async {
      for (final bad in ['"96550000002"', '5', '{"a":1}', 'null']) {
        final fake = _FakeHttpClient(
            [_Step.reply(200, okWith('"blocked-numbers":$bad'))]);
        final r = await _run(fake, () => _client().send(_number, 'Hi'));
        expect(r.result, 'OK', reason: bad);
        expect(r.blockedNumbers, isEmpty, reason: bad);
      }
    });

    test('lists of all batches are joined', () async {
      final fake = _FakeHttpClient([
        _Step.reply(200, okWith('"blocked-numbers":["1"]')),
        _Step.reply(200, _okBody),
        _Step.reply(200, okWith('"blocked-numbers":["2"]')),
      ]);
      final r = await _run(fake, () => _client().sendBulk(numbers(), 'Hi'));
      expect(r.blockedNumbers, ['1', '2']);
      expect(r.toJson()['blocked-numbers'], ['1', '2']);

      final viaSend = _FakeHttpClient(
          [_Step.reply(200, okWith('"blocked-numbers":["3"]'))]);
      final s =
          await _run(viaSend, () => _client().send(numbers().join(','), 'Hi'));
      expect(s.blockedNumbers, ['3', '3', '3']);
    });
  });
}

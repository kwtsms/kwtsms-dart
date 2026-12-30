// HTTP request utility for kwtSMS API.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'logger.dart';

/// Base URL for the kwtSMS API.
const String apiBaseUrl = 'https://www.kwtsms.com/API/';

/// Library version, sent in the User-Agent. Must equal `version:` in
/// pubspec.yaml: a unit test and the publish workflow fail when it differs.
// added so kwtSMS can count accounts per integration.
// 0.2.0 release (User-Agent, placeholder number, ERR028 text).
// 0.5.0 release
const String kwtsmsVersion = '0.5.0';

/// Build the User-Agent from an optional app token: `[app token ]kwtsms-dart/<version>`.
///
/// The token is caller input, so control characters (CR/LF would split the
/// header) and non-ASCII characters are removed, whitespace runs become '-',
/// leading and trailing '-' are trimmed, and it is cut to 64 characters.
/// Empty gives the library token only.
// added for per-integration counts.
String buildUserAgent([String appName = '']) {
  final kept = appName.runes
      // non-ASCII spaces only above C1, so CR/LF never become '-'.
      .where((r) => (r >= 0x20 && r < 0x7f) || (r > 0x9f && _isSpace(r)))
      .map(String.fromCharCode)
      .join();
  var app =
      kept.replaceAll(RegExp(r'\s+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  if (app.length > 64) {
    app = app.substring(0, 64).replaceAll(RegExp(r'-+$'), '');
  }
  const lib = 'kwtsms-dart/$kwtsmsVersion';
  return app.isEmpty ? lib : '$app $lib';
}

bool _isSpace(int r) => String.fromCharCode(r).trim().isEmpty;

/// A send failed after the request may have reached kwtSMS (timeout or reset
/// after the request was written, non-JSON or cut-off reply). Only thrown for
/// the send endpoint. The library never retries it.
class UnknownOutcomeException extends HttpException {
  UnknownOutcomeException(super.message);
}

/// Make a POST request to a kwtSMS API endpoint.
///
/// Returns the parsed JSON response as a Map.
/// Throws [HttpException] on network errors.
/// Throws [FormatException] on invalid JSON responses.
Future<Map<String, dynamic>> apiRequest({
  required String endpoint,
  required Map<String, dynamic> payload,
  String logFile = '',
  // User-Agent header; empty sends the library token only.
  String userAgent = '',
}) async {
  final url = Uri.parse('$apiBaseUrl$endpoint/');
  String responseBody = '';
  bool success = false;
  String? errorMsg;
  final isSend = endpoint == 'send';
  // True once the request is handed to the socket: from then on the server may have it.
  var written = false;

  try {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 15);

    final request = await client.postUrl(url);
    // A followed redirect could post a message two times.
    if (isSend) request.followRedirects = false;
    request.headers.set('Content-Type', 'application/json');
    request.headers.set('Accept', 'application/json');
    // 'kwtsms-dart/<version>', prefixed by the app token when given.
    request.headers
        .set('User-Agent', userAgent.isEmpty ? buildUserAgent() : userAgent);

    final body = utf8.encode(jsonEncode(payload));
    request.contentLength = body.length;
    request.add(body);

    written = true;
    final response = await request.close().timeout(
          const Duration(seconds: 15),
        );

    responseBody = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 15));
    client.close(force: false);
    final httpStatus = response.statusCode;

    // Parse JSON response (read body even on 4xx/5xx)
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(responseBody) as Map<String, dynamic>;
    } catch (_) {
      errorMsg = 'Invalid JSON response: $responseBody';
      throw FormatException(errorMsg);
    }

    // A redirect, a missing or null "result", or a 5xx without a kwtSMS error code is not a verdict on a send: it may have been accepted.
    final apiError = data['result'] == 'ERROR' &&
        RegExp(r'^ERR\d+$').hasMatch('${data['code']}');
    if (isSend &&
        (data['result'] == null ||
            (httpStatus >= 300 && httpStatus < 400) ||
            (httpStatus >= 500 && !apiError))) {
      errorMsg = 'Unexpected reply (HTTP $httpStatus)';
      throw UnknownOutcomeException(errorMsg);
    }

    // prefer *-exact credit fields; plain key gets the exact value, *-exact key stays
    for (final k in const [
      'available',
      'purchased',
      'points-charged',
      'balance-after',
    ]) {
      final exact = data['$k-exact'];
      if (exact is num) data[k] = exact;
    }

    success = data['result'] == 'OK';
    if (!success) {
      errorMsg = data['description'] as String? ?? 'Unknown error';
    }

    return data;
  } on TimeoutException {
    errorMsg = 'Request timed out';
    if (isSend && written) throw UnknownOutcomeException(errorMsg);
    throw HttpException(errorMsg);
  } on SocketException catch (e) {
    errorMsg = 'Network error: ${e.message}';
    // A reset after the request was written is in doubt; connect and DNS failures are not.
    if (isSend && written) throw UnknownOutcomeException(errorMsg);
    rethrow;
  } on HttpException catch (e) {
    errorMsg = 'HTTP error: ${e.message}';
    if (isSend && written) throw UnknownOutcomeException(errorMsg);
    rethrow;
  } catch (e) {
    errorMsg ??= 'Request failed: $e';
    // Any failure after the request was written (cut-off or non-JSON reply, TLS error on read): the send may have been accepted.
    if (isSend && written) throw UnknownOutcomeException(errorMsg);
    if (e is FormatException || e is SocketException || e is HttpException) {
      rethrow;
    }
    throw HttpException(errorMsg);
  } finally {
    writeLog(
      logFile: logFile,
      endpoint: endpoint,
      request: payload,
      response: responseBody,
      ok: success,
      error: errorMsg,
    );
  }
}

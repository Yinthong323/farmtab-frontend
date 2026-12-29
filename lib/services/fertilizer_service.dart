import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'layer_service.dart';

// The dose needs the user's OK first (dosed or restarted a short time ago).
class ConfirmNeededException implements Exception {
  final String message;

  const ConfirmNeededException(this.message);
}

// Fertilizer pumps of a shelf: status, log, manual doses, auto switch.
class FertilizerService {
  static const Duration _timeout = Duration(seconds: 15);

  Future<Map<String, String>> _headers() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    if (token == null || token.isEmpty) {
      throw Exception('Access token not found. Please login again.');
    }

    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  Uri _uri(int siteId, int shelfId, [String path = '']) => Uri.parse(
    '${LayerService.baseUrl}/sites/$siteId/shelves/$shelfId/fertilizer$path',
  );

  // The decoded body, or an exception with the backend's own message
  dynamic _decode(http.Response response, String fallback) {
    dynamic body;

    try {
      body = jsonDecode(response.body);
    } catch (_) {
      // Not JSON: use the fallback message
    }

    if (response.statusCode == 200) return body;

    final detail = body is Map ? body['detail'] : null;

    if (detail is Map && detail['code'] == 'confirm_needed') {
      throw ConfirmNeededException(detail['message'].toString());
    }

    throw Exception(detail is String ? detail : fallback);
  }

  // "pumps" is empty for a shelf without fertilizer pumps
  Future<Map<String, dynamic>> getStatus({
    required int siteId,
    required int shelfId,
  }) async {
    final response = await http
        .get(_uri(siteId, shelfId), headers: await _headers())
        .timeout(_timeout);

    return Map<String, dynamic>.from(
      _decode(response, 'Unable to load the fertilizer pumps.') as Map,
    );
  }

  // Newest first. beforeId: the events older than this one.
  Future<List<Map<String, dynamic>>> getEvents({
    required int siteId,
    required int shelfId,
    int? beforeId,
  }) async {
    final query = beforeId == null ? '' : '?before_id=$beforeId';
    final response = await http
        .get(_uri(siteId, shelfId, '/events$query'), headers: await _headers())
        .timeout(_timeout);

    final list =
        _decode(response, 'Unable to load the fertilizer log.') as List;

    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> getEvent({
    required int siteId,
    required int shelfId,
    required int eventId,
  }) async {
    final response = await http
        .get(
          _uri(siteId, shelfId, '/events/$eventId'),
          headers: await _headers(),
        )
        .timeout(_timeout);

    return Map<String, dynamic>.from(
      _decode(response, 'Unable to follow the dose.') as Map,
    );
  }

  // One dose of pump 'A' or 'B'. Returns the event id, to follow it.
  // Throws ConfirmNeededException if there is a warning and confirm is false.
  Future<int> dose({
    required int siteId,
    required int shelfId,
    required String pump,
    bool confirm = false,
  }) async {
    final response = await http
        .post(
          _uri(siteId, shelfId, '/pumps/$pump/dose'),
          headers: await _headers(),
          body: jsonEncode({'confirm': confirm}),
        )
        .timeout(_timeout);

    return (_decode(response, 'Unable to send the dose.') as Map)['event_id']
        as int;
  }

  // Returns the server's message, for example that pump B was cancelled
  Future<String> setAuto({
    required int siteId,
    required int shelfId,
    required bool enabled,
  }) async {
    final response = await http
        .put(
          _uri(siteId, shelfId, '/auto'),
          headers: await _headers(),
          body: jsonEncode({'enabled': enabled}),
        )
        .timeout(_timeout);

    return (_decode(response, 'Unable to switch auto.') as Map)['message']
        .toString();
  }

  Future<void> updateSettings({
    required int siteId,
    required int shelfId,
    required int waitHours,
    required double gain,
  }) async {
    final response = await http
        .put(
          _uri(siteId, shelfId, '/settings'),
          headers: await _headers(),
          body: jsonEncode({'wait_hours': waitHours, 'gain': gain}),
        )
        .timeout(_timeout);

    _decode(response, 'Unable to save the settings.');
  }
}

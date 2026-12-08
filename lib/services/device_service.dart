// import 'dart:convert';

// import 'package:http/http.dart' as http;
// import 'package:shared_preferences/shared_preferences.dart';

// class DeviceService {
//   static const String baseUrl = 'http://cyphyai.usm.my:6002';

//   Future<String> _getAccessToken() async {
//     final prefs = await SharedPreferences.getInstance();

//     final token = prefs.getString('access_token');

//     if (token == null || token.isEmpty) {
//       throw Exception('Access token not found. Please login again.');
//     }

//     return token;
//   }

//   Future<List<Map<String, dynamic>>> getDevices({
//     required int organisationId,
//   }) async {
//     final token = await _getAccessToken();

//     final response = await http.get(
//       Uri.parse('$baseUrl/organisations/$organisationId/devices'),
//       headers: {'Authorization': 'Bearer $token'},
//     );

//     final data = jsonDecode(response.body);

//     if (response.statusCode == 200) {
//       return List<Map<String, dynamic>>.from(data);
//     }

//     if (data is Map<String, dynamic> && data['detail'] != null) {
//       throw Exception(data['detail']);
//     }

//     throw Exception('Unable to load devices.');
//   }

//   Future<Map<String, dynamic>> updateDeviceSerialNumber({
//     required int siteId,
//     required int shelfId,
//     required String deviceSerialNumber,
//   }) async {
//     final token = await _getAccessToken();

//     final uri = Uri.parse('$baseUrl/sites/$siteId/shelves/$shelfId/device')
//         .replace(queryParameters: {'device_serial_number': deviceSerialNumber});

//     final response = await http.put(
//       uri,
//       headers: {'Authorization': 'Bearer $token'},
//     );

//     final data = jsonDecode(response.body);

//     if (response.statusCode == 200) {
//       return Map<String, dynamic>.from(data);
//     }

//     if (data is Map<String, dynamic> && data['detail'] != null) {
//       throw Exception(data['detail']);
//     }

//     throw Exception('Unable to update device.');
//   }
// }

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class DeviceService {
  static const String baseUrl = 'http://cyphyai.usm.my:6002';

  Future<String> _getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();

    final token = prefs.getString('access_token');

    if (token == null || token.isEmpty) {
      throw Exception('Access token not found. Please login again.');
    }

    return token;
  }

  // ------------------------------------------------------------
  // Whether each shelf's device is Online (it has sent a sensor reading in
  // the last few seconds), Offline, or has never sent anything.
  // One request for all shelves. Returns shelf id -> the server's answer.
  // ------------------------------------------------------------
  Future<Map<int, Map<String, dynamic>>> getDeviceStatuses({
    required List<int> shelfIds,
  }) async {
    if (shelfIds.isEmpty) return {};

    final token = await _getAccessToken();

    final response = await http.get(
      Uri.parse('$baseUrl/device-status')
          .replace(queryParameters: {'shelf_ids': shelfIds.join(',')}),
      headers: {'Authorization': 'Bearer $token'},
    );

    final data = jsonDecode(utf8.decode(response.bodyBytes));

    if (response.statusCode == 200 && data is List) {
      return {
        for (final item in data)
          if (item is Map && item['shelf_id'] is int)
            item['shelf_id'] as int: Map<String, dynamic>.from(item),
      };
    }

    if (data is Map<String, dynamic> && data['detail'] is String) {
      throw Exception(data['detail']);
    }

    throw Exception('Unable to check the device connection.');
  }

  // ============================================================
  // CAMERAS (Raspberry Pi cameras, serial "C-" + Wi-Fi MAC)
  // ============================================================

  // Reads the server's "detail" message from a failed response.
  String _detail(http.Response response, String fallback) {
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));

      if (data is Map && data['detail'] is String) {
        return data['detail'] as String;
      }

      if (data is Map && data['detail'] is List) {
        return 'Please check the values you entered.';
      }
    } catch (_) {
      // Keep the fallback message.
    }

    return fallback;
  }

  // Every camera of the organisation, with its site, shelf and layer.
  Future<List<Map<String, dynamic>>> getCameras({
    required int organisationId,
  }) async {
    final token = await _getAccessToken();

    final response = await http.get(
      Uri.parse('$baseUrl/organisations/$organisationId/cameras'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode != 200) {
      throw Exception(_detail(response, 'Unable to load cameras.'));
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;

    return data
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  // Register a camera on a layer (Admin only).
  // The password is sent once and never returned by the server.
  Future<Map<String, dynamic>> registerCamera({
    required int siteId,
    required String serialNumber,
    String? name,
    required String password,
    required int shelfId,
    required int layerId,
  }) async {
    final token = await _getAccessToken();

    final response = await http.post(
      Uri.parse('$baseUrl/sites/$siteId/devices'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'serial_number': serialNumber,
        'name': (name == null || name.trim().isEmpty) ? null : name.trim(),
        'password': password,
        'shelf_id': shelfId,
        'layer_id': layerId,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(_detail(response, 'Unable to register the camera.'));
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map;

    return Map<String, dynamic>.from(data['device'] as Map);
  }

  // Move a camera to another layer of the same site (Admin only).
  // The server refuses (409) while the current layer has an active cycle.
  Future<void> reassignCamera({
    required int siteId,
    required int deviceId,
    required int shelfId,
    required int layerId,
  }) async {
    final token = await _getAccessToken();

    final response = await http.put(
      Uri.parse('$baseUrl/sites/$siteId/devices/$deviceId/layer'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'shelf_id': shelfId, 'layer_id': layerId}),
    );

    if (response.statusCode != 200) {
      throw Exception(_detail(response, 'Unable to move the camera.'));
    }
  }

  // ============================================================
  // SENSORS (serial "S-" + MAC, one per shelf)
  // ============================================================

  // Every sensor of the organisation, with its site and shelf.
  // Unassigned sensors (their shelf was deleted) have shelf and site null.
  Future<List<Map<String, dynamic>>> getSensors({
    required int organisationId,
  }) async {
    final token = await _getAccessToken();

    final response = await http.get(
      Uri.parse('$baseUrl/organisations/$organisationId/sensors'),
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode != 200) {
      throw Exception(_detail(response, 'Unable to load sensors.'));
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;

    return data
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  // Register a sensor on a shelf (Admin only).
  // The password is sent once and never returned by the server.
  Future<Map<String, dynamic>> registerSensor({
    required int siteId,
    required String serialNumber,
    String? name,
    required String password,
    required int shelfId,
  }) async {
    final token = await _getAccessToken();

    final response = await http.post(
      Uri.parse('$baseUrl/sites/$siteId/sensors'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'serial_number': serialNumber,
        'name': (name == null || name.trim().isEmpty) ? null : name.trim(),
        'password': password,
        'shelf_id': shelfId,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception(_detail(response, 'Unable to register the sensor.'));
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map;

    return Map<String, dynamic>.from(data['device'] as Map);
  }

  // Move a sensor to a shelf of [siteId] (Admin only). Open alerts on the
  // shelf it leaves are resolved by the server.
  // Returns the sensor as it is now.
  Future<Map<String, dynamic>> reassignSensor({
    required int siteId,
    required int deviceId,
    required int shelfId,
  }) async {
    final token = await _getAccessToken();

    final response = await http.put(
      Uri.parse('$baseUrl/sites/$siteId/sensors/$deviceId/shelf'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'shelf_id': shelfId}),
    );

    if (response.statusCode != 200) {
      throw Exception(_detail(response, 'Unable to move the sensor.'));
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map;

    return Map<String, dynamic>.from(data);
  }

  // Set or change a sensor's password (organisation Admin only).
  // The same call works whether it had one or not; the password is
  // sent once and never returned.
  Future<void> setSensorPassword({
    required int organisationId,
    required int deviceId,
    required String password,
  }) async {
    final token = await _getAccessToken();

    final response = await http.put(
      Uri.parse(
        '$baseUrl/organisations/$organisationId/sensors/$deviceId/password',
      ),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'password': password}),
    );

    if (response.statusCode != 200) {
      throw Exception(_detail(response, 'Unable to save the password.'));
    }
  }
}

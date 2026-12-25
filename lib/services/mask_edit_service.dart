import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'layer_service.dart';

// "Modify Green Mask" developer tool (admins only, behind ENABLE_MASK_EDITOR).
// The server counts the green pixels of every saved mask itself; the app
// only sends the black/white mask image.
class MaskEditService {
  static const String baseUrl = LayerService.baseUrl;

  Future<String> _getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    if (token == null || token.isEmpty) {
      throw Exception('Access token not found. Please login again.');
    }

    return token;
  }

  String _errorMessage(http.Response response, String fallback) {
    if (response.statusCode == 404 && response.body.contains('"Not Found"')) {
      return 'The mask editor is turned off on the server.';
    }

    try {
      final body = jsonDecode(response.body);

      if (body is Map && body['detail'] is String) {
        return body['detail'] as String;
      }

      if (body is Map && body['detail'] is List) {
        return 'Please check the values you entered.';
      }
    } catch (_) {
      // Keep the fallback message.
    }

    return fallback;
  }

  String _shelf(int siteId, int shelfId) =>
      '$baseUrl/sites/$siteId/shelves/$shelfId';

  String _photo(int siteId, int shelfId, int layerId, int imageId) =>
      '${_shelf(siteId, shelfId)}/layers/$layerId/images/$imageId';

  Future<Map<String, dynamic>> _get(Uri uri, String fallback) async {
    final token = await _getAccessToken();
    final response = await http.get(
      uri,
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode != 200) {
      throw Exception(_errorMessage(response, fallback));
    }

    return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
  }

  Future<Map<String, dynamic>> _post(Uri uri, String fallback) async {
    final token = await _getAccessToken();
    final response = await http.post(
      uri,
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode != 200) {
      throw Exception(_errorMessage(response, fallback));
    }

    return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
  }

  // ------------------------------------------------------------
  // The bytes of a photo or mask file ('/uploads/...'), for the editor
  // ------------------------------------------------------------
  Future<Uint8List> fetchBytes(String path) async {
    final response = await http
        .get(Uri.parse(LayerService.imageUrl(path)))
        .timeout(const Duration(seconds: 60));

    if (response.statusCode != 200) {
      throw Exception('Unable to download $path (${response.statusCode}).');
    }

    return response.bodyBytes;
  }

  // ------------------------------------------------------------
  // Every editable photo of one shelf: tab 'active' (growing cycles)
  // or 'past' (harvested / aborted). layers -> cycles -> photos.
  // ------------------------------------------------------------
  Future<Map<String, dynamic>> getPhotos({
    required int siteId,
    required int shelfId,
    required String tab,
  }) {
    return _get(
      Uri.parse('${_shelf(siteId, shelfId)}/mask-editor/photos?tab=$tab'),
      'Unable to load the photos.',
    );
  }

  // ------------------------------------------------------------
  // One photo for the editor: automatic result, current edit, draft,
  // all edits, ROI and the mask the editor should start from.
  // ------------------------------------------------------------
  Future<Map<String, dynamic>> getEditorPhoto({
    required int siteId,
    required int shelfId,
    required int layerId,
    required int imageId,
  }) {
    return _get(
      Uri.parse('${_photo(siteId, shelfId, layerId, imageId)}/mask-editor'),
      'Unable to load this photo.',
    );
  }

  // ------------------------------------------------------------
  // Save a mask (PNG, same size as the photo; white = green canopy).
  // action: 'draft' or 'apply'. reason: MISSING, EXTRA or BOTH.
  // ------------------------------------------------------------
  Future<Map<String, dynamic>> saveEdit({
    required int siteId,
    required int shelfId,
    required int layerId,
    required int imageId,
    required Uint8List maskPng,
    required String reason,
    required String action,
    String? note,
    int? parentEditId,
  }) async {
    final token = await _getAccessToken();

    final request = http.MultipartRequest(
      'POST',
      Uri.parse('${_photo(siteId, shelfId, layerId, imageId)}/mask-edits'),
    );

    request.headers['Authorization'] = 'Bearer $token';
    request.fields['reason'] = reason;
    request.fields['action'] = action;

    if (note != null && note.trim().isNotEmpty) {
      request.fields['note'] = note.trim();
    }

    if (parentEditId != null) {
      request.fields['parent_edit_id'] = '$parentEditId';
    }

    request.files.add(
      http.MultipartFile.fromBytes('mask', maskPng, filename: 'mask.png'),
    );

    http.Response response;

    try {
      final streamed = await request.send().timeout(
        const Duration(seconds: 60),
      );
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw Exception('Saving the mask took too long. Please try again.');
    }

    if (response.statusCode != 200) {
      throw Exception(_errorMessage(response, 'Unable to save the mask.'));
    }

    return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
  }

  // Make a draft or an older edit the one in use.
  Future<Map<String, dynamic>> activateEdit({
    required int siteId,
    required int shelfId,
    required int layerId,
    required int imageId,
    required int editId,
  }) {
    return _post(
      Uri.parse(
        '${_photo(siteId, shelfId, layerId, imageId)}/mask-edits/$editId/activate',
      ),
      'Unable to use this edit.',
    );
  }

  // Go back to the automatic measurement (the edit is kept, inactive).
  Future<Map<String, dynamic>> revert({
    required int siteId,
    required int shelfId,
    required int layerId,
    required int imageId,
  }) {
    return _post(
      Uri.parse(
        '${_photo(siteId, shelfId, layerId, imageId)}/mask-edits/revert',
      ),
      'Unable to revert to the automatic mask.',
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'place.dart';

/// Set with --dart-define=API_BASE_URL=https://... for anything but local development.
const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:5176');

/// A failure with a message that can be shown to the user.
class ApiException implements Exception {
  ApiException(this.message, [this.status, this.code]);
  final String message;

  /// Set when the app has to react to a specific refusal.
  final String? code;
  final int? status;
  @override
  String toString() => message;
}

class Api {
  final _client = http.Client();
  String? token;

  /// Called when the server no longer accepts the token.
  void Function()? onSignedOut;

  Uri _uri(String path) => Uri.parse('$apiBaseUrl/api/mobile/$path');

  Map<String, String> get _auth => {if (token != null) 'Authorization': 'Bearer $token'};

  /// For pictures only signed-in people may see, such as report photos: the address and the headers to load it with.
  String url(String path) => _uri(path).toString();
  Map<String, String> get authHeaders => _auth;

  Future<dynamic> _send(http.BaseRequest request, {Duration timeout = const Duration(seconds: 20)}) async {
    request.headers.addAll(_auth);
    final http.Response res;
    try {
      res = await _client.send(request).then(http.Response.fromStream).timeout(timeout);
    } on TimeoutException {
      throw ApiException('The server is taking too long. Please try again.');
    } on SocketException {
      throw ApiException("Can't reach eLaundrySewa. Check your internet connection.");
    } on http.ClientException {
      throw ApiException("Can't reach eLaundrySewa. Check your internet connection.");
    }
    dynamic data;
    try {
      data = res.body.isEmpty ? null : jsonDecode(res.body);
    } on FormatException {
      data = null;
    }
    if (res.statusCode < 300) return data;
    if (res.statusCode == 401 && token != null) onSignedOut?.call();
    throw ApiException(_message(data), res.statusCode, data is Map ? data['code'] as String? : null);
  }

  static String _message(dynamic data) {
    if (data is Map) {
      if (data['message'] is String) return data['message'] as String;
      final errors = data['errors'];
      if (errors is Map && errors.isNotEmpty) return (errors.values.first as List).first.toString();
    }
    return 'Something went wrong. Please try again.';
  }

  /// [timeout] is shorter at start-up, where a phone that cannot reach the server should hear so quickly.
  Future<dynamic> get(String path, {Duration timeout = const Duration(seconds: 20)}) => _send(http.Request('GET', _uri(path)), timeout: timeout);
  Future<dynamic> delete(String path) => _send(http.Request('DELETE', _uri(path)));
  Future<dynamic> post(String path, [Object? body]) {
    final request = http.Request('POST', _uri(path));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return _send(request);
  }

  Future<Catalog> catalog(String shopId) async => Catalog.fromJson(await get('catalog?shop=$shopId'));

  Future<dynamic> upload(String path, String field, String file) async =>
      _send(http.MultipartRequest('POST', _uri(path))..files.add(await http.MultipartFile.fromPath(field, file)), timeout: const Duration(seconds: 60));

  Future<ScanResult> scan(String photoPath, {required String shopId, required String service}) async {
    final request = http.MultipartRequest('POST', _uri('scan'))
      ..fields['shop'] = shopId
      ..fields['service'] = service
      ..files.add(await http.MultipartFile.fromPath('photo', photoPath));
    return ScanResult.fromJson(await _send(request, timeout: const Duration(seconds: 130)));
  }

  /// Items and prices read from a photo of a laundry's price list. Nothing is saved.
  Future<dynamic> scanPrices(String photoPath, {required String service}) async {
    final request = http.MultipartRequest('POST', _uri('shop/items/scan'))
      ..fields['service'] = service
      ..files.add(await http.MultipartFile.fromPath('photo', photoPath));
    return _send(request, timeout: const Duration(seconds: 130));
  }

  Future<HomeFeed> home(Place? at) async => HomeFeed.fromJson(await get('home${at == null ? '' : '?${at.query}'}'));
  Future<Wallet> wallet() async => Wallet.fromJson(await get('wallet'));

  Future<List<Address>> addresses() async => [for (final a in await get('addresses')) Address.fromJson(a)];

  Future<Times> slots() async => Times.fromJson(await get('slots'));

  Future<List<Order>> orders() async => [for (final o in await get('orders')) Order.fromJson(o)];
  Future<Order> order(String id) async => Order.fromJson(await get('orders/$id'));
  Future<List<Order>> jobs(String view) async => [for (final o in await get('jobs?view=$view')) Order.fromJson(o)];
  Future<Order> job(String id) async => Order.fromJson(await get('jobs/$id'));
}

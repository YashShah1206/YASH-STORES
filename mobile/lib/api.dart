import 'package:dio/dio.dart';
import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/foundation.dart' show ChangeNotifier, kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'domain.dart';

final apiProvider = Provider<StoreApi>((ref) {
  final api = StoreApi();
  ref.onDispose(api.dispose);
  return api;
});

String errorText(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) {
      final message = data['message'];
      return message is List ? message.join('\n') : message.toString();
    }
    return 'Cannot reach the shop. Check the API and USB connection, then retry.';
  }
  return 'Could not complete this action. Please try again.';
}

class StoreApi extends ChangeNotifier {
  static const _url = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://127.0.0.1:3000/api/v1',
  );
  static const _key = 'shop_refresh_v1';
  final _storage = FlutterSecureStorage();
  final _http = Dio(
    BaseOptions(
      baseUrl: _url,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      followRedirects: false,
    ),
  );
  Member? user;
  String? _access;
  String? sessionId;
  Future<void>? _refreshing;

  StoreApi() {
    final url = Uri.parse(_url);
    if (url.scheme != 'https' &&
        !(kDebugMode && url.scheme == 'http' && ['127.0.0.1', '10.0.2.2'].contains(url.host))) {
      throw StateError('Configure an HTTPS API_URL for this build.');
    }
  }

  Future<void> _save(Json data) async {
    await _storage.write(key: _key, value: data['refreshToken'] as String);
    _access = data['accessToken'];
    sessionId = data['sessionId'];
    user = Member(data['user']);
    notifyListeners();
  }

  Future<void> login(String username, String password, String device) async {
    final response = await _http.post<Json>(
      '/auth/login',
      data: {'username': username.trim(), 'password': password, 'device': device.trim()},
    );
    await _save(response.data!);
  }

  Future<void> restore() async {
    final token = await _storage.read(key: _key);
    if (token != null) {
      try {
        await _refresh(token);
      } on DioException catch (e) {
        if (e.response?.statusCode != 401) rethrow;
      }
    }
  }

  Future<void> _refresh(String token) async {
    try {
      final response = await _http.post<Json>('/auth/refresh', data: {'refreshToken': token});
      await _save(response.data!);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) await _clear();
      rethrow;
    }
  }

  Future<void> _renew() async {
    final token = await _storage.read(key: _key);
    if (token == null) {
      await _clear();
      throw StateError('Session expired');
    }
    await _refresh(token);
  }

  Future<void> _clear() async {
    user = null;
    _access = null;
    sessionId = null;
    await _storage.delete(key: _key);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await _request('POST', '/auth/logout');
    } finally {
      await _clear();
    }
  }

  Future<void> updateEmail(String email) async {
    final data = await _request('PATCH', '/auth/email', body: {'email': email.trim()});
    user = Member(data as Json);
    notifyListeners();
  }

  Future<String> forgotPassword(String identifier) async {
    final res = await _http.post<Json>(
      '/auth/forgot-password',
      data: {'identifier': identifier.trim()},
    );
    return res.data?['message']?.toString() ?? 'OTP sent if the account has an email.';
  }

  Future<String> resetPassword(String identifier, String otp, String newPassword) async {
    final res = await _http.post<Json>(
      '/auth/reset-password',
      data: {
        'identifier': identifier.trim(),
        'otp': otp.trim(),
        'newPassword': newPassword,
      },
    );
    return res.data?['message']?.toString() ?? 'Password reset. Please sign in.';
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Json? body,
    Json? query,
    bool bytes = false,
  }) async {
    final before = _access;
    Future<Response<dynamic>> send() => _http.request<dynamic>(
      path,
      queryParameters: query,
      data: body,
      options: Options(
        method: method,
        responseType: bytes ? ResponseType.bytes : ResponseType.json,
        headers: {'Authorization': 'Bearer $_access'},
      ),
    );
    try {
      return (await send()).data;
    } on DioException catch (e) {
      if (e.response?.statusCode != 401 || user == null) rethrow;
      if (before == _access) {
        await (_refreshing ??= _renew().whenComplete(() => _refreshing = null));
      }
      return (await send()).data;
    }
  }

  Future<ProductPage> products(
    String search,
    String status,
    int offset, {
    String? categoryId,
    String stock = 'all',
  }) async => ProductPage(
    await _request(
      'GET',
      '/products',
      query: {
        'q': search.trim(),
        'status': status,
        'offset': offset,
        'limit': 30,
        'stock': stock,
        if (categoryId != null) 'categoryId': categoryId,
      },
    ),
  );
  Future<Product> product(String id) async => Product(await _request('GET', '/products/$id'));
  Future<Json> summary() async => await _request('GET', '/products/summary');
  Future<List<Json>> customers() async => rows(await _request('GET', '/customers'));
  Future<Json> addCustomer(Json body) async => await _request('POST', '/customers', body: body);
  Future<Json> editCustomer(String id, Json body) async =>
      await _request('PATCH', '/customers/$id', body: body);
  Future<Json> customerLedger(String id) async =>
      await _request('GET', '/customers/$id/ledger');
  Future<Json> collectCustomerPayment(String id, Json body) async =>
      await _request('POST', '/customers/$id/payments', body: body);
  Future<Json> preview(Json body) async => await _request('POST', '/invoices/preview', body: body);
  Future<List<Json>> invoices({
    String? customerId,
    bool outstanding = false,
    bool today = false,
    String? q,
  }) async => rows(
    await _request(
      'GET',
      '/invoices',
      query: {
        if (customerId != null) 'customerId': customerId,
        if (outstanding) 'outstanding': 'yes',
        if (today) 'period': 'today',
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      },
    ),
  );
  Future<Json> cancelInvoice(String id, String reason) async =>
      await _request('POST', '/invoices/$id/cancel', body: {'reason': reason});
  Future<Json> returnSale(String id, Json body) async =>
      await _request('POST', '/invoices/$id/returns', body: body);
  Future<Json> adjustStock(String productId, Json body) async =>
      await _request('POST', '/products/$productId/adjust', body: body);
  Future<Json> deleteProduct(String productId) async =>
      await _request('DELETE', '/products/$productId');

  Future<List<Json>> suppliers() async => rows(await _request('GET', '/suppliers'));
  Future<Json> addSupplier(Json body) async => await _request('POST', '/suppliers', body: body);
  Future<Json> editSupplier(String id, Json body) async =>
      await _request('PATCH', '/suppliers/$id', body: body);
  Future<Json> supplierLedger(String id) async =>
      await _request('GET', '/suppliers/$id/ledger');
  Future<Json> paySupplier(String id, Json body) async =>
      await _request('POST', '/suppliers/$id/payments', body: body);

  Future<List<Json>> purchases({String? supplierId}) async => rows(
    await _request('GET', '/purchases', query: {if (supplierId != null) 'supplierId': supplierId}),
  );
  Future<Json> purchase(String id) async => await _request('GET', '/purchases/$id');
  Future<Json> addPurchase(Json body) async => await _request('POST', '/purchases', body: body);
  Future<Json> returnPurchase(String id, Json body) async =>
      await _request('POST', '/purchases/$id/returns', body: body);

  Future<List<Json>> expenses({String? category}) async => rows(
    await _request('GET', '/expenses', query: {if (category != null) 'category': category}),
  );
  Future<Json> addExpense(Json body) async => await _request('POST', '/expenses', body: body);
  Future<Uint8List> expenseReceipt(String id) async =>
      await _request('GET', '/expenses/$id/receipt', bytes: true);
  Future<void> deleteExpense(String id) async {
    await _request('DELETE', '/expenses/$id');
  }

  Future<Json> dashboard({String period = 'today', String? from, String? to}) async => await _request(
    'GET',
    '/reports/dashboard',
    query: {'period': period, if (from != null) 'from': from, if (to != null) 'to': to},
  );
  Future<Json> report(String type, {String period = 'month', String? from, String? to}) async =>
      await _request(
        'GET',
        '/reports/$type',
        query: {'period': period, if (from != null) 'from': from, if (to != null) 'to': to},
      );
  Future<Uint8List> exportReport(String type, String format, {String period = 'month'}) async =>
      await _request(
        'GET',
        '/reports/$type/export',
        query: {'period': period, 'format': format},
        bytes: true,
      );
  Future<List<Json>> notifications() async => rows(await _request('GET', '/notifications'));
  Future<Json> notificationPrefs() async => await _request('GET', '/notifications/preferences');
  Future<Json> saveNotificationPrefs(Json body) async =>
      await _request('PATCH', '/notifications/preferences', body: body);
  Future<List<Json>> syncHistory() async => rows(await _request('GET', '/sync/history'));
  Future<Json> logSync(Json body) async => await _request('POST', '/sync/log', body: body);
  Future<Json> voiceParse(String text) async =>
      await _request('POST', '/smart/voice-parse', body: {'text': text});
  Future<Json> matchImage(String base64Image) async =>
      await _request('POST', '/smart/match-image', body: {'image': base64Image});

  Future<Json> outstandingDashboard() async =>
      await _request('GET', '/reports/outstanding-dashboard');
  Future<Uint8List> invoicePdf(String id) async =>
      await _request('GET', '/invoices/$id/pdf', bytes: true);
  Future<Uint8List> exportCustomerLedger(String id, String format) async =>
      await _request('GET', '/customers/$id/ledger/export', query: {'format': format}, bytes: true);
  Future<Json> businessSettings() async => await _request('GET', '/settings/business');
  Future<Json> saveBusinessSettings(Json body) async =>
      await _request('PATCH', '/settings/business', body: body);
  String get _pendingKey => 'pending_sale_${user!.id}';
  Future<Json?> pendingSale() async {
    final saved = await _storage.read(key: _pendingKey);
    return saved == null ? null : jsonDecode(saved) as Json;
  }

  Future<Json> postSale(Json body) async {
    final storageKey = _pendingKey;
    final old = await pendingSale();
    if (old != null && old['id'] != body['id'])
      throw StateError('Resolve the previous invoice first.');
    final payload = old ?? body;
    await _storage.write(key: storageKey, value: jsonEncode(payload));
    try {
      final invoice = await _request('POST', '/invoices', body: payload);
      await _storage.delete(key: storageKey);
      return invoice as Json;
    } on DioException catch (e) {
      if ([400, 403, 404, 409].contains(e.response?.statusCode))
        await _storage.delete(key: storageKey);
      rethrow;
    }
  }

  Future<Json> collect(String id, Json body) async =>
      await _request('POST', '/invoices/$id/payments', body: body);
  Future<List<Json>> movements(String id) async =>
      rows(await _request('GET', '/products/$id/movements'));
  Future<List<Json>> prices(String id) async => rows(await _request('GET', '/products/$id/prices'));
  Future<Json> quote(String id, Json body) async =>
      await _request('POST', '/products/$id/quote', body: body);
  Future<Uint8List> photo(String product, String id) async =>
      await _request('GET', '/products/$product/photos/$id', bytes: true);
  Future<List<Json>> sessions() async => rows(await _request('GET', '/auth/sessions'));
  Future<void> revoke(String id) async {
    await _request('DELETE', '/auth/sessions/$id');
  }

  Future<List<Json>> activity() async => rows(await _request('GET', '/users/activity'));
  Future<void> saveProduct(String? id, Json fields) async {
    await _request(
      id == null ? 'POST' : 'PUT',
      id == null ? '/products' : '/products/$id',
      body: fields,
    );
  }

  Future<List<Category>> categories() async =>
      (await _request('GET', '/categories') as List).cast<Json>().map(Category.new).toList();
  Future<void> saveCategory(Category? category, Json fields) async {
    await _request(
      category == null ? 'POST' : 'PATCH',
      category == null ? '/categories' : '/categories/${category.id}',
      body: fields,
    );
  }

  Future<List<Member>> users() async =>
      (await _request('GET', '/users') as List).cast<Json>().map(Member.new).toList();
  Future<void> saveUser(Member? member, Json fields) async {
    await _request(
      member == null ? 'POST' : 'PATCH',
      member == null ? '/users' : '/users/${member.id}',
      body: fields,
    );
  }

  @override
  void dispose() {
    _http.close();
    super.dispose();
  }
}

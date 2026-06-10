import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  // Base URL for Wesal API
  // NOTE: Replace this with the actual base URL provided by the backend.
  static const String baseUrl = 'https://wesal.runasp.net/api';

  static Future<Map<String, dynamic>> signInParent(
    String nationalId,
    String password,
  ) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/parent/sign-in'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'nationalId': nationalId, 'password': password}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        String? token;
        bool needsPasswordChange = false;

        if (data is Map<String, dynamic>) {
          token = data['token'];
          // Check explicit flags in the response body first
          needsPasswordChange =
              data['mustChangePassword'] == true ||
              data['isTemporaryPassword'] == true;
        } else if (data is String) {
          token = data;
        }

        // Decode the JWT to check the tmp_pwd claim (server puts it there)
        if (token != null && !needsPasswordChange) {
          try {
            final parts = token.split('.');
            if (parts.length == 3) {
              final payload = parts[1];
              final normalized = base64Url.normalize(payload);
              final decoded = json.decode(
                utf8.decode(base64Url.decode(normalized)),
              );
              // Server sets tmp_pwd = "True" when password must be changed
              if (decoded is Map) {
                needsPasswordChange =
                    decoded['tmp_pwd']?.toString().toLowerCase() == 'true';
              }
            }
          } catch (_) {}
        }

        if (token != null) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('jwt_token', token);
          await prefs.setString('national_id', nationalId);
          String role = 'parent';
          if (data is Map && data['role'] != null) {
            role = data['role'];
          }
          await prefs.setString('user_role', role);
        }

        return {
          'success': true,
          'data': data is Map ? data : {'token': data},
          'needsPasswordChange': needsPasswordChange,
        };
      } else {
        // Try to parse error message from problem+json
        String errorMessage = 'فشل تسجيل الدخول';
        bool needsPasswordChange = false;
        try {
          final errorData = jsonDecode(response.body);
          if (errorData['title'] == 'Users.PasswordChangeRequired' ||
              errorData['code'] == 'PasswordChangeRequired' ||
              errorData['mustChangePassword'] == true) {
            needsPasswordChange = true;
            errorMessage = 'يجب تغيير كلمة المرور المؤقتة';
          } else if (errorData['detail'] != null) {
            errorMessage = errorData['detail'];
          } else if (errorData['title'] != null) {
            errorMessage = errorData['title'];
          }
        } catch (_) {}

        return {
          'success': false,
          'message': errorMessage,
          'needsPasswordChange': needsPasswordChange,
        };
      }
    } catch (e) {
      // Log error internally or ignore
      return {'success': false, 'message': 'خطأ في الاتصال بالخادم: $e'};
    }
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
    await prefs.remove('national_id');
    await prefs.remove('user_role');
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  }

  static Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token != null;
  }

  static Future<String?> getNationalId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('national_id');
  }

  static Future<String> getUserRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('user_role') ?? 'father';
  }

  static Map<String, dynamic> _decodeToken(String token) {
    final parts = token.split('.');
    if (parts.length != 3) {
      throw Exception('Invalid token');
    }

    final payload = parts[1];
    var normalized = base64Url.normalize(payload);
    var resp = utf8.decode(base64Url.decode(normalized));
    final payloadMap = json.decode(resp);
    if (payloadMap is! Map<String, dynamic>) {
      throw Exception('Invalid payload');
    }

    return payloadMap;
  }

  static Future<String?> getUserName() async {
    try {
      final token = await getToken();
      if (token == null) return null;
      final decoded = _decodeToken(token);
      // Try standard JWT claims, common custom ones, and ASP.NET Core Identity claims
      return decoded['unique_name'] ??
          decoded['name'] ??
          decoded['http://schemas.xmlsoap.org/ws/2005/05/identity/claims/name'] ??
          decoded['sub'];
    } catch (e) {
      return null;
    }
  }
}

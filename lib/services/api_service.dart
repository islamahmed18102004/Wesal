import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'auth_service.dart';
import 'package:http_parser/http_parser.dart';

class ApiService {
  static const String baseUrl = 'https://wesal.runasp.net/api';

  static Future<Map<String, String>> _getHeaders() async {
    final token = await AuthService.getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  // ─────────────────────────────────────────────
  // DOCUMENTS
  // ─────────────────────────────────────────────

  /// POST /api/documents  (multipart/form-data)
  /// Response 201: uuid string
  static Future<Map<String, dynamic>> uploadDocument(File file) async {
    try {
      final token = await AuthService.getToken();
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/documents'),
      );

      if (token != null) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      final fileName = file.path.split('/').last.split('\\').last;
      final ext = fileName.split('.').last.toLowerCase();

      const contentTypeMap = {
        'pdf': 'application/pdf',
        'doc': 'application/msword',
        'docx':
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
      };

      final mimeType = contentTypeMap[ext] ?? 'application/octet-stream';
      final mimeParts = mimeType.split('/');

      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          file.path,
          filename: fileName,
          contentType: MediaType(mimeParts[0], mimeParts[1]),
        ),
      );

      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);

      debugPrint('UPLOAD_DOC_STATUS: ${response.statusCode}');
      debugPrint('UPLOAD_DOC_BODY: ${response.body}');

      // Swagger: 201 Created → uuid string
      if (response.statusCode == 201 || response.statusCode == 200) {
        final rawId = response.body.trim().replaceAll('"', '');
        return {'success': true, 'documentId': rawId};
      } else {
        return {
          'success': false,
          'message': 'فشل رفع الملف: ${response.statusCode}',
        };
      }
    } catch (e) {
      debugPrint('uploadDocument error: $e');
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/documents/{documentId}
  /// Response 200: DocumentResponse { id, fileName, fileSizeBytes, mimeType, downloadUrl, uploadedBy, uploadedAt }
  static Future<Map<String, dynamic>> getDocument(String documentId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/documents/$documentId'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب المستند: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/documents/{documentId} ثم تحميل الـ downloadUrl
  /// DocumentResponse يحتوي على حقل downloadUrl مباشرة
  static Future<Map<String, dynamic>> downloadDocumentBytes(
    String documentId,
  ) async {
    try {
      final headers = await _getHeaders();

      final response = await http.get(
        Uri.parse('$baseUrl/documents/$documentId'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        final docData = jsonDecode(response.body) as Map<String, dynamic>;
        // Swagger: DocumentResponse.downloadUrl
        final fileUrl = docData['downloadUrl']?.toString();

        if (fileUrl == null || fileUrl.isEmpty) {
          return {'success': false, 'message': 'لا يوجد رابط للملف'};
        }

        final token = await AuthService.getToken();
        final downloadHeaders = <String, String>{
          if (token != null) 'Authorization': 'Bearer $token',
        };

        final downloadResponse = await http.get(
          Uri.parse(fileUrl),
          headers: downloadHeaders,
        );

        if (downloadResponse.statusCode == 200) {
          return {
            'success': true,
            'bytes': downloadResponse.bodyBytes,
            'fileName': docData['fileName'] ?? 'document_$documentId.pdf',
          };
        } else {
          return {
            'success': false,
            'message': 'فشل تحميل الملف: ${downloadResponse.statusCode}',
          };
        }
      } else {
        return {
          'success': false,
          'message': 'فشل جلب بيانات المستند: ${response.statusCode}',
        };
      }
    } catch (e) {
      debugPrint('downloadDocumentBytes error: $e');
      return {'success': false, 'message': 'خطأ في تحميل الملف: $e'};
    }
  }

  /// DELETE /api/documents/{documentId}
  /// Swagger: Response 204 No Content
  static Future<Map<String, dynamic>> deleteDocument(String documentId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse('$baseUrl/documents/$documentId'),
        headers: headers,
      );

      // Swagger: 204 No Content on success
      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل حذف المستند: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // COMPLAINTS
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> createComplaint({
    required String familyId,
    String? type,
    String? description,
    String? filePath,
  }) async {
    try {
      final headers = await _getHeaders();
      String? documentId;

      final cleanFamilyId = familyId.trim().replaceAll('"', '');
      final uuidRegex = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      );
      if (!uuidRegex.hasMatch(cleanFamilyId)) {
        return {
          'success': false,
          'message': 'معرّف الأسرة غير صالح، يرجى تسجيل الخروج والدخول مجدداً.',
        };
      }

      if (filePath != null) {
        final uploadRes = await uploadDocument(File(filePath));
        if (uploadRes['success'] == true) {
          documentId = uploadRes['documentId']
              ?.toString()
              .replaceAll('"', '')
              .trim();
          if (documentId != null && !uuidRegex.hasMatch(documentId)) {
            documentId = null;
          }
        } else {
          return {'success': false, 'message': uploadRes['message']};
        }
      }

      const typeMap = {
        'AlimonyIssue': '0',
        'VisitDelay': '1',
        'harassment': '2',
      };
      final mappedType = type != null ? (typeMap[type] ?? type) : null;

      final body = <String, dynamic>{
        'familyId': cleanFamilyId,
        if (mappedType != null && mappedType.isNotEmpty) 'type': mappedType,
        if (description != null && description.isNotEmpty)
          'description': description,
        if (documentId != null && documentId.isNotEmpty)
          'documentId': documentId,
      };

      final response = await http.post(
        Uri.parse('$baseUrl/complaints'),
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return {
          'success': true,
          'data': response.body.isNotEmpty ? jsonDecode(response.body) : {},
        };
      } else {
        String errMsg = 'فشل إرسال الشكوى: ${response.statusCode}';
        try {
          if (response.body.isNotEmpty) {
            final errorData = jsonDecode(response.body);
            final title = errorData['title']?.toString() ?? '';
            final detail = errorData['detail']?.toString() ?? '';
            if (response.statusCode == 400 && errorData['errors'] != null) {
              final errorsMap = errorData['errors'] as Map<String, dynamic>;
              errMsg = errorsMap.values
                  .expand((e) => (e as List).map((i) => i.toString()))
                  .join('\n');
            } else if (title.contains('MaxCountExceeded') ||
                detail.toLowerCase().contains('monthly complaint limit')) {
              errMsg =
                  'لقد تجاوزت الحد الأقصى للشكاوى المسموح بها هذا الشهر (3 شكاوى).';
            } else if (detail.isNotEmpty) {
              errMsg = detail;
            } else if (errorData['message'] != null) {
              errMsg = errorData['message'];
            } else if (title.isNotEmpty) {
              errMsg = title;
            }
          }
        } catch (_) {}
        return {'success': false, 'message': errMsg};
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> updateComplaintStatus(
    String complaintId,
    String status,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse('$baseUrl/complaints/$complaintId/status'),
        headers: headers,
        body: jsonEncode({'status': status}),
      );

      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث حالة الشكوى: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> listComplaintsByFamily(
    String familyId, {
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/families/$familyId/complaints').replace(
        queryParameters: {
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب قائمة الشكاوى: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/court-staff/me/complaints
  static Future<Map<String, dynamic>> listCourtStaffComplaints({
    String? status,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/court-staff/me/complaints').replace(
        queryParameters: {
          if (status != null) 'Status': status,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب شكاوى المحكمة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // FAMILIES
  // ─────────────────────────────────────────────

  /// GET /api/families  — بيرجع list أو object حسب الـ backend
  static Future<Map<String, dynamic>> getFamilyData() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/families'),
        headers: headers,
      );

      debugPrint('FAMILIES_STATUS: ${response.statusCode}');
      debugPrint('FAMILIES_BODY: ${response.body}');

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب بيانات العائلة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/families/{familyId}
  /// Response 200: FamilyResponse
  static Future<Map<String, dynamic>> getFamily(String familyId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/families/$familyId'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب بيانات العائلة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// POST /api/families
  static Future<Map<String, dynamic>> enrollFamily(
    Map<String, dynamic> enrollData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/families'),
        headers: headers,
        body: jsonEncode(enrollData),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل تسجيل العائلة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// POST /api/families/{familyId}/children
  /// Response 201: uuid string
  static Future<Map<String, dynamic>> addChild(
    String familyId,
    Map<String, dynamic> childData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/families/$familyId/children'),
        headers: headers,
        body: jsonEncode(childData),
      );

      if (response.statusCode == 201) {
        return {'success': true, 'childId': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل إضافة الطفل: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// DELETE /api/families/{familyId}/children?childId={childId}
  /// Swagger: childId as query param
  static Future<Map<String, dynamic>> removeChild(
    String familyId,
    String childId,
  ) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse(
        '$baseUrl/families/$familyId/children',
      ).replace(queryParameters: {'childId': childId});
      final response = await http.delete(uri, headers: headers);

      if (response.statusCode == 200 || response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل حذف الطفل: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // PARENTS
  // ─────────────────────────────────────────────

  /// GET /api/parents/{parentId}
  /// Response 200: ParentResponse
  static Future<Map<String, dynamic>> getParent(String parentId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/parents/$parentId'),
        headers: headers,
      );
      debugPrint('GET_PARENT_STATUS: ${response.statusCode}');
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب بيانات ولي الأمر: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PUT /api/parents/{parentId}
  /// Response 200: OK
  static Future<Map<String, dynamic>> updateParentProfile(
    String parentId,
    Map<String, dynamic> profileData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/parents/$parentId'),
        headers: headers,
        body: jsonEncode(profileData),
      );

      if (response.statusCode == 200 || response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث البيانات: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // COURT CASES
  // ─────────────────────────────────────────────

  /// GET /api/families/{familyId}/court-cases
  static Future<Map<String, dynamic>> listCourtCasesByFamily(
    String familyId, {
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/families/$familyId/court-cases').replace(
        queryParameters: {
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);

      debugPrint('COURT_CASES_STATUS: ${response.statusCode}');
      debugPrint('COURT_CASES_BODY: ${response.body}');

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب القضايا: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/court-cases/{courtCaseId}/alimony
  /// Response 200: AlimonyResponse { id, courtId, courtCaseId, payerId, recipientId, familyId, amount, frequency, startDate, endDate }
  /// Response 404: لا يوجد نفقة مسجلة — حالة صحيحة وليست خطأ
  static Future<Map<String, dynamic>> getAlimonyDetails(
    String courtCaseId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/court-cases/$courtCaseId/alimony'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else if (response.statusCode == 404) {
        // لا توجد نفقة مسجلة بعد — ليست خطأ
        return {'success': true, 'data': null};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب تفاصيل النفقة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/court-cases/{courtCaseId}/custodies
  static Future<Map<String, dynamic>> getCustodyByCourtCase(
    String courtCaseId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/court-cases/$courtCaseId/custodies'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب بيانات الحضانة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/court-cases/{courtCaseId}/visitation-schedules
  static Future<Map<String, dynamic>> getVisitationSchedule(
    String courtCaseId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/court-cases/$courtCaseId/visitation-schedules'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب جدول الزيارات: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // COURTS
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> getCourtById(String courtId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/courts/$courtId'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب بيانات المحكمة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // VISITATIONS
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> listVisitations({
    String? status,
    String? date,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/visitations').replace(
        queryParameters: {
          if (status != null) 'Status': status,
          if (date != null) 'Date': date,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب قائمة الزيارات: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> getVisitation(String visitationId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/visitations/$visitationId'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب تفاصيل الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PATCH /api/visit-sessions/{visitationId}?visitationId={visitationId}
  static Future<Map<String, dynamic>> setCompanionForVisitation(
    String visitationId,
    String companionNationalId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse(
          '$baseUrl/visit-sessions/$visitationId?visitationId=$visitationId',
        ),
        headers: headers,
        body: jsonEncode({'companionNationalId': companionNationalId}),
      );

      if (response.statusCode == 200 ||
          response.statusCode == 201 ||
          response.statusCode == 204) {
        return {'success': true};
      } else {
        String errMsg = 'فشل تعيين المرافق: ${response.statusCode}';
        try {
          final errData = jsonDecode(response.body);
          errMsg = errData['detail'] ?? errData['message'] ?? errMsg;
        } catch (_) {}
        return {'success': false, 'message': errMsg};
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PATCH /api/visitations/{visitationId}/check-in
  static Future<Map<String, dynamic>> checkInVisitation(
    String visitationId, {
    String? nationalId,
  }) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse('$baseUrl/visitations/$visitationId/check-in'),
        headers: headers,
        body: nationalId != null
            ? jsonEncode({'nationalId': nationalId})
            : jsonEncode({}),
      );

      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تسجيل الحضور: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PATCH /api/visitations/{visitationId}/check-out
  static Future<Map<String, dynamic>> completeVisitation(
    String visitationId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse('$baseUrl/visitations/$visitationId/check-out'),
        headers: headers,
        body: jsonEncode({}),
      );

      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل إنهاء الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // VISITATION LOCATIONS
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> listVisitationLocations({
    String? name,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/visitation-locations').replace(
        queryParameters: {
          if (name != null) 'Name': name,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب مواقع الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> getVisitationLocation(
    String locationId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/visitation-locations/$locationId'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب بيانات مكان الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // CUSTODY REQUESTS
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> listCustodyRequests({
    String? familyId,
    String? status,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/custody-requests').replace(
        queryParameters: {
          if (familyId != null) 'FamilyId': familyId,
          if (status != null) 'Status': status,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);

      debugPrint('[listCustodyRequests] status=${response.statusCode}');

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب طلبات المكوث: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> createCustodyRequest(
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final body = {
        'startDate': requestData['startDate'],
        'endDate': requestData['endDate'],
        'reason': requestData['reason'] ?? '',
      };

      debugPrint('[CustodyRequest] Body: ${jsonEncode(body)}');

      final response = await http.post(
        Uri.parse('$baseUrl/custody-requests'),
        headers: headers,
        body: jsonEncode(body),
      );

      debugPrint('[CustodyRequest] Status: ${response.statusCode}');

      if (response.statusCode == 201 || response.statusCode == 200) {
        String reqId = '';
        try {
          reqId = jsonDecode(response.body).toString();
        } catch (_) {
          reqId = response.body.replaceAll('"', '');
        }
        return {'success': true, 'requestId': reqId};
      } else {
        String errMsg = 'فشل إنشاء الطلب: ${response.statusCode}';
        try {
          final errorData = jsonDecode(response.body);
          if (errorData['errors'] != null) {
            final errs = errorData['errors'] as Map;
            errMsg = errs.entries
                .map((e) => '${e.key}: ${(e.value as List).join(', ')}')
                .join('\n');
          } else {
            errMsg =
                errorData['detail'] ??
                errorData['message'] ??
                errorData['title'] ??
                errMsg;
          }
        } catch (_) {}
        return {'success': false, 'message': errMsg};
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PATCH /api/custody-requests/{requestId}/respond
  static Future<Map<String, dynamic>> respondToCustodyRequest(
    String requestId,
    bool isAccepted, {
    String? reasonNote,
  }) async {
    try {
      final headers = await _getHeaders();
      final body = <String, dynamic>{'isAccepted': isAccepted};
      if (reasonNote != null && reasonNote.isNotEmpty) {
        body['reasonNote'] = reasonNote;
      }

      final response = await http.patch(
        Uri.parse('$baseUrl/custody-requests/$requestId/respond'),
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 204 || response.statusCode == 200) {
        return {'success': true};
      } else {
        String errMsg = 'فشل الرد على الطلب: ${response.statusCode}';
        try {
          if (response.body.isNotEmpty) {
            final errData = jsonDecode(response.body);
            errMsg =
                errData['detail'] ??
                errData['message'] ??
                errData['title'] ??
                errMsg;
          }
        } catch (_) {}
        return {'success': false, 'message': errMsg};
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// Legacy alias
  static Future<Map<String, dynamic>> processCustodyRequest(
    String requestId,
    bool isApproved,
    String? decisionNote,
  ) => respondToCustodyRequest(requestId, isApproved, reasonNote: decisionNote);

  // ─────────────────────────────────────────────
  // ALIMONY SCHEDULES (New API)
  // ─────────────────────────────────────────────

  /// GET /api/court-cases/{courtCaseId}/alimony-schedule
  /// Response 200: AlimonyScheduleResponse { id, amount, frequency, startDate, ... }
  /// Response 404: لا يوجد جدول نفقة — حالة صحيحة
  static Future<Map<String, dynamic>> getAlimonyScheduleByCourtCase(
    String courtCaseId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/court-cases/$courtCaseId/alimonySchedule-schedule'),
        headers: headers,
      );

      debugPrint('ALIMONY_SCHEDULE_STATUS: ${response.statusCode}');
      debugPrint('ALIMONY_SCHEDULE_BODY: ${response.body}');

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else if (response.statusCode == 404) {
        return {'success': true, 'data': null};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب جدول النفقة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/alimony-schedules/{alimonyScheduleId}/alimony-dues
  /// Response 200: PagedResponse<AlimonyDueResponse>
  /// AlimonyDueResponse: { id, alimonyScheduleId, amount, dueDate, status, paidAt, billingMonth }
  static Future<Map<String, dynamic>> listAlimonyDues(
    String alimonyScheduleId, {
    int pageNumber = 1,
    int pageSize = 100,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri =
          Uri.parse(
            '$baseUrl/alimonySchedule-schedules/$alimonyScheduleId/alimonySchedule-dues',
          ).replace(
            queryParameters: {
              'alimonyId': alimonyScheduleId,
              'PageNumber': pageNumber.toString(),
              'PageSize': pageSize.toString(),
            },
          );
      final response = await http.get(uri, headers: headers);

      debugPrint('ALIMONY_DUES_STATUS: ${response.statusCode}');
      debugPrint('ALIMONY_DUES_BODY: ${response.body}');

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else if (response.statusCode == 404) {
        return {
          'success': true,
          'data': {'items': [], 'totalCount': 0},
        };
      } else {
        return {
          'success': false,
          'message': 'فشل جلب الدفعات المستحقة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // ALIMONIES (Legacy — kept for backward compat)
  // ─────────────────────────────────────────────

  /// GET /api/alimonies/{alimonyId}/payments-due  (legacy endpoint)
  static Future<Map<String, dynamic>> listPaymentsDue(
    String alimonyId, {
    int pageNumber = 1,
    int pageSize = 100,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/alimonies/$alimonyId/payments-due')
          .replace(
            queryParameters: {
              'PageNumber': pageNumber.toString(),
              'PageSize': pageSize.toString(),
            },
          );
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else if (response.statusCode == 404) {
        return {
          'success': true,
          'data': {'items': [], 'totalCount': 0},
        };
      } else {
        return {
          'success': false,
          'message': 'فشل جلب الدفعات المستحقة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // PAYMENTS
  // ─────────────────────────────────────────────

  /// POST /api/alimony-dues/{alimonyDueId}/payments
  /// Summary: InitiateAlimonyDue
  /// Response 200: PaymentIntentResponse { clientSecret: string }
  /// ✅ الـ endpoint الجديد الصح — يرجع clientSecret مباشرة
  static Future<Map<String, dynamic>> initiatePayment(
    String alimonyDueId,
  ) async {
    try {
      final headers = await _getHeaders();

      debugPrint(
        'INITIATE_PAYMENT_URL: $baseUrl/alimonySchedule-dues/$alimonyDueId/payments',
      );

      final response = await http.post(
        Uri.parse('$baseUrl/alimonySchedule-dues/$alimonyDueId/payments'),
        headers: headers,
      );

      debugPrint('INITIATE_PAYMENT_STATUS: ${response.statusCode}');
      debugPrint('INITIATE_PAYMENT_BODY: ${response.body}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        // Swagger: PaymentIntentResponse = { clientSecret }
        final clientSecret = data['clientSecret']?.toString();

        if (clientSecret == null || clientSecret.trim().isEmpty) {
          return {
            'success': false,
            'message': 'لم يتم استلام clientSecret من السيرفر.',
          };
        }

        return {'success': true, 'data': data};
      } else {
        String errMsg = 'فشل بدء عملية الدفع (${response.statusCode})';
        try {
          if (response.body.isNotEmpty) {
            final errorData = jsonDecode(response.body);
            final detail = errorData['detail']?.toString() ?? '';
            final title = errorData['title']?.toString() ?? '';
            if (response.statusCode == 403) {
              errMsg = detail.isNotEmpty
                  ? detail
                  : 'غير مصرح لك بالدفع. تأكد من إعداد حساب Stripe الخاص بك.';
            } else if (response.statusCode == 400) {
              errMsg = detail.isNotEmpty
                  ? detail
                  : (title.isNotEmpty ? title : 'بيانات الطلب غير صحيحة.');
            } else if (response.statusCode == 404) {
              errMsg = 'لم يتم العثور على الدفعة المطلوبة.';
            } else if (detail.isNotEmpty) {
              errMsg = detail;
            } else if (title.isNotEmpty) {
              errMsg = title;
            }
          }
        } catch (_) {}
        debugPrint('INITIATE_PAYMENT_ERROR: $errMsg');
        return {'success': false, 'message': errMsg};
      }
    } catch (e) {
      debugPrint('initiatePayment error: $e');
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/payments-due/{paymentDueId}/payments
  /// Response 200: PagedResponse<PaymentResponse>
  static Future<Map<String, dynamic>> listPaymentsByPaymentDue(
    String paymentDueId, {
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/payments-due/$paymentDueId/payments')
          .replace(
            queryParameters: {
              'PageNumber': pageNumber.toString(),
              'PageSize': pageSize.toString(),
            },
          );
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب قائمة المدفوعات: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// POST /api/payments/onboarding-session
  /// Response 200: SessionResponse { url }
  static Future<Map<String, dynamic>> createOnboardingSession({
    required String refreshUrl,
    required String returnUrl,
  }) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/payments/onboarding-session'),
        headers: headers,
        body: jsonEncode({'refreshUrl': refreshUrl, 'returnUrl': returnUrl}),
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل إنشاء جلسة التسجيل: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// POST /api/alimony-dues/{alimonyDueId}/withdraw
  /// Swagger: WithdrawPayment — Response 200: OK
  static Future<Map<String, dynamic>> withdrawPayment(
    String alimonyDueId,
    String withdrawalMethod,
  ) async {
    try {
      final headers = await _getHeaders();

      debugPrint(
        'WITHDRAW_URL: $baseUrl/alimonySchedule-dues/$alimonyDueId/withdraw',
      );

      final response = await http.post(
        Uri.parse('$baseUrl/alimonySchedule-dues/$alimonyDueId/withdraw'),
        headers: headers,
        body: jsonEncode({'withdrawalMethod': withdrawalMethod}),
      );

      debugPrint('WITHDRAW_STATUS: ${response.statusCode}');
      debugPrint('WITHDRAW_BODY: ${response.body}');

      if (response.statusCode == 200) {
        return {
          'success': true,
          'data': response.body.isNotEmpty ? jsonDecode(response.body) : {},
        };
      } else {
        String errMsg = 'فشل عملية السحب: ${response.statusCode}';
        try {
          if (response.body.isNotEmpty) {
            final errorData = jsonDecode(response.body);
            errMsg =
                errorData['detail'] ??
                errorData['message'] ??
                errorData['title'] ??
                errMsg;
          }
        } catch (_) {}
        return {'success': false, 'message': errMsg};
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // NOTIFICATIONS
  // ─────────────────────────────────────────────

  /// GET /api/notifications/unread-count
  static Future<Map<String, dynamic>> getUnreadNotificationsCount() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/notifications/unread-count'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'count': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'count': 0,
          'message': 'فشل جلب عدد الإشعارات: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'count': 0, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/notifications/me
  static Future<Map<String, dynamic>> listNotifications({
    bool unreadOnly = false,
    int pageNumber = 1,
    int pageSize = 50,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/notifications/me').replace(
        queryParameters: {
          'UnreadOnly': unreadOnly.toString(),
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب الإشعارات: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PATCH /api/notifications/{notificationId}/read
  static Future<Map<String, dynamic>> markNotificationAsRead(
    String notificationId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse('$baseUrl/notifications/$notificationId/read'),
        headers: headers,
      );

      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث حالة الإشعار: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// POST /api/notifications/devices
  static Future<Map<String, dynamic>> registerDevice(
    String deviceToken,
    String platform,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/notifications/devices'),
        headers: headers,
        body: jsonEncode({'deviceToken': deviceToken, 'platform': platform}),
      );

      if (response.statusCode == 201) {
        return {'success': true, 'deviceId': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل تسجيل الجهاز: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// DELETE /api/user-devices/{deviceToken}
  static Future<Map<String, dynamic>> unregisterDevice(
    String deviceToken,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse('$baseUrl/user-devices/$deviceToken'),
        headers: headers,
      );

      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل إلغاء تسجيل الجهاز: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // OBLIGATION ALERTS
  // ─────────────────────────────────────────────

  /// GET /api/court-staffs/me/obligation-alerts
  static Future<Map<String, dynamic>> listObligationAlerts({
    String? status,
    String? type,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/court-staffs/me/obligation-alerts')
          .replace(
            queryParameters: {
              if (status != null) 'Status': status,
              if (type != null) 'ViolationType': type,
              'PageNumber': pageNumber.toString(),
              'PageSize': pageSize.toString(),
            },
          );
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب التنبيهات: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // SCHOOLS
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> listSchools({
    String? name,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/schools').replace(
        queryParameters: {
          if (name != null) 'Name': name,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب قائمة المدارس: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> getSchoolById(String schoolId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/schools/$schoolId'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب بيانات المدرسة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> getSchoolProfile() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/schools/me'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب بيانات المدرسة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // SCHOOL REPORTS
  // ─────────────────────────────────────────────

  /// GET /api/school-reports/{childId}
  static Future<Map<String, dynamic>> listSchoolReportsByChild(
    String childId, {
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/school-reports/$childId').replace(
        queryParameters: {
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else if (response.statusCode == 403 || response.statusCode == 404) {
        return {
          'success': true,
          'data': {'items': [], 'totalCount': 0},
        };
      } else {
        return {
          'success': false,
          'message': 'فشل جلب تقارير الطفل: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// POST /api/school-reports
  static Future<Map<String, dynamic>> uploadSchoolReport({
    required String childId,
    required String documentId,
    String? reportType,
  }) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/school-reports'),
        headers: headers,
        body: jsonEncode({
          'childId': childId,
          'documentId': documentId,
          if (reportType != null) 'reportType': reportType,
        }),
      );

      if (response.statusCode == 201) {
        return {'success': true, 'reportId': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل رفع التقرير: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // USERS
  // ─────────────────────────────────────────────

  /// PATCH /api/users/change-password
  static Future<Map<String, dynamic>> changePassword(
    String oldPassword,
    String newPassword, {
    String? nationalId,
  }) async {
    try {
      final headers = await _getHeaders();
      final bodyData = <String, dynamic>{
        'oldPassword': oldPassword,
        'newPassword': newPassword,
        if (nationalId != null) 'nationalId': nationalId,
      };

      final response = await http.patch(
        Uri.parse('$baseUrl/users/change-password'),
        headers: headers,
        body: jsonEncode(bodyData),
      );

      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        String errMsg = 'فشل تغيير كلمة المرور: ${response.statusCode}';
        try {
          if (response.body.isNotEmpty) {
            final errorData = jsonDecode(response.body);
            errMsg =
                errorData['detail'] ??
                errorData['message'] ??
                errorData['title'] ??
                errMsg;
          }
        } catch (_) {}
        return {'success': false, 'message': errMsg};
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // VIOLATION ALERTS
  // ─────────────────────────────────────────────

  /// GET /api/court-staff/me/violation-alerts
  static Future<Map<String, dynamic>> listViolationAlerts({
    String? status,
    String? violationType,
    int pageNumber = 1,
    int pageSize = 5,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/court-staff/me/violation-alerts').replace(
        queryParameters: {
          if (status != null) 'Status': status,
          if (violationType != null) 'ViolationType': violationType,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب تنبيهات المخالفات: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PATCH /api/violation-alerts/{alertId}/status
  static Future<Map<String, dynamic>> updateViolationAlertStatus(
    String alertId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse('$baseUrl/violation-alerts/$alertId/status'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث حالة المخالفة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // VISIT CENTERS
  // ─────────────────────────────────────────────

  /// POST /api/visit-centers
  static Future<Map<String, dynamic>> createVisitCenter(
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/visit-centers'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 201) {
        return {'success': true, 'id': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل إضافة مركز الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/visit-centers
  static Future<Map<String, dynamic>> listVisitCenters({
    String? name,
    int pageNumber = 1,
    int pageSize = 5,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/visit-centers').replace(
        queryParameters: {
          if (name != null) 'Name': name,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب مراكز الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// DELETE /api/visit-centers/{visitCenterId}
  static Future<Map<String, dynamic>> deleteVisitCenter(
    String visitCenterId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse(
          '$baseUrl/visit-centers/$visitCenterId',
        ).replace(queryParameters: {'locationId': visitCenterId}),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل حذف مركز الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/visit-centers/{visitCenterId}
  static Future<Map<String, dynamic>> getVisitCenter(
    String visitCenterId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse(
          '$baseUrl/visit-centers/$visitCenterId',
        ).replace(queryParameters: {'locationId': visitCenterId}),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب مركز الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PUT /api/visit-centers/{visitCenterId}
  static Future<Map<String, dynamic>> updateVisitCenter(
    String visitCenterId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse(
          '$baseUrl/visit-centers/$visitCenterId',
        ).replace(queryParameters: {'locationId': visitCenterId}),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث مركز الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // VISIT CENTER STAFF
  // ─────────────────────────────────────────────

  /// GET /api/courts/me/center-staffs
  static Future<Map<String, dynamic>> listVisitCenterStaffMembers({
    int pageNumber = 1,
    int pageSize = 5,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/courts/me/center-staffs').replace(
        queryParameters: {
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب الموظفين: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PUT /api/visit-center-staff/{staffId}
  static Future<Map<String, dynamic>> updateVisitCenterStaffMember(
    String staffId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/visit-center-staff/$staffId'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث الموظف: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // VISIT SCHEDULES
  // ─────────────────────────────────────────────

  /// POST /api/visit-schedules
  static Future<Map<String, dynamic>> createVisitSchedule(
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/visit-schedules'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 201) {
        return {'success': true, 'id': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل إنشاء جدول الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// DELETE /api/visit-schedules/{scheduleId}
  static Future<Map<String, dynamic>> deleteVisitSchedule(
    String scheduleId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse('$baseUrl/visit-schedules/$scheduleId'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل حذف الجدول: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PUT /api/visit-schedules/{scheduleId}
  static Future<Map<String, dynamic>> updateVisitSchedule(
    String scheduleId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/visit-schedules/$scheduleId'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث الجدول: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// GET /api/court-cases/{courtCaseId}/visit-schedules
  static Future<Map<String, dynamic>> getVisitScheduleByCourtCase(
    String courtCaseId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/court-cases/$courtCaseId/visit-schedules'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب الجدول: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // VISIT SESSIONS
  // ─────────────────────────────────────────────

  /// GET /api/visit-sessions
  static Future<Map<String, dynamic>> listVisitSessions({
    String? familyId,
    String? nationalId,
    String? status,
    String? date,
    int pageNumber = 1,
    int pageSize = 5,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/visit-sessions').replace(
        queryParameters: {
          if (familyId != null) 'FamilyId': familyId,
          if (nationalId != null) 'NationalId': nationalId,
          if (status != null) 'Status': status,
          if (date != null) 'Date': date,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب الزيارات: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PATCH /api/visit-sessions/{visitSessionId}/check-in
  static Future<Map<String, dynamic>> checkInVisitSession(
    String visitSessionId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse('$baseUrl/visit-sessions/$visitSessionId/check-in'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تسجيل الحضور: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PATCH /api/visit-sessions/{visitSessionId}/check-out
  static Future<Map<String, dynamic>> checkOutVisitSession(
    String visitSessionId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse('$baseUrl/visit-sessions/$visitSessionId/check-out'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل إنهاء الزيارة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  /// PATCH /api/visit-sessions/{visitSessionId}
  static Future<Map<String, dynamic>> setCompanionForVisitSession(
    String visitSessionId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse('$baseUrl/visit-sessions/$visitSessionId'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        return {'success': true};
      } else {
        String errMsg = 'فشل تعيين المرافق: ${response.statusCode}';
        try {
          final errData = jsonDecode(response.body);
          errMsg = errData['detail'] ?? errData['message'] ?? errMsg;
        } catch (_) {}
        return {'success': false, 'message': errMsg};
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // ALIMONY SCHEDULES (Management)
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> createAlimonySchedule(
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/alimony-schedules'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 201) {
        return {'success': true, 'id': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل إنشاء جدول النفقة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> updateAlimonySchedule(
    String scheduleId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/alimony-schedules/$scheduleId'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث جدول النفقة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> deleteAlimonySchedule(
    String scheduleId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse('$baseUrl/alimony-schedules/$scheduleId'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل حذف جدول النفقة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // COURT CASES (Management)
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> closeCourtCase(
    String courtCaseId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.patch(
        Uri.parse('$baseUrl/court-cases/$courtCaseId/close'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل إغلاق القضية: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> escalateToCourtCase(
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/court-cases'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 200) {
        return {'success': true, 'id': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل تصعيد القضية: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> listCourtCasesByStaff({
    String? caseNumber,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/court-staff/me/court-cases').replace(
        queryParameters: {
          if (caseNumber != null) 'CaseNumber': caseNumber,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب قضايا الموظف: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // COURTS (Management)
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> listCourts({
    String? name,
    String? governorate,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/courts').replace(
        queryParameters: {
          if (name != null) 'Name': name,
          if (governorate != null) 'Governorate': governorate,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب المحاكم: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> deleteCourt(String courtId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse('$baseUrl/courts/$courtId'),
        headers: headers,
      );
      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل حذف المحكمة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> updateCourt(
    String courtId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/courts/$courtId'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث المحكمة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // COURT STAFF MEMBERS
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> getStaffPerformanceReport(
    String staffId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/court-staff/$staffId/report'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب تقرير الموظف: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> getMyStaffPerformanceReport() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/court-staff/me/report'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب تقرير الموظف: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> listStaffReports({
    String? role,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/courts/me/staff-reports').replace(
        queryParameters: {
          if (role != null) 'Role': role,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب تقارير الموظفين: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> getCourtStaffMemberProfile() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/court-staff/me'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب ملف الموظف: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> listCourtStaffMembers({
    String? role,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/courts/me/staffs').replace(
        queryParameters: {
          if (role != null) 'Role': role,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب موظفي المحكمة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> updateCourtStaffMember(
    String staffId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/court-staff/$staffId'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 204) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث بيانات الموظف: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // CUSTODIES (Management)
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> createCustody(
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/custodies'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 201) {
        return {'success': true, 'id': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل إضافة حضانة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> updateCustody(
    String custodyId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.put(
        Uri.parse('$baseUrl/custodies/$custodyId'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل تحديث حضانة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> deleteCustody(String custodyId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse('$baseUrl/custodies/$custodyId'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return {'success': true};
      } else {
        return {
          'success': false,
          'message': 'فشل حذف حضانة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // HOSTING REQUESTS
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> createHostingRequest(
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/hosting-requests'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return {'success': true, 'id': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل إنشاء طلب استضافة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> listHostingRequests({
    String? familyId,
    String? status,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/hosting-requests').replace(
        queryParameters: {
          if (familyId != null) 'FamilyId': familyId,
          if (status != null) 'Status': status,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب طلبات الاستضافة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> respondToHostingRequest(
    String requestId,
    Map<String, dynamic> requestData,
  ) async {
    try {
      final headers = await _getHeaders();
      debugPrint(
        '[respondToHostingRequest] requestId=$requestId body=${jsonEncode(requestData)}',
      );
      final response = await http.patch(
        Uri.parse('$baseUrl/hosting-requests/$requestId/respond'),
        headers: headers,
        body: jsonEncode(requestData),
      );
      debugPrint(
        '[respondToHostingRequest] status=${response.statusCode} body=${response.body}',
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        return {'success': true};
      } else {
        String errMsg = 'فشل الرد على طلب الاستضافة: ${response.statusCode}';
        try {
          if (response.body.isNotEmpty) {
            final errData = jsonDecode(response.body);
            errMsg =
                errData['detail'] ??
                errData['message'] ??
                errData['title'] ??
                errMsg;
          }
        } catch (_) {}
        return {'success': false, 'message': errMsg};
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  // ─────────────────────────────────────────────
  // CHILDREN
  // ─────────────────────────────────────────────

  static Future<Map<String, dynamic>> listChildrenByFamily(
    String familyId,
  ) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/families/$familyId/children'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب بيانات الأطفال: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }

  static Future<Map<String, dynamic>> listChildrenBySchool({
    String? name,
    int pageNumber = 1,
    int pageSize = 10,
  }) async {
    try {
      final headers = await _getHeaders();
      final uri = Uri.parse('$baseUrl/schools/me/children').replace(
        queryParameters: {
          if (name != null) 'Name': name,
          'PageNumber': pageNumber.toString(),
          'PageSize': pageSize.toString(),
        },
      );
      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'message': 'فشل جلب أطفال المدرسة: ${response.statusCode}',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'خطأ في الاتصال: $e'};
    }
  }
}

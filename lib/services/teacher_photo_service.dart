
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

class TeacherPhotoService {
  static final SupabaseClient _supabase = Supabase.instance.client;

  static const String bucket = 'teacher-photos';

  static const String departmentId =
      'e2678dba-2621-4b67-913a-61fdc12d54f1';

  static const String newTeacherCode = 'DK';
  static const String newTeacherName = 'Debasis Kar';

  // --------------------------------------------------
  // GET TEACHERS FOR LOGIN SCREEN
  // --------------------------------------------------

  static Future<List<Map<String, dynamic>>> getTeachers() async {
    final response = await _supabase.rpc('get_teacher_photo_list');

    return List<Map<String, dynamic>>.from(response);
  }

  // --------------------------------------------------
  // CHECK ADMIN ACCESS
  // --------------------------------------------------

  static Future<bool> isAdmin() async {
    final user = _supabase.auth.currentUser;

    if (user == null) {
      debugPrint('ADMIN CHECK: No logged-in user.');
      return false;
    }

    try {
      final response = await _supabase
          .from('department_members')
          .select('role, department_id')
          .eq('user_id', user.id)
          .eq('department_id', departmentId)
          .maybeSingle();

      if (response == null) {
        debugPrint('ADMIN CHECK: No matching membership found.');
        return false;
      }

      final role = response['role']?.toString().trim().toLowerCase();

      final actualDepartment =
          response['department_id']?.toString().trim();

      debugPrint('ADMIN CHECK: Role = $role');
      debugPrint(
        'ADMIN CHECK: Department matches = '
        '${actualDepartment == departmentId}',
      );

      return role == 'admin' &&
          actualDepartment == departmentId;
    } catch (e) {
      debugPrint('ADMIN CHECK ERROR: $e');
      return false;
    }
  }

  // --------------------------------------------------
  // CREATE DEBASIS KAR PROFILE IF IT DOES NOT EXIST
  // --------------------------------------------------

  static Future<void> ensureDebasisKarProfile() async {
    final existing = await _supabase
        .from('teacher_profiles')
        .select('id')
        .eq('department_id', departmentId)
        .eq('teacher_code', newTeacherCode)
        .maybeSingle();

    if (existing != null) {
      debugPrint('DK profile already exists.');
      return;
    }

    await _supabase.from('teacher_profiles').insert({
      'department_id': departmentId,
      'teacher_code': newTeacherCode,
      'display_name': newTeacherName,
      'photo_url': null,
    });

    debugPrint('DK profile created successfully.');
  }

  // --------------------------------------------------
  // GET ALL TEACHER PROFILES FOR ADMIN
  // --------------------------------------------------

  static Future<List<Map<String, dynamic>>>
      getTeacherProfilesForAdmin() async {
    final admin = await isAdmin();

    if (!admin) {
      throw Exception('Administrator access required.');
    }

    // Ensure DK profile exists.
    await ensureDebasisKarProfile();

    final response = await _supabase
        .from('teacher_profiles')
        .select('id, teacher_code, display_name, photo_url')
        .eq('department_id', departmentId)
        .order('teacher_code');

    return List<Map<String, dynamic>>.from(response);
  }

  // --------------------------------------------------
  // UPLOAD OR CHANGE TEACHER PHOTO
  // --------------------------------------------------

  static Future<String> uploadPhoto({
    required String teacherProfileId,
    required XFile image,
  }) async {
    final admin = await isAdmin();

    if (!admin) {
      throw Exception(
        'Only administrators can upload photos.',
      );
    }

    final bytes = await image.readAsBytes();

    final extension = image.name.split('.').last.toLowerCase();

    if (!['jpg', 'jpeg', 'png', 'webp'].contains(extension)) {
      throw Exception(
        'Please select a JPG, PNG or WEBP image.',
      );
    }

    final contentType = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };

    final filePath =
        '$teacherProfileId/${DateTime.now().millisecondsSinceEpoch}.$extension';

    await _supabase.storage.from(bucket).uploadBinary(
      filePath,
      bytes,
      fileOptions: FileOptions(
        contentType: contentType,
        upsert: false,
      ),
    );

    final photoUrl =
        _supabase.storage.from(bucket).getPublicUrl(filePath);

    await _supabase
        .from('teacher_profiles')
        .update({'photo_url': photoUrl})
        .eq('id', teacherProfileId)
        .eq('department_id', departmentId);

    return photoUrl;
  }

  // --------------------------------------------------
  // REMOVE TEACHER PHOTO
  // --------------------------------------------------

  static Future<void> removePhoto({
    required String teacherProfileId,
    required String? photoUrl,
  }) async {
    final admin = await isAdmin();

    if (!admin) {
      throw Exception(
        'Only administrators can remove photos.',
      );
    }

    if (photoUrl != null && photoUrl.isNotEmpty) {
      final marker = '/object/public/$bucket/';
      final index = photoUrl.indexOf(marker);

      if (index != -1) {
        final filePath = Uri.decodeComponent(
          photoUrl.substring(index + marker.length),
        );

        await _supabase.storage.from(bucket).remove([
          filePath,
        ]);
      }
    }

    await _supabase
        .from('teacher_profiles')
        .update({'photo_url': null})
        .eq('id', teacherProfileId)
        .eq('department_id', departmentId);
  }
}

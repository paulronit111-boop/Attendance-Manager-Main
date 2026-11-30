import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../services/teacher_photo_service.dart';

class ManageTeachersScreen extends StatefulWidget {
  const ManageTeachersScreen({super.key});

  @override
  State<ManageTeachersScreen> createState() => _ManageTeachersScreenState();
}

class _ManageTeachersScreenState extends State<ManageTeachersScreen> {
  List<Map<String, dynamic>> teachers = [];

  bool isLoading = true;
  bool isAdmin = false;
  String? errorMessage;
  String? processingTeacherId;

  final ImagePicker _picker = ImagePicker();

  // Default teacher profile.
  static const Map<String, dynamic> debasisKarProfile = {
    'id': null,
    'teacher_code': 'DK',
    'display_name': 'Debasis Kar',
    'photo_url': null,
  };

  @override
  void initState() {
    super.initState();
    loadTeachers();
  }

  Future<void> loadTeachers() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final admin = await TeacherPhotoService.isAdmin();

      if (!mounted) return;

      if (!admin) {
        setState(() {
          isAdmin = false;
          isLoading = false;
        });
        return;
      }

      final result = await TeacherPhotoService.getTeacherProfilesForAdmin();

      final loadedTeachers = List<Map<String, dynamic>>.from(result);

      // Add DK to the displayed list if not already present.
      final dkExists = loadedTeachers.any(
        (teacher) =>
            teacher['teacher_code']?.toString().trim().toUpperCase() == 'DK',
      );

      if (!dkExists) {
        loadedTeachers.add(Map<String, dynamic>.from(debasisKarProfile));
      }

      // Sort teacher profiles alphabetically by name.
      loadedTeachers.sort((a, b) {
        final nameA = a['display_name']?.toString() ?? '';
        final nameB = b['display_name']?.toString() ?? '';
        return nameA.compareTo(nameB);
      });

      if (!mounted) return;

      setState(() {
        isAdmin = true;
        teachers = loadedTeachers;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = e.toString();
        isLoading = false;
      });
    }
  }

  Future<void> choosePhoto(Map<String, dynamic> teacher) async {
    final teacherId = teacher['id']?.toString();

    if (teacherId == null || teacherId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This teacher profile must first be registered in Supabase.',
          ),
        ),
      );
      return;
    }

    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (image == null || !mounted) return;

      setState(() {
        processingTeacherId = teacherId;
      });

      await TeacherPhotoService.uploadPhoto(
        teacherProfileId: teacherId,
        image: image,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Teacher photo updated successfully.')),
      );

      await loadTeachers();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Upload failed: $e')));
    } finally {
      if (mounted) {
        setState(() {
          processingTeacherId = null;
        });
      }
    }
  }

  Future<void> deletePhoto(Map<String, dynamic> teacher) async {
    final teacherId = teacher['id']?.toString();
    final photoUrl = teacher['photo_url']?.toString();

    if (teacherId == null || teacherId.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Photo?'),
        content: Text(
          'Are you sure you want to remove the photo of '
          '${teacher['display_name']}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      setState(() {
        processingTeacherId = teacherId;
      });

      await TeacherPhotoService.removePhoto(
        teacherProfileId: teacherId,
        photoUrl: photoUrl,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Teacher photo removed successfully.')),
      );

      await loadTeachers();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not remove photo: $e')));
    } finally {
      if (mounted) {
        setState(() {
          processingTeacherId = null;
        });
      }
    }
  }

  Widget teacherAvatar(Map<String, dynamic> teacher) {
    final photoUrl = teacher['photo_url']?.toString();
    final name = teacher['display_name']?.toString() ?? '';

    if (photoUrl != null && photoUrl.isNotEmpty) {
      return CircleAvatar(radius: 32, backgroundImage: NetworkImage(photoUrl));
    }

    return CircleAvatar(
      radius: 32,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget teacherCard(Map<String, dynamic> teacher) {
    final teacherId = teacher['id']?.toString();
    final name = teacher['display_name']?.toString() ?? '';
    final code = teacher['teacher_code']?.toString() ?? '';

    final hasPhoto =
        teacher['photo_url'] != null &&
        teacher['photo_url'].toString().isNotEmpty;

    final hasDatabaseProfile = teacherId != null && teacherId.isNotEmpty;

    final isProcessing = processingTeacherId == teacherId;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            teacherAvatar(teacher),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('Teacher Code: $code'),
                  const SizedBox(height: 5),
                  Text(
                    hasPhoto ? 'Photo uploaded' : 'No photo uploaded',
                    style: TextStyle(
                      color: hasPhoto ? Colors.green : Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                  if (!hasDatabaseProfile)
                    const Text(
                      'Pending Supabase registration',
                      style: TextStyle(color: Colors.orange, fontSize: 11),
                    ),
                ],
              ),
            ),
            if (isProcessing)
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (hasDatabaseProfile)
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'upload') {
                    choosePhoto(teacher);
                  } else if (value == 'remove') {
                    deletePhoto(teacher);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'upload',
                    child: Text(hasPhoto ? 'Change Photo' : 'Upload Photo'),
                  ),
                  if (hasPhoto)
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('Remove Photo'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Teachers'),
        actions: [
          IconButton(
            onPressed: loadTeachers,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : !isAdmin
          ? const Center(
              child: Text(
                'Administrator access required.',
                style: TextStyle(fontSize: 16),
              ),
            )
          : errorMessage != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(errorMessage!),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: loadTeachers,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: loadTeachers,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Teacher Profiles',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text('Upload, change or remove teacher photos.'),
                  const SizedBox(height: 18),
                  if (teachers.isEmpty)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('No teachers found.'),
                      ),
                    ),
                  ...teachers.map(teacherCard),
                ],
              ),
            ),
    );
  }
}


import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/teacher_photo_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final pinController = TextEditingController();
  final adminEmailController = TextEditingController();
  final adminPasswordController = TextEditingController();

  bool loading = false;
  bool hidePin = true;
  bool hideAdminPassword = true;
  bool isAdminLogin = false;
  bool checkingUpdate = false;
  bool loadingTeachers = true;

  String selectedTeacher = 'SC';

  List<Map<String, dynamic>> teachers = [];

  static const List<String> teacherOrder = [
    'SC',
    'SG',
    'DK',
    'MHB',
    'BB',
    'RP',
  ];

  @override
  void initState() {
    super.initState();
    loadTeachers();
    checkForUpdate();
  }

  @override
  void dispose() {
    pinController.dispose();
    adminEmailController.dispose();
    adminPasswordController.dispose();
    super.dispose();
  }

  Future<void> loadTeachers() async {
    try {
      final result = await TeacherPhotoService.getTeachers();

      final sortedTeachers = List<Map<String, dynamic>>.from(result);

      sortedTeachers.sort((a, b) {
        final aCode = (a['teacher_code'] ?? '').toString();
        final bCode = (b['teacher_code'] ?? '').toString();

        final aIndex = teacherOrder.indexOf(aCode);
        final bIndex = teacherOrder.indexOf(bCode);

        return aIndex.compareTo(bIndex);
      });

      if (!mounted) return;

      setState(() {
        teachers = sortedTeachers;
        loadingTeachers = false;

        if (teachers.isNotEmpty) {
          final availableCodes = teachers
              .map((teacher) => teacher['teacher_code'].toString())
              .toList();

          if (!availableCodes.contains(selectedTeacher)) {
            selectedTeacher = availableCodes.first;
          }
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingTeachers = false;
      });
    }
  }

  Future<void> checkForUpdate() async {
    if (!kIsWeb) return;

    try {
      if (mounted) {
        setState(() {
          checkingUpdate = true;
        });
      }

      final packageInfo = await PackageInfo.fromPlatform();

      final response = await http.get(
        Uri.parse(
          'https://statistics-attendence.web.app/update/version.json',
        ),
      );

      if (response.statusCode != 200) return;

      final data = jsonDecode(response.body);

      final latestVersion = data['version']?.toString() ?? '';
      final currentVersion = packageInfo.version;

      if (latestVersion.isEmpty || latestVersion == currentVersion) {
        return;
      }

      if (!mounted) return;

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) {
          return AlertDialog(
            title: const Text('Update Available'),
            content: Text(
              'A new version ($latestVersion) is available. '
              'Your current version is $currentVersion.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                child: const Text('Later'),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(context);

                  final url = data['web_url']?.toString();

                  if (url != null && url.isNotEmpty) {
                    final uri = Uri.parse(url);

                    await launchUrl(
                      uri,
                      mode: LaunchMode.externalApplication,
                    );
                  }
                },
                child: const Text('Update'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      debugPrint('Update check failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          checkingUpdate = false;
        });
      }
    }
  }

  Future<void> openSyllabus(String fileName) async {
    final uri = Uri.parse(
      'https://statistics-attendence.web.app/$fileName',
    );

    try {
      await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to open syllabus: $e'),
        ),
      );
    }
  }

  Future<void> teacherLogin() async {
    final pin = pinController.text.trim();

    if (pin.length != 4) {
      showMessage('Please enter your 4-digit PIN.');
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      final response = await Supabase.instance.client.functions.invoke(
        'teacher-login',
        body: {
          'teacher_code': selectedTeacher,
          'pin': pin,
        },
      );

      final data = response.data;

      if (response.status != 200 || data == null) {
        throw Exception('Invalid teacher credentials.');
      }

      final refreshToken = data['refresh_token']?.toString();

      if (refreshToken == null || refreshToken.isEmpty) {
        throw Exception('Login failed. Please try again.');
      }

      await Supabase.instance.client.auth.setSession(refreshToken);

      if (!mounted) return;

      Navigator.pushReplacementNamed(context, '/dashboard');
    } catch (e) {
      showMessage('Login failed. Please check your teacher code and PIN.');
      debugPrint('Teacher login error: $e');
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  Future<void> adminLogin() async {
    final email = adminEmailController.text.trim();
    final password = adminPasswordController.text;

    if (email.isEmpty || password.isEmpty) {
      showMessage('Please enter your email and password.');
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );

      if (!mounted) return;

      Navigator.pushReplacementNamed(context, '/dashboard');
    } catch (e) {
      showMessage('Invalid admin email or password.');
      debugPrint('Admin login error: $e');
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget brandingPanel() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 25,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(35),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            'assets/images/department_logo.png',
            height: 150,
            width: 150,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return const Icon(
                Icons.school,
                size: 120,
                color: Colors.indigo,
              );
            },
          ),

          const SizedBox(height: 25),

          const Text(
            'Gurucharan University',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172554),
            ),
          ),

          const SizedBox(height: 8),

          const Text(
            'STATISTICS DEPARTMENT',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              letterSpacing: 2,
              color: Colors.indigo,
            ),
          ),

          const SizedBox(height: 25),

          Container(
            height: 2,
            width: 100,
            color: Colors.indigo.shade200,
          ),

          const SizedBox(height: 25),

          const Text(
            'Attendance Management System',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
              color: Color(0xFF334155),
            ),
          ),
        ],
      ),
    );
  }

  Widget teacherSelection() {
    if (loadingTeachers) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (teachers.isEmpty) {
      return const Text(
        'No teacher profiles available.',
        style: TextStyle(color: Colors.red),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: teachers.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.95,
      ),
      itemBuilder: (context, index) {
        final teacher = teachers[index];

        final code = teacher['teacher_code'].toString();
        final name = teacher['name']?.toString() ?? code;
        final photoUrl = teacher['photo_url']?.toString();

        final isSelected = selectedTeacher == code;

        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            setState(() {
              selectedTeacher = code;
            });
          },
          child: Container(
            decoration: BoxDecoration(
              color: isSelected
                  ? Colors.indigo.withValues(alpha: 0.08)
                  : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelected
                    ? Colors.indigo
                    : Colors.grey.shade300,
                width: isSelected ? 2 : 1,
              ),
            ),
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 27,
                  backgroundColor: Colors.indigo.shade50,
                  backgroundImage:
                      photoUrl != null && photoUrl.isNotEmpty
                          ? NetworkImage(photoUrl)
                          : null,
                  child: photoUrl == null || photoUrl.isEmpty
                      ? const Icon(
                          Icons.person,
                          color: Colors.indigo,
                          size: 28,
                        )
                      : null,
                ),

                const SizedBox(height: 7),

                Text(
                  code,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: isSelected
                        ? Colors.indigo
                        : Colors.black87,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget teacherLoginForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Teacher',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),

        const SizedBox(height: 12),

        teacherSelection(),

        const SizedBox(height: 22),

        const Text(
          'Enter 4-digit PIN',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),

        const SizedBox(height: 10),

        TextField(
          controller: pinController,
          keyboardType: TextInputType.number,
          maxLength: 4,
          obscureText: hidePin,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) {
            if (!loading) teacherLogin();
          },
          decoration: InputDecoration(
            hintText: 'Enter PIN',
            counterText: '',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              onPressed: () {
                setState(() {
                  hidePin = !hidePin;
                });
              },
              icon: Icon(
                hidePin ? Icons.visibility : Icons.visibility_off,
              ),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),

        const SizedBox(height: 22),

        loginButton(
          text: 'Teacher Login',
          onPressed: teacherLogin,
        ),
      ],
    );
  }

  Widget adminLoginForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Admin Email',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),

        const SizedBox(height: 10),

        TextField(
          controller: adminEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            hintText: 'Enter email',
            prefixIcon: const Icon(Icons.email_outlined),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),

        const SizedBox(height: 20),

        const Text(
          'Password',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),

        const SizedBox(height: 10),

        TextField(
          controller: adminPasswordController,
          obscureText: hideAdminPassword,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) {
            if (!loading) adminLogin();
          },
          decoration: InputDecoration(
            hintText: 'Enter password',
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              onPressed: () {
                setState(() {
                  hideAdminPassword = !hideAdminPassword;
                });
              },
              icon: Icon(
                hideAdminPassword
                    ? Icons.visibility
                    : Icons.visibility_off,
              ),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),

        const SizedBox(height: 22),

        loginButton(
          text: 'Admin Login',
          onPressed: adminLogin,
        ),
      ],
    );
  }

  Widget loginButton({
    required String text,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.indigo,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: loading
            ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(
                text,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }

  Widget syllabusLinks() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 30),

        const Text(
          'Academic Resources',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 10),

        syllabusLink(
          'Assam University Syllabus',
          'ASSAM UNIVERSITY SYLLABUS.pdf',
        ),

        syllabusLink(
          'FYIMP 1st Year Syllabus',
          'FYIMP_1YEAR.pdf',
        ),

        syllabusLink(
          'PG 1st Year Syllabus',
          'PG_SYLLABUS_FINAL_1YEAR.pdf',
        ),
      ],
    );
  }

  Widget syllabusLink(String title, String fileName) {
    return InkWell(
      onTap: () => openSyllabus(fileName),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            const Icon(
              Icons.picture_as_pdf_outlined,
              color: Colors.indigo,
              size: 20,
            ),

            const SizedBox(width: 10),

            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.indigo,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),

            const Icon(
              Icons.open_in_new,
              color: Colors.grey,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  Widget loginForm({required bool desktop}) {
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(
        maxWidth: desktop ? 480 : 600,
      ),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 25,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Welcome',
            style: TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172554),
            ),
          ),

          const SizedBox(height: 6),

          const Text(
            'Please sign in to continue',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey,
            ),
          ),

          const SizedBox(height: 25),

          SegmentedButton<bool>(
            segments: const [
              ButtonSegment<bool>(
                value: false,
                label: Text('Teacher'),
                icon: Icon(Icons.person_outline),
              ),
              ButtonSegment<bool>(
                value: true,
                label: Text('Admin'),
                icon: Icon(Icons.admin_panel_settings_outlined),
              ),
            ],
            selected: {isAdminLogin},
            onSelectionChanged: (selection) {
              setState(() {
                isAdminLogin = selection.first;
              });
            },
          ),

          const SizedBox(height: 25),

          if (isAdminLogin)
            adminLoginForm()
          else
            teacherLoginForm(),

          syllabusLinks(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 700;

        return Scaffold(
          backgroundColor: const Color(0xFFF4F6FB),

          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            title: Row(
              children: [
                const Icon(
                  Icons.school,
                  color: Colors.indigo,
                ),

                const SizedBox(width: 10),

                const Expanded(
                  child: Text(
                    'Statistics Department',
                    style: TextStyle(
                      color: Color(0xFF172554),
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          body: SafeArea(
            child: isDesktop
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(35),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 1250,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              flex: 5,
                              child: brandingPanel(),
                            ),

                            const SizedBox(width: 35),

                            Expanded(
                              flex: 4,
                              child: Center(
                                child: loginForm(desktop: true),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(25),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(22),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 20,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                Image.asset(
                                  'assets/images/department_logo.png',
                                  height: 90,
                                  width: 90,
                                  fit: BoxFit.contain,
                                  errorBuilder: (
                                    context,
                                    error,
                                    stackTrace,
                                  ) {
                                    return const Icon(
                                      Icons.school,
                                      size: 75,
                                      color: Colors.indigo,
                                    );
                                  },
                                ),

                                const SizedBox(height: 12),

                                const Text(
                                  'Gurucharan University',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),

                                const SizedBox(height: 7),

                                const Text(
                                  'Attendance Management System',
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 18),

                          loginForm(desktop: false),
                        ],
                      ),
                    ),
                  ),
          ),
        );
      },
    );
  }
}

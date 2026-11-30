
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../config/supabase_config.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final supabase = SupabaseConfig.client;
  final labTopicController = TextEditingController();

  static const String combinedSemester = 'UG 8th / PG 2nd Semester';

  static const List<String> combinedSemesters = [
    '8th Semester',
    'PG 2nd Semester',
  ];

  final semesters = [
    '2nd Semester',
    '4th Semester',
    '6th Semester',
    combinedSemester,
  ];

  final List<String> teachers = ['SC', 'SG', 'MHB', 'BB', 'RP', 'DK'];

  final Map<String, String> teacherNames = {
    'SC': 'Santanu Choudhury',
    'SG': 'Sankar Goswami',
    'MHB': 'Muqutadir Hussain Barbhuiya',
    'BB': 'Bireshwar Bhattacharjee',
    'RP': 'Ronit Paul',
    'DK': 'Debasis Kar',
  };

  List<String> get groups {
    switch (selectedSemester) {
      case '2nd Semester':
        return ['DSC', 'DSM', 'SEC'];
      case '4th Semester':
      case '6th Semester':
        return ['DSC', 'DSM'];
      case combinedSemester:
        return ['DSC', 'DSM', 'ELE'];
      default:
        return [];
    }
  }

  final Map<String, List<String>> subjectCodesBySemester = {
    '2nd Semester': [
      'DSC 151T',
      'DSC 152T',
      'DSM 151T',
      'SEC 151T',
      'DSC 151 Lab',
      'DSC 152 Lab',
      'DSM 151 Lab',
      'SEC 151 Lab',
    ],
    '4th Semester': [
      'DSC 251T',
      'DSC 252T',
      'DSM 251T',
      'DSC 253 Lab',
      'DSM 251 Lab',
    ],
    '6th Semester': [
      'DSC 351T',
      'DSC 352T',
      'DSC 353T',
      'DSM 351T',
      'DSC 354 Lab',
      'DSM 351 Lab',
    ],
    combinedSemester: [
      'DSC 451T',
      'DSC 452T',
      'DSC 453T',
      'DSC 454 Lab',
      'DSC 551T',
      'DSC 552T',
      'DSC 553T',
      'DSC 554 Lab',
      'DSM 451T',
      'ELE 551T',
    ],
  };

  String? selectedSemester;
  String? selectedGroup;
  String? selectedSubject;

  String selectedTeacher = 'RP';

  String? departmentId;
  String? userRole;

  String? loggedInTeacherCode;
  String? loggedInTeacherName;

  DateTime selectedDate = DateTime.now();

  List<Map<String, dynamic>> subjects = [];
  List<Map<String, dynamic>> students = [];

  Map<String, String> attendanceStatus = {};

  String? currentSessionId;

  int selectedPeriodCount = 1;

  bool loadingAccess = true;
  bool loadingSubjects = false;
  bool loadingStudents = false;
  bool saving = false;
  bool studentsLoaded = false;

  bool get isAdmin => userRole == 'admin';
  bool get isTeacher => userRole == 'teacher';

  String get effectiveTeacher {
    if (isTeacher) {
      return loggedInTeacherCode?.trim().toUpperCase() ?? '';
    }
    return selectedTeacher.trim().toUpperCase();
  }

  String get effectiveTeacherDisplay {
    final code = effectiveTeacher;

    if (code.isEmpty) {
      return 'Teacher not identified';
    }

    final name = isTeacher
        ? (loggedInTeacherName ?? teacherNames[code] ?? code)
        : (teacherNames[code] ?? code);

    return '$code - $name';
  }

  Map<String, dynamic>? get selectedSubjectData {
    for (final subject in subjects) {
      if (subject['id'].toString() == selectedSubject) {
        return subject;
      }
    }
    return null;
  }

  String get dateString => DateFormat('yyyy-MM-dd').format(selectedDate);

  // Convert Present/Absent into P, PP, PPP or A, AA, AAA.
  String attendanceCode(String status) {
    final letter = status == 'Present' ? 'P' : 'A';
    return List.filled(selectedPeriodCount, letter).join();
  }

  // Read both old and new attendance values from Supabase.
  String normalizeAttendanceStatus(String? status) {
    if (status == null) return 'Absent';

    final value = status.trim().toUpperCase();

    if (value == 'P' ||
        value == 'PP' ||
        value == 'PPP' ||
        value == 'PRESENT') {
      return 'Present';
    }

    return 'Absent';
  }

  @override
  void initState() {
    super.initState();
    initializeAccess();
  }

  @override
  void dispose() {
    labTopicController.dispose();
    super.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ============================================================
  // INITIALIZE USER ACCESS
  // ============================================================

  Future<void> initializeAccess() async {
    if (!mounted) return;

    setState(() => loadingAccess = true);

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Please log in again.');
      }

      final membership = await supabase
          .from('department_members')
          .select('department_id, role')
          .eq('user_id', user.id)
          .maybeSingle();

      if (membership == null) {
        throw Exception('You are not registered as a department member.');
      }

      final role = membership['role'].toString();
      final memberDepartmentId = membership['department_id'].toString();

      String? resolvedTeacherCode;
      String? resolvedTeacherName;

      if (role == 'teacher') {
        final profile = await supabase
            .from('teacher_profiles')
            .select(
              'teacher_code, display_name, department_id, auth_user_id',
            )
            .eq('auth_user_id', user.id)
            .eq('department_id', memberDepartmentId)
            .maybeSingle();

        if (profile == null) {
          throw Exception(
            'No teacher profile is linked to this login. '
            'Please ask the administrator to check teacher_profiles.',
          );
        }

        final code = profile['teacher_code']
            ?.toString()
            .trim()
            .toUpperCase();

        final name = profile['display_name']?.toString().trim();

        if (code == null || !teachers.contains(code)) {
          throw Exception('Teacher profile has an invalid teacher code.');
        }

        if (name == null || name.isEmpty) {
          throw Exception('Teacher profile has no display name.');
        }

        final metadataCode = user.userMetadata?['teacher_code']
            ?.toString()
            .trim()
            .toUpperCase();

        if (metadataCode != null &&
            metadataCode.isNotEmpty &&
            metadataCode != code) {
          throw Exception(
            'Teacher account mismatch: Auth metadata says '
            '$metadataCode, but the linked teacher profile is $code. '
            'Please contact the administrator.',
          );
        }

        resolvedTeacherCode = code;
        resolvedTeacherName = name;
      } else if (role != 'admin') {
        throw Exception('Your department role is not supported.');
      }

      if (!mounted) return;

      setState(() {
        departmentId = memberDepartmentId;
        userRole = role;
        loggedInTeacherCode = resolvedTeacherCode;
        loggedInTeacherName = resolvedTeacherName;

        if (role == 'teacher') {
          selectedTeacher = resolvedTeacherCode!;
        }
      });
    } catch (e) {
      showMessage('Error loading department access: $e');
    } finally {
      if (mounted) {
        setState(() => loadingAccess = false);
      }
    }
  }

  // ============================================================
  // RESET SESSION
  // ============================================================

  void resetSession() {
    currentSessionId = null;
    studentsLoaded = false;
    students = [];
    attendanceStatus = {};
  }

  Future<void> pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (date != null && mounted) {
      setState(() {
        selectedDate = date;
        resetSession();
      });
    }
  }

  // ============================================================
  // SUBJECT MANAGEMENT
  // ============================================================

  int subjectGroupOrder(String code) {
    if (code.startsWith('DSC')) return 1;
    if (code.startsWith('DSM')) return 2;
    if (code.startsWith('SEC')) return 3;
    if (code.startsWith('ELE')) return 4;
    return 5;
  }

  void sortSubjects(List<Map<String, dynamic>> list) {
    list.sort((a, b) {
      final codeA = a['code'].toString().trim().toUpperCase();
      final codeB = b['code'].toString().trim().toUpperCase();

      final typeA = codeA.contains('LAB') ? 1 : 0;
      final typeB = codeB.contains('LAB') ? 1 : 0;

      final typeComparison = typeA.compareTo(typeB);

      if (typeComparison != 0) return typeComparison;

      final groupComparison =
          subjectGroupOrder(codeA).compareTo(subjectGroupOrder(codeB));

      if (groupComparison != 0) return groupComparison;

      return codeA.compareTo(codeB);
    });
  }

  Future<void> loadSubjects() async {
    if (selectedSemester == null || selectedGroup == null) return;

    if (departmentId == null) {
      showMessage('Department information is not available.');
      return;
    }

    setState(() {
      loadingSubjects = true;
      subjects = [];
      selectedSubject = null;
      labTopicController.clear();
      resetSession();
    });

    try {
      final allowedCodes = subjectCodesBySemester[selectedSemester!] ?? [];

      final data = selectedSemester == combinedSemester
          ? await supabase
              .from('subjects')
              .select()
              .eq('department_id', departmentId!)
              .eq('is_active', true)
              .inFilter('semester', combinedSemesters)
              .order('code')
          : await supabase
              .from('subjects')
              .select()
              .eq('department_id', departmentId!)
              .eq('is_active', true)
              .eq('semester', selectedSemester!)
              .order('code');

      final loadedSubjects = List<Map<String, dynamic>>.from(data);

      final normalizedAllowedCodes = allowedCodes
          .map((code) => code.trim().toUpperCase())
          .toSet();

      final selectedGroupPrefix = selectedGroup!.trim().toUpperCase();

      final filteredSubjects = loadedSubjects.where((subject) {
        final code = subject['code']?.toString().trim().toUpperCase();

        if (code == null || !normalizedAllowedCodes.contains(code)) {
          return false;
        }

        return code.startsWith('$selectedGroupPrefix ');
      }).toList();

      final mergedSubjects = <Map<String, dynamic>>[];

      const pairedDscPapers = <String, String>{
        'DSC 451T': 'DSC 551T',
        'DSC 452T': 'DSC 552T',
        'DSC 453T': 'DSC 553T',
        'DSC 454 Lab': 'DSC 554 Lab',
      };

      final usedSubjectIds = <String>{};

      for (final pair in pairedDscPapers.entries) {
        final ugCode = pair.key;
        final pgCode = pair.value;

        Map<String, dynamic>? ugSubject;
        Map<String, dynamic>? pgSubject;

        for (final subject in filteredSubjects) {
          final code = subject['code'].toString().trim().toUpperCase();

          if (code == ugCode.toUpperCase()) {
            ugSubject = subject;
          } else if (code == pgCode.toUpperCase()) {
            pgSubject = subject;
          }
        }

        final representative = ugSubject ?? pgSubject;

        if (representative != null) {
          final mergedSubject = Map<String, dynamic>.from(representative);

          mergedSubject['display_code'] = '$ugCode / $pgCode';
          mergedSubject['is_merged_dsc_paper'] = true;

          mergedSubjects.add(mergedSubject);

          usedSubjectIds.add(representative['id'].toString());

          if (ugSubject != null) {
            usedSubjectIds.add(ugSubject['id'].toString());
          }

          if (pgSubject != null) {
            usedSubjectIds.add(pgSubject['id'].toString());
          }
        }
      }

      for (final subject in filteredSubjects) {
        final code = subject['code'].toString().trim().toUpperCase();
        final id = subject['id'].toString();

        if (usedSubjectIds.contains(id)) continue;

        if (code == 'DSM 451T' &&
            subject['semester'].toString() != '8th Semester') {
          continue;
        }

        if (code == 'ELE 551T' &&
            subject['semester'].toString() != 'PG 2nd Semester') {
          continue;
        }

        mergedSubjects.add(Map<String, dynamic>.from(subject));
      }

      sortSubjects(mergedSubjects);

      if (!mounted) return;

      setState(() {
        subjects = mergedSubjects;
      });

      if (subjects.isEmpty) {
        showMessage('No active subjects found for this selection.');
      }
    } catch (e) {
      showMessage('Error loading subjects: $e');
    } finally {
      if (mounted) {
        setState(() => loadingSubjects = false);
      }
    }
  }

  List<String> getStudentSemesters(Map<String, dynamic> subject) {
    final code = subject['code'].toString().trim().toUpperCase();
    final actualSubjectSemester = subject['semester'].toString();

    if (selectedSemester == combinedSemester && code.startsWith('DSC')) {
      return combinedSemesters;
    }

    return [actualSubjectSemester];
  }

  // ============================================================
  // LOAD STUDENTS AND CREATE CLASS SESSION
  // ============================================================

  Future<void> loadStudents() async {
    if (selectedSemester == null ||
        selectedGroup == null ||
        selectedSubject == null) {
      showMessage('Select semester, group and subject first.');
      return;
    }

    if (departmentId == null) {
      showMessage('Department information is not available.');
      return;
    }

    final teacherCodeToSend = effectiveTeacher.trim().toUpperCase();

    if (teacherCodeToSend.isEmpty ||
        !teachers.contains(teacherCodeToSend)) {
      showMessage('Invalid teacher profile: [$teacherCodeToSend].');
      return;
    }

    if (studentsLoaded || currentSessionId != null) {
      showMessage('This class session is already loaded.');
      return;
    }

    final subject = selectedSubjectData;

    if (subject == null) {
      showMessage('Selected subject could not be found.');
      return;
    }

    final periodCountToSave = selectedPeriodCount;

    setState(() {
      loadingStudents = true;
      resetSession();
    });

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Please log in again.');
      }

      final studentSemesters = getStudentSemesters(subject);

      final studentData = await supabase
          .from('students')
          .select()
          .eq('department_id', departmentId!)
          .inFilter('semester', studentSemesters)
          .eq('student_group', selectedGroup!)
          .order('roll_no');

      final loadedStudents = List<Map<String, dynamic>>.from(studentData);

      if (loadedStudents.isEmpty) {
        showMessage('No students found for this semester and group.');
        return;
      }

      final actualSubjectSemester = subject['semester'].toString();

      final response = await supabase.rpc(
        'create_class_session',
        params: {
          'p_semester': actualSubjectSemester,
          'p_subject_id': selectedSubject,
          'p_class_date': dateString,
          'p_teacher': teacherCodeToSend,
        },
      );

      if (response == null || response is! Map) {
        throw Exception('Invalid response from create_class_session.');
      }

      final sessionData = Map<String, dynamic>.from(response);

      if (sessionData['id'] == null) {
        throw Exception('Class session ID was not returned.');
      }

      final sessionId = sessionData['id'].toString();

      await supabase
          .from('class_sessions')
          .update({'period_count': periodCountToSave})
          .eq('id', sessionId)
          .eq('department_id', departmentId!);

      final attendanceData = await supabase
          .from('attendance')
          .select('student_id, status')
          .eq('department_id', departmentId!)
          .eq('session_id', sessionId);

      final savedStatuses = <String, String>{};

      for (final record in attendanceData) {
        savedStatuses[record['student_id'].toString()] =
            record['status'].toString();
      }

      if (!mounted) return;

      setState(() {
        currentSessionId = sessionId;
        students = loadedStudents;

        attendanceStatus = {
          for (final student in students)
            student['id'].toString(): normalizeAttendanceStatus(
              savedStatuses[student['id'].toString()],
            ),
        };

        studentsLoaded = true;
      });

      showMessage(
        '${students.length} students loaded for '
        '$periodCountToSave '
        '${periodCountToSave == 1 ? 'period' : 'periods'}.',
      );
    } catch (e) {
      debugPrint('CREATE CLASS SESSION ERROR: $e');
      showMessage('Error loading attendance: $e');
    } finally {
      if (mounted) {
        setState(() => loadingStudents = false);
      }
    }
  }

  // ============================================================
  // SAVE ATTENDANCE
  // ============================================================

  Future<void> saveAttendance() async {
    if (!studentsLoaded || students.isEmpty) {
      showMessage('Load the students before saving attendance.');
      return;
    }

    if (currentSessionId == null) {
      showMessage('No class session found. Load students again.');
      return;
    }

    if (departmentId == null) {
      showMessage('Department information is missing.');
      return;
    }

    if (isLabSelected && labTopicController.text.trim().isEmpty) {
      showMessage('Please enter the Lab Topic.');
      return;
    }

    setState(() => saving = true);

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Please log in again.');
      }

      final sessionId = currentSessionId!;

      if (isLabSelected) {
        await supabase
            .from('class_sessions')
            .update({'topic': labTopicController.text.trim()})
            .eq('id', sessionId)
            .eq('department_id', departmentId!);
      }

      final records = students.map((student) {
        final studentId = student['id'].toString();

        return {
          'owner_id': user.id,
          'department_id': departmentId,
          'student_id': studentId,
          'subject_id': selectedSubject,
          'attendance_date': dateString,
          'session_id': sessionId,

          // Save P, PP, PPP or A, AA, AAA.
          'status': attendanceCode(
            attendanceStatus[studentId] ?? 'Absent',
          ),
        };
      }).toList();

      await supabase
          .from('attendance')
          .upsert(
            records,
            onConflict: 'department_id,student_id,session_id',
          );

      if (!mounted) return;

      final presentCount = attendanceStatus.values
          .where((status) => status == 'Present')
          .length;

      final absentCount = students.length - presentCount;

      showMessage(
        'Attendance saved successfully! '
        'Present: $presentCount, Absent: $absentCount',
      );
    } catch (e) {
      showMessage('Error saving attendance: $e');
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  // ============================================================
  // REUSABLE WIDGETS
  // ============================================================

  Widget selectionCheckbox({
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: loadingStudents || saving ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.only(right: 10, top: 2, bottom: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: selected,
              onChanged: loadingStudents || saving ? null : (_) => onTap(),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: 2),
            Text(title, style: const TextStyle(fontSize: 14)),
          ],
        ),
      ),
    );
  }

  Widget sectionHeading(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5, top: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  String subjectDisplayName(Map<String, dynamic> subject) {
    return subject['display_code']?.toString() ??
        subject['code'].toString();
  }

  bool isLabSubject(Map<String, dynamic> subject) {
    return subjectDisplayName(subject).toUpperCase().contains('LAB');
  }

  bool get isLabSelected {
    final subject = selectedSubjectData;
    return subject != null && isLabSubject(subject);
  }

  // ============================================================
  // MAIN SCREEN
  // ============================================================

  @override
  Widget build(BuildContext context) {
    if (loadingAccess) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (departmentId == null || userRole == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mark Attendance')),
        body: const Center(
          child: Text(
            'Unable to load department information. '
            'Please log in again.',
          ),
        ),
      );
    }

    final theorySubjects = subjects
        .where((subject) => !isLabSubject(subject))
        .toList();

    final labSubjects = subjects
        .where((subject) => isLabSubject(subject))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Mark Attendance')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sectionHeading('Select Semester'),

                Wrap(
                  spacing: 8,
                  runSpacing: 3,
                  children: semesters.map((semester) {
                    return selectionCheckbox(
                      title: semester,
                      selected: selectedSemester == semester,
                      onTap: () {
                        setState(() {
                          selectedSemester = semester;
                          selectedGroup = null;
                          selectedSubject = null;
                          labTopicController.clear();
                          selectedPeriodCount = 1;
                          resetSession();
                        });
                        loadSubjects();
                      },
                    );
                  }).toList(),
                ),

                const Divider(height: 16),

                sectionHeading('Select Student Group'),

                Wrap(
                  spacing: 12,
                  runSpacing: 3,
                  children: groups.map((group) {
                    return selectionCheckbox(
                      title: group,
                      selected: selectedGroup == group,
                      onTap: () {
                        setState(() {
                          selectedGroup = group;
                          selectedSubject = null;
                          labTopicController.clear();
                          selectedPeriodCount = 1;
                          resetSession();
                        });
                        loadSubjects();
                      },
                    );
                  }).toList(),
                ),

                const Divider(height: 16),

                sectionHeading('Select Subject'),

                if (loadingSubjects)
                  const LinearProgressIndicator(),

                if (!loadingSubjects &&
                    (selectedSemester == null || selectedGroup == null))
                  const Text(
                    'Select semester and group to load subjects.',
                  ),

                if (!loadingSubjects &&
                    selectedSemester != null &&
                    selectedGroup != null &&
                    subjects.isEmpty)
                  const Text(
                    'No active subjects found for this selection.',
                  ),

                if (subjects.isNotEmpty) ...[
                  if (theorySubjects.isNotEmpty) ...[
                    const Text(
                      'Theory Papers',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),

                    Wrap(
                      spacing: 8,
                      runSpacing: 3,
                      children: theorySubjects.map((subject) {
                        final id = subject['id'].toString();

                        return selectionCheckbox(
                          title: subjectDisplayName(subject),
                          selected: selectedSubject == id,
                          onTap: () {
                            setState(() {
                              selectedSubject = id;
                              labTopicController.clear();
                              selectedPeriodCount = 1;
                              resetSession();
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],

                  if (labSubjects.isNotEmpty) ...[
                    const SizedBox(height: 10),

                    const Text(
                      'Lab Papers',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Wrap(
                      spacing: 8,
                      runSpacing: 3,
                      children: labSubjects.map((subject) {
                        final id = subject['id'].toString();

                        return selectionCheckbox(
                          title: subjectDisplayName(subject),
                          selected: selectedSubject == id,
                          onTap: () {
                            setState(() {
                              selectedSubject = id;
                              labTopicController.clear();
                              selectedPeriodCount = 1;
                              resetSession();
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ],

                const Divider(height: 16),

                sectionHeading('Class Details'),

                const SizedBox(height: 8),

                OutlinedButton.icon(
                  onPressed: loadingStudents || studentsLoaded
                      ? null
                      : pickDate,
                  icon: const Icon(Icons.calendar_month),
                  label: Text(
                    'Date: ${DateFormat('dd-MM-yyyy').format(selectedDate)}',
                  ),
                ),

                const SizedBox(height: 16),

                // Teacher and Number of Classes in one row.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: isAdmin
                          ? DropdownButtonFormField<String>(
                              initialValue: selectedTeacher,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Teacher',
                                prefixIcon: Icon(Icons.person),
                                border: OutlineInputBorder(),
                              ),
                              items: teachers.map((teacher) {
                                return DropdownMenuItem(
                                  value: teacher,
                                  child: Text(
                                    '$teacher - ${teacherNames[teacher] ?? teacher}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: loadingStudents || studentsLoaded
                                  ? null
                                  : (value) {
                                      if (value != null) {
                                        setState(() {
                                          selectedTeacher = value;
                                          resetSession();
                                        });
                                      }
                                    },
                            )
                          : TextField(
                              readOnly: true,
                              controller: TextEditingController(
                                text: effectiveTeacherDisplay,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Logged-in Teacher',
                                prefixIcon: Icon(Icons.person),
                                border: OutlineInputBorder(),
                              ),
                            ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Number of Classes',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),

                          const SizedBox(height: 8),

                          Row(
                            children: [1, 2, 3].map((count) {
                              final isSelected =
                                  selectedPeriodCount == count;

                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  child: ElevatedButton(
                                    onPressed:
                                        loadingStudents ||
                                                studentsLoaded ||
                                                saving
                                            ? null
                                            : () {
                                                setState(() {
                                                  selectedPeriodCount = count;
                                                });
                                              },
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                      backgroundColor: isSelected
                                          ? Colors.indigo
                                          : Colors.grey.shade300,
                                      foregroundColor: isSelected
                                          ? Colors.white
                                          : Colors.black,
                                      disabledBackgroundColor: isSelected
                                          ? Colors.indigo
                                          : Colors.grey.shade300,
                                      disabledForegroundColor: isSelected
                                          ? Colors.white
                                          : Colors.black54,
                                    ),
                                    child: Text(
                                      '$count',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),

                          const SizedBox(height: 4),

                          Text(
                            '$selectedPeriodCount '
                            '${selectedPeriodCount == 1 ? 'Class' : 'Classes'} selected',
                            style: const TextStyle(
                              color: Colors.green,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: loadingStudents || studentsLoaded
                        ? null
                        : loadStudents,
                    icon: const Icon(Icons.people),
                    label: Text(
                      loadingStudents
                          ? 'Loading...'
                          : studentsLoaded
                              ? 'Students Loaded'
                              : 'Load Students',
                    ),
                  ),
                ),

                if (studentsLoaded) ...[
                  if (isLabSelected) ...[
                    const SizedBox(height: 16),

                    sectionHeading('Lab Topic'),

                    const SizedBox(height: 8),

                    TextField(
                      controller: labTopicController,
                      maxLines: 2,
                      enabled: !saving,
                      decoration: const InputDecoration(
                        hintText:
                            'Enter the topic covered in this lab class',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.menu_book),
                        alignLabelWithHint: true,
                      ),
                    ),

                    const SizedBox(height: 12),
                  ],

                  const SizedBox(height: 20),

                  const Text(
                    'Attendance Details',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    '${selectedSemester!} | '
                    '${selectedGroup!} | '
                    '${subjectDisplayName(selectedSubjectData!)} | '
                    '$selectedPeriodCount '
                    '${selectedPeriodCount == 1 ? 'period' : 'periods'} | '
                    '$effectiveTeacherDisplay | '
                    '${DateFormat('dd-MM-yyyy').format(selectedDate)}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                  ),

                  const SizedBox(height: 14),

                  Text(
                    'Student Attendance (${students.length})',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  // Two students in each row.
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: students.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 170,
                    ),
                    itemBuilder: (context, index) {
                      final student = students[index];
                      final id = student['id'].toString();
                      final status = attendanceStatus[id] ?? 'Absent';

                      return Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${student['roll_no']} - ${student['name']}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),

                              const Spacer(),

                              CheckboxListTile(
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  'Present',
                                  style: TextStyle(fontSize: 12),
                                ),
                                value: status == 'Present',
                                activeColor: Colors.green,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                onChanged: saving
                                    ? null
                                    : (value) {
                                        setState(() {
                                          attendanceStatus[id] =
                                              value == true
                                                  ? 'Present'
                                                  : 'Absent';
                                        });
                                      },
                              ),

                              CheckboxListTile(
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  'Absent',
                                  style: TextStyle(fontSize: 12),
                                ),
                                value: status == 'Absent',
                                activeColor: Colors.red,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                onChanged: saving
                                    ? null
                                    : (value) {
                                        setState(() {
                                          attendanceStatus[id] =
                                              value == true
                                                  ? 'Absent'
                                                  : 'Present';
                                        });
                                      },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: saving ? null : saveAttendance,
                      icon: const Icon(Icons.save),
                      label: Text(
                        saving ? 'Saving...' : 'Save Attendance',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.all(16),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

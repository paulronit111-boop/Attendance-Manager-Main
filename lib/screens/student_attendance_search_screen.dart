import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

class StudentAttendanceSearchScreen extends StatefulWidget {
  const StudentAttendanceSearchScreen({super.key});

  @override
  State<StudentAttendanceSearchScreen> createState() =>
      _StudentAttendanceSearchScreenState();
}

class _StudentAttendanceSearchScreenState
    extends State<StudentAttendanceSearchScreen> {
  final supabase = Supabase.instance.client;
  final searchController = TextEditingController();

  String? departmentId;
  String? selectedSubjectId;

  bool loading = false;
  bool searched = false;

  List<Map<String, dynamic>> students = [];
  List<Map<String, dynamic>> subjects = [];
  List<Map<String, dynamic>> attendanceHistory = [];
  List<Map<String, dynamic>> subjectSummaries = [];

  Map<String, dynamic>? selectedStudent;

  @override
  void initState() {
    super.initState();
    checkAdministratorAccess();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // CHECK ADMINISTRATOR ACCESS

  Future<void> checkAdministratorAccess() async {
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

      if (membership == null ||
          membership['role'].toString().trim().toLowerCase() != 'admin') {
        throw Exception(
          'Only the department administrator can access this screen.',
        );
      }

      if (!mounted) return;

      setState(() {
        departmentId = membership['department_id'].toString();
      });
    } catch (e) {
      showMessage('Access error: $e');
    }
  }

  // SEARCH STUDENTS BY NAME OR ROLL NUMBER

  Future<void> searchStudents() async {
    final queryText = searchController.text.trim();

    if (queryText.isEmpty) {
      showMessage('Enter a student name or registration number.');
      return;
    }

    if (departmentId == null) {
      showMessage('Department information is not available.');
      return;
    }

    setState(() {
      loading = true;
      searched = false;
      students = [];
      selectedStudent = null;
      subjects = [];
      attendanceHistory = [];
      subjectSummaries = [];
      selectedSubjectId = null;
    });

    try {
      final nameResult = await supabase
          .from('students')
          .select('id, name, roll_no, semester, student_group')
          .eq('department_id', departmentId!)
          .ilike('name', '%$queryText%');

      final rollResult = await supabase
          .from('students')
          .select('id, name, roll_no, semester, student_group')
          .eq('department_id', departmentId!)
          .ilike('roll_no', '%$queryText%');

      final uniqueStudents = <String, Map<String, dynamic>>{};

      for (final row in [...nameResult, ...rollResult]) {
        final student = Map<String, dynamic>.from(row);
        uniqueStudents[student['id'].toString()] = student;
      }

      final results = uniqueStudents.values.toList();

      results.sort((a, b) {
        return a['roll_no'].toString().compareTo(b['roll_no'].toString());
      });

      if (!mounted) return;

      setState(() {
        students = results;
        searched = true;
        loading = false;
      });

      if (results.isEmpty) {
        showMessage('No matching student found.');
      } else if (results.length == 1) {
        await loadStudentAttendance(results.first);
      }
    } catch (e) {
      if (!mounted) return;

      setState(() => loading = false);
      showMessage('Student search failed: $e');
    }
  }

  // LOAD SELECTED STUDENT ATTENDANCE

  Future<void> loadStudentAttendance(Map<String, dynamic> student) async {
    if (departmentId == null) return;

    setState(() {
      loading = true;
      selectedStudent = student;
      subjects = [];
      attendanceHistory = [];
      subjectSummaries = [];
      selectedSubjectId = null;
    });

    try {
      final studentId = student['id'].toString();
      final semester = student['semester'].toString();
      final group = student['student_group'].toString();

      // GET SUBJECTS USING SEMESTER AND STUDENT GROUP.

      final subjectResult = await supabase
          .from('subjects')
          .select('id, code')
          .eq('department_id', departmentId!)
          .eq('semester', semester)
          .eq('student_group', group)
          .order('code');

      // INCLUDE ONLY THEORY AND LAB SUBJECTS.

      final subjectList = List<Map<String, dynamic>>.from(subjectResult)
          .where((subject) {
            final code = subject['code']?.toString().trim().toLowerCase() ?? '';

            final isTheory = code.endsWith('t');
            final isLab = code.contains('lab');

            return isTheory || isLab;
          })
          .toList();

      final subjectIds = subjectList
          .map((subject) => subject['id'].toString())
          .toList();

      // GET CLASS SESSIONS.

      List<Map<String, dynamic>> sessions = [];

      if (subjectIds.isNotEmpty) {
        final sessionResult = await supabase
            .from('class_sessions')
            .select('id, class_date, class_number, subject_id, teacher')
            .eq('department_id', departmentId!)
            .eq('semester', semester)
            .inFilter('subject_id', subjectIds)
            .order('class_date', ascending: false);

        sessions = List<Map<String, dynamic>>.from(sessionResult);
      }

      final sessionMap = <String, Map<String, dynamic>>{
        for (final session in sessions) session['id'].toString(): session,
      };

      final sessionIds = sessions
          .map((session) => session['id'].toString())
          .toSet()
          .toList();

      final subjectMap = <String, String>{
        for (final subject in subjectList)
          subject['id'].toString(): subject['code'].toString(),
      };

      // GET ATTENDANCE RECORDS.

      List<Map<String, dynamic>> records = [];

      if (sessionIds.isNotEmpty) {
        final attendanceResult = await supabase
            .from('attendance')
            .select(
              'id, student_id, status, attendance_date, '
              'subject_id, session_id',
            )
            .eq('department_id', departmentId!)
            .eq('student_id', studentId)
            .inFilter('session_id', sessionIds)
            .order('attendance_date', ascending: false);

        records = List<Map<String, dynamic>>.from(attendanceResult);
      }

      // SUBJECT-WISE ATTENDANCE SUMMARY.

      final stats = <String, Map<String, dynamic>>{};

      for (final subject in subjectList) {
        final subjectId = subject['id'].toString();

        stats[subjectId] = {
          'subject_id': subjectId,
          'code': subject['code'].toString(),
          'present': 0,
          'absent': 0,
          'late': 0,
          'total': 0,
          'percentage': 0.0,
        };
      }

      for (final record in records) {
        final subjectId = record['subject_id'].toString();
        final status = record['status'].toString();

        if (!stats.containsKey(subjectId)) continue;

        final item = stats[subjectId]!;

        item['total'] = (item['total'] as int) + 1;

        if (status == 'Present') {
          item['present'] = (item['present'] as int) + 1;
        } else if (status == 'Absent') {
          item['absent'] = (item['absent'] as int) + 1;
        } else if (status == 'Late') {
          item['late'] = (item['late'] as int) + 1;
        }

        final total = item['total'] as int;

        // PRESENT + LATE ARE COUNTED AS ATTENDED.

        final attended = (item['present'] as int) + (item['late'] as int);

        item['percentage'] = total == 0 ? 0.0 : attended * 100 / total;
      }

      // DATE-WISE ATTENDANCE HISTORY.

      final history = records.map((record) {
        final session = sessionMap[record['session_id'].toString()];
        final subjectId = record['subject_id'].toString();

        return <String, dynamic>{
          ...record,
          'subject_code': subjectMap[subjectId] ?? 'Unknown',
          'class_number': session?['class_number'] ?? '-',
          'teacher': session?['teacher'] ?? '-',
        };
      }).toList();

      if (!mounted) return;

      setState(() {
        subjects = subjectList;
        subjectSummaries = stats.values.toList();
        attendanceHistory = history;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => loading = false);
      showMessage('Unable to load attendance: $e');
    }
  }

  // SUBJECT-WISE ATTENDANCE CARD WITHOUT LATE SECTION

  Widget subjectAttendanceCard(Map<String, dynamic> item) {
    final percentage = (item['percentage'] as num).toDouble();

    return Card(
      margin: EdgeInsets.zero,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              item['code'].toString(),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),

            const SizedBox(height: 8),

            Text(
              'Present: ${item['present']}',
              style: const TextStyle(fontSize: 11),
            ),

            Text(
              'Absent: ${item['absent']}',
              style: const TextStyle(fontSize: 11),
            ),

            Text(
              'Total: ${item['total']}',
              style: const TextStyle(fontSize: 11),
            ),

            const SizedBox(height: 7),

            Text(
              '${percentage.toStringAsFixed(1)}%',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: percentage >= 75 ? Colors.green : Colors.red,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // FILTER HISTORY BY SUBJECT

  List<Map<String, dynamic>> get filteredHistory {
    if (selectedSubjectId == null) {
      return attendanceHistory;
    }

    return attendanceHistory.where((record) {
      return record['subject_id'].toString() == selectedSubjectId;
    }).toList();
  }

  // CHANGE SELECTED STUDENT

  void changeStudent() {
    setState(() {
      selectedStudent = null;
      subjects = [];
      attendanceHistory = [];
      subjectSummaries = [];
      selectedSubjectId = null;
    });
  }

  // CLEAR SEARCH

  void clearSearch() {
    searchController.clear();

    setState(() {
      searched = false;
      students = [];
      selectedStudent = null;
      subjects = [];
      attendanceHistory = [];
      subjectSummaries = [];
      selectedSubjectId = null;
    });
  }

  // BUILD SCREEN

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Attendance Search'),
        actions: [
          IconButton(
            tooltip: 'Clear search',
            onPressed: clearSearch,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Search Student',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 10),

                TextField(
                  controller: searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => searchStudents(),
                  decoration: InputDecoration(
                    hintText: 'Enter name or registration number',
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: searchController.clear,
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: loading ? null : searchStudents,
                    icon: const Icon(Icons.search),
                    label: const Text('Search Student'),
                  ),
                ),

                if (loading)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  ),

                // SHOW SEARCH RESULTS ONLY WHEN NO STUDENT IS SELECTED.
                if (searched &&
                    students.isNotEmpty &&
                    selectedStudent == null) ...[
                  const SizedBox(height: 22),

                  Text(
                    'Search Results (${students.length})',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 8),

                  ...students.map((student) {
                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person)),
                        title: Text(
                          student['name'].toString(),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'Roll No: ${student['roll_no']}\n'
                          '${student['semester']} | '
                          '${student['student_group']}',
                        ),
                        isThreeLine: true,
                        trailing: const Icon(Icons.arrow_forward_ios),
                        onTap: loading
                            ? null
                            : () => loadStudentAttendance(student),
                      ),
                    );
                  }),
                ],

                // SELECTED STUDENT DETAILS.
                if (selectedStudent != null && !loading) ...[
                  const Divider(height: 32),

                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Student Details',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                      TextButton.icon(
                        onPressed: changeStudent,
                        icon: const Icon(Icons.people_outline),
                        label: const Text('Change Student'),
                      ),
                    ],
                  ),

                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        radius: 27,
                        child: Icon(Icons.person, size: 30),
                      ),
                      title: Text(
                        selectedStudent!['name'].toString(),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        'Registration/Roll No: '
                        '${selectedStudent!['roll_no']}\n'
                        'Semester: ${selectedStudent!['semester']}\n'
                        'Group: ${selectedStudent!['student_group']}',
                      ),
                      isThreeLine: true,
                    ),
                  ),

                  const SizedBox(height: 22),

                  const Text(
                    'Subject-wise Attendance',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  // THREE SUBJECT CARDS PER ROW.
                  if (subjectSummaries.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'No attendance records found for this student.',
                        ),
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: subjectSummaries.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            mainAxisExtent: 155,
                          ),
                      itemBuilder: (context, index) {
                        return subjectAttendanceCard(subjectSummaries[index]);
                      },
                    ),

                  const SizedBox(height: 24),

                  const Text(
                    'Attendance History',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 10),

                  DropdownButtonFormField<String?>(
                    initialValue: selectedSubjectId,
                    decoration: const InputDecoration(
                      labelText: 'Filter by Subject',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All Subjects'),
                      ),
                      ...subjects.map((subject) {
                        return DropdownMenuItem<String?>(
                          value: subject['id'].toString(),
                          child: Text(subject['code'].toString()),
                        );
                      }),
                    ],
                    onChanged: (value) {
                      setState(() {
                        selectedSubjectId = value;
                      });
                    },
                  ),

                  const SizedBox(height: 10),

                  if (filteredHistory.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('No attendance history available.'),
                    ),

                  ...filteredHistory.map((record) {
                    final rawDate = record['attendance_date']?.toString();

                    final formattedDate = rawDate == null
                        ? '-'
                        : DateFormat('dd-MM-yyyy')
                              .format(DateTime.parse(rawDate));

                    final status = record['status'].toString();

                    final statusColor = status == 'Present'
                        ? Colors.green
                        : status == 'Absent'
                        ? Colors.red
                        : Colors.orange;

                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.calendar_month),
                        title: Text(
                          '${record['subject_code']} - '
                          'Class ${record['class_number']}',
                        ),
                        subtitle: Text(
                          'Date: $formattedDate\n'
                          'Teacher: ${record['teacher']}',
                        ),
                        isThreeLine: true,
                        trailing: Text(
                          status,
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

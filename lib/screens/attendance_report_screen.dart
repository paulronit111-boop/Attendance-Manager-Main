
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:excel/excel.dart' hide Border;

import '../config/supabase_config.dart';

class AttendanceReportScreen extends StatefulWidget {
  const AttendanceReportScreen({super.key});

  @override
  State<AttendanceReportScreen> createState() =>
      _AttendanceReportScreenState();
}

class _AttendanceReportScreenState extends State<AttendanceReportScreen> {
  final supabase = SupabaseConfig.client;

  static const String combinedSemester = '8th Semester / PG 2nd Semester';

  final List<String> semesters = [
    '2nd Semester',
    '4th Semester',
    '6th Semester',
    combinedSemester,
  ];

  final List<String> groups = ['DSC', 'DSM', 'SEC', 'ELE'];

  String? departmentId;

  String? selectedSemester;
  String? selectedGroup;
  Map<String, dynamic>? selectedSubject;

  DateTime startDate =
      DateTime(DateTime.now().year, DateTime.now().month, 1);

  DateTime endDate =
      DateTime(DateTime.now().year, DateTime.now().month + 1, 0);

  List<Map<String, dynamic>> subjects = [];
  List<Map<String, dynamic>> subjectOptions = [];
  List<Map<String, dynamic>> reportData = [];
  List<Map<String, dynamic>> monthlyData = [];
  List<Map<String, dynamic>> reportSessions = [];

  // Stores the number of periods for every class session.
  Map<String, int> reportSessionPeriodCounts = {};

  bool loading = false;
  bool subjectsLoading = false;
  bool reportLoaded = false;
  bool loadingAccess = true;

  bool get isCombinedSemester => selectedSemester == combinedSemester;

  List<String> get selectedSemesters {
    if (isCombinedSemester) {
      return ['8th Semester', 'PG 2nd Semester'];
    }

    return selectedSemester == null ? [] : [selectedSemester!];
  }

  String get academicSession {
    final year = DateTime.now().year;
    return '$year-${year + 1}';
  }

  String get reportMonthLabel =>
      DateFormat('MMMM yyyy').format(startDate);

  @override
  void initState() {
    super.initState();
    loadDepartment();
  }

  Future<void> loadDepartment() async {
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
        throw Exception('Department membership not found.');
      }

      if (membership['role'].toString() != 'admin') {
        throw Exception('Administrator access is required.');
      }

      if (!mounted) return;

      setState(() {
        departmentId = membership['department_id'].toString();
        loadingAccess = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingAccess = false;
      });

      showMessage('Error loading department: $e');
    }
  }

  void clearReport() {
    reportLoaded = false;
    reportData = [];
    monthlyData = [];
    reportSessions = [];
    reportSessionPeriodCounts = {};
  }

  Widget optionTile({
    required String title,
    required bool selected,
    required ValueChanged<bool?> onChanged,
  }) {
    return InkWell(
      onTap: () => onChanged(!selected),
      child: Padding(
        padding: const EdgeInsets.only(
          right: 14,
          top: 4,
          bottom: 4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: selected,
              onChanged: onChanged,
            ),
            Text(title),
          ],
        ),
      ),
    );
  }

  Map<String, dynamic>? findSubject(String code) {
    for (final subject in subjects) {
      if (subject['code'].toString().trim().toLowerCase() ==
          code.trim().toLowerCase()) {
        return subject;
      }
    }

    return null;
  }

  void addGroupedSubject(
    List<Map<String, dynamic>> options,
    String title,
    List<String> codes,
  ) {
    final matched = <Map<String, dynamic>>[];

    for (final code in codes) {
      final subject = findSubject(code);
      if (subject != null) matched.add(subject);
    }

    if (matched.isEmpty) return;

    options.add({
      'title': title,
      'ids': matched
          .map((s) => s['id'].toString())
          .toSet()
          .toList(),
      'semesters': matched
          .map((s) => s['semester'].toString())
          .toSet()
          .toList(),
      'codes': matched
          .map((s) => s['code'].toString())
          .toSet()
          .toList(),
    });
  }

  void buildSubjectOptions() {
    final options = <Map<String, dynamic>>[];

    if (isCombinedSemester) {
      if (selectedGroup == 'DSC') {
        addGroupedSubject(options, 'DSC 451T / DSC 551T', [
          'DSC 451T',
          'DSC 551T',
        ]);

        addGroupedSubject(options, 'DSC 452T / DSC 552T', [
          'DSC 452T',
          'DSC 552T',
        ]);

        addGroupedSubject(options, 'DSC 453T / DSC 553T', [
          'DSC 453T',
          'DSC 553T',
        ]);

        addGroupedSubject(options, 'DSC 454 Lab / DSC 554 Lab', [
          'DSC 454 Lab',
          'DSC 554 Lab',
        ]);
      } else if (selectedGroup == 'DSM') {
        addGroupedSubject(options, 'DSM 451T', ['DSM 451T']);
        addGroupedSubject(options, 'DSM 451 Lab', ['DSM 451 Lab']);
      } else if (selectedGroup == 'ELE') {
        addGroupedSubject(options, 'ELE 551T', ['ELE 551T']);
        addGroupedSubject(options, 'ELE 551 Lab', ['ELE 551 Lab']);
      } else if (selectedGroup == 'SEC') {
        final addedCodes = <String>{};

        for (final subject in subjects) {
          final code = subject['code'].toString().trim();
          final lowerCode = code.toLowerCase();

          if (!lowerCode.startsWith('sec ')) continue;

          if (!lowerCode.endsWith('t') &&
              !lowerCode.contains('lab')) {
            continue;
          }

          if (!addedCodes.add(lowerCode)) continue;

          options.add({
            'title': code,
            'ids': [subject['id'].toString()],
            'semesters': [subject['semester'].toString()],
            'codes': [code],
          });
        }
      }
    } else {
      final prefix = '${selectedGroup!.toLowerCase()} ';
      final addedCodes = <String>{};

      for (final subject in subjects) {
        final code = subject['code'].toString().trim();
        final lowerCode = code.toLowerCase();

        if (!lowerCode.startsWith(prefix)) continue;

        if (!lowerCode.endsWith('t') &&
            !lowerCode.contains('lab')) {
          continue;
        }

        if (!addedCodes.add(lowerCode)) continue;

        options.add({
          'title': code,
          'ids': [subject['id'].toString()],
          'semesters': [subject['semester'].toString()],
          'codes': [code],
        });
      }
    }

    options.sort((a, b) {
      final aLab =
          a['title'].toString().toLowerCase().contains('lab');

      final bLab =
          b['title'].toString().toLowerCase().contains('lab');

      if (aLab != bLab) return aLab ? 1 : -1;

      return a['title'].toString().compareTo(
            b['title'].toString(),
          );
    });

    subjectOptions = options;
  }

  Future<void> loadSubjects() async {
    if (selectedSemester == null ||
        selectedGroup == null ||
        departmentId == null) {
      return;
    }

    setState(() {
      subjectsLoading = true;
      selectedSubject = null;
      subjects = [];
      subjectOptions = [];
      clearReport();
    });

    try {
      var query = supabase
          .from('subjects')
          .select()
          .eq('department_id', departmentId!)
          .inFilter('semester', selectedSemesters);

      if (!isCombinedSemester) {
        query = query.eq('student_group', selectedGroup!);
      }

      final result = await query.order('code');

      if (!mounted) return;

      setState(() {
        subjects = List<Map<String, dynamic>>.from(result);
        buildSubjectOptions();
        subjectsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        subjectsLoading = false;
      });

      showMessage('Unable to load subjects: $e');
    }
  }

  Future<void> chooseMonth() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: startDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Select any date in the required month',
    );

    if (selected == null || !mounted) return;

    setState(() {
      startDate = DateTime(selected.year, selected.month, 1);
      endDate = DateTime(selected.year, selected.month + 1, 0);
      clearReport();
    });
  }

  // Convert every supported database format into P or A.
  // The number of letters displayed is determined by period_count.
  String normalizeStatus(dynamic value) {
    final status = value?.toString().trim().toUpperCase() ?? '';

    if (status == 'PRESENT' ||
        status == 'P' ||
        status == 'PP' ||
        status == 'PPP' ||
        status == 'LATE' ||
        status == 'L' ||
        status.startsWith('P')) {
      return 'P';
    }

    if (status == 'ABSENT' ||
        status == 'A' ||
        status == 'AA' ||
        status == 'AAA' ||
        status.startsWith('A')) {
      return 'A';
    }

    return '';
  }

  Future<void> generateReport() async {
    if (departmentId == null) {
      showMessage('Department information is not available.');
      return;
    }

    if (selectedSemester == null ||
        selectedGroup == null ||
        selectedSubject == null) {
      showMessage('Please select semester, group and subject.');
      return;
    }

    final subjectIds =
        List<String>.from(selectedSubject!['ids']);

    final reportSemesters =
        List<String>.from(selectedSubject!['semesters']);

    if (subjectIds.isEmpty || reportSemesters.isEmpty) {
      showMessage('No matching subject records found.');
      return;
    }

    if (supabase.auth.currentUser == null) {
      showMessage('Please log in again.');
      return;
    }

    setState(() {
      loading = true;
      clearReport();
    });

    try {
      final fromDate =
          DateFormat('yyyy-MM-dd').format(startDate);

      final toDate =
          DateFormat('yyyy-MM-dd').format(endDate);

      final studentResult = await supabase
          .from('students')
          .select()
          .eq('department_id', departmentId!)
          .inFilter('semester', reportSemesters)
          .eq('student_group', selectedGroup!)
          .order('roll_no');

      final students =
          List<Map<String, dynamic>>.from(studentResult);

      // Fetch period_count along with each class session.
      final sessionResult = await supabase
          .from('class_sessions')
          .select(
            'id, class_date, semester, subject_id, teacher, period_count',
          )
          .eq('department_id', departmentId!)
          .inFilter('semester', reportSemesters)
          .inFilter('subject_id', subjectIds)
          .gte('class_date', fromDate)
          .lte('class_date', toDate)
          .order('class_date')
          .order('id');

      final sessions =
          List<Map<String, dynamic>>.from(sessionResult)
              .where((session) {
        final date = DateTime.parse(
          session['class_date'].toString().substring(0, 10),
        );

        return date.weekday != DateTime.sunday;
      }).toList();

      final sessionDateMap = <String, String>{};
      final sessionPeriodCount = <String, int>{};

      final sessionsByDate =
          <String, List<Map<String, dynamic>>>{};

      for (final session in sessions) {
        final sessionId = session['id'].toString();

        final dateString =
            session['class_date'].toString().substring(0, 10);

        sessionDateMap[sessionId] = dateString;

        // Existing sessions default to one period.
        // New sessions use their saved period_count.
        final periodCount =
            (session['period_count'] as num?)?.toInt() ?? 1;

        sessionPeriodCount[sessionId] =
            periodCount.clamp(1, 3).toInt();

        sessionsByDate.putIfAbsent(dateString, () => []);

        sessionsByDate[dateString]!.add(session);
      }

      final sessionColumns = <Map<String, dynamic>>[];

      for (int day = 1; day <= endDate.day; day++) {
        final date =
            DateTime(startDate.year, startDate.month, day);

        final dateKey = DateFormat('yyyy-MM-dd').format(date);

        final dailySessions =
            sessionsByDate[dateKey] ?? [];

        if (date.weekday == DateTime.sunday) {
          sessionColumns.add({
            'id': null,
            'date': date,
            'teacher': '',
            'isSunday': true,
          });
        } else if (dailySessions.isEmpty) {
          sessionColumns.add({
            'id': null,
            'date': date,
            'teacher': '',
            'isSunday': false,
          });
        } else {
          for (final session in dailySessions) {
            sessionColumns.add({
              'id': session['id'].toString(),
              'date': date,
              'teacher': (session['teacher'] ?? '')
                  .toString()
                  .trim()
                  .toUpperCase(),
              'isSunday': false,
            });
          }
        }
      }

      final sessionIds = sessionDateMap.keys.toList();

      List<Map<String, dynamic>> attendanceRecords = [];

      if (sessionIds.isNotEmpty) {
        final attendanceResult = await supabase
            .from('attendance')
            .select('student_id, status, session_id')
            .eq('department_id', departmentId!)
            .inFilter('session_id', sessionIds);

        attendanceRecords =
            List<Map<String, dynamic>>.from(attendanceResult);
      }

      final studentStats =
          <String, Map<String, dynamic>>{};

      for (final student in students) {
        final studentId = student['id'].toString();

        studentStats[studentId] = {
          'student_id': studentId,
          'roll_no': student['roll_no'] ?? '',
          'name': student['name'] ?? '',
          'semester': student['semester'] ?? '',
          'present': 0,
          'absent': 0,
          'total': 0,
          'percentage': 0.0,
          'attendance_by_session': <String, String>{},
        };
      }

      final studentIds = studentStats.keys.toSet();

      final monthly =
          <String, Map<String, dynamic>>{};

      // Process attendance and count individual periods.
      for (final record in attendanceRecords) {
        final studentId = record['student_id']?.toString();

        if (studentId == null ||
            !studentIds.contains(studentId)) {
          continue;
        }

        final sessionId = record['session_id']?.toString();

        if (sessionId == null ||
            !sessionDateMap.containsKey(sessionId)) {
          continue;
        }

        final status = normalizeStatus(record['status']);

        if (status.isEmpty) continue;

        final stats = studentStats[studentId]!;

        final attendanceBySession =
            stats['attendance_by_session'] as Map<String, String>;

        // Store P or A. attendanceMark() expands it using period_count.
        attendanceBySession[sessionId] = status;

        final periodCount = sessionPeriodCount[sessionId] ?? 1;

        if (status == 'P') {
          stats['present'] =
              (stats['present'] as int) + periodCount;
        } else if (status == 'A') {
          stats['absent'] =
              (stats['absent'] as int) + periodCount;
        }

        stats['total'] =
            (stats['total'] as int) + periodCount;

        final date =
            DateTime.parse(sessionDateMap[sessionId]!);

        final monthKey =
            DateFormat('yyyy-MM').format(date);

        final monthLabel =
            DateFormat('MMMM yyyy').format(date);

        monthly.putIfAbsent(
          monthKey,
          () => {
            'month': monthLabel,
            'present': 0,
            'absent': 0,
            'total': 0,
          },
        );

        monthly[monthKey]!['total'] =
            (monthly[monthKey]!['total'] as int) + periodCount;

        if (status == 'P') {
          monthly[monthKey]!['present'] =
              (monthly[monthKey]!['present'] as int) + periodCount;
        } else if (status == 'A') {
          monthly[monthKey]!['absent'] =
              (monthly[monthKey]!['absent'] as int) + periodCount;
        }
      }

      // Total periods held, rather than number of session records.
      final totalClassesHeld = sessionPeriodCount.values.fold(
        0,
        (sum, count) => sum + count,
      );

      for (final stats in studentStats.values) {
        final attended = stats['present'] as int;

        stats['total_classes_held'] = totalClassesHeld;
        stats['total_attended'] = attended;

        stats['percentage'] = totalClassesHeld == 0
            ? 0.0
            : attended * 100 / totalClassesHeld;
      }

      final result = studentStats.values.toList();

      final monthlyResult = monthly.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));

      if (!mounted) return;

      setState(() {
        reportData = result;
        reportSessions = sessionColumns;

        reportSessionPeriodCounts =
            Map<String, int>.from(sessionPeriodCount);

        monthlyData =
            monthlyResult.map((entry) => entry.value).toList();

        loading = false;
        reportLoaded = true;
      });

      if (sessions.isEmpty) {
        showMessage(
          'No class sessions found for this subject and month.',
        );
      } else if (attendanceRecords.isEmpty) {
        showMessage(
          'The class date was found, but no attendance rows were returned. '
          'Check the attendance table and the admin SELECT policy in Supabase.',
        );
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      showMessage('Error generating report: $e');
    }
  }

  // Display PP/AA for two periods and PPP/AAA for three periods.
  String attendanceMark(
    Map<String, dynamic> student,
    String sessionId,
  ) {
    final attendanceBySession =
        student['attendance_by_session'] as Map<String, String>;

    final status = attendanceBySession[sessionId];

    if (status == null || status.isEmpty) return '';

    final periodCount =
        reportSessionPeriodCounts[sessionId] ?? 1;

    return List.filled(
      periodCount.clamp(1, 3),
      status,
    ).join();
  }

  String sundayLetterForSerialNo(int serialNo) {
    const letters = ['S', 'U', 'N', 'D', 'A', 'Y'];

    final position = (serialNo - 1) % 8;

    return position < letters.length
        ? letters[position]
        : '';
  }

  Widget registerHeading() {
    final semesterLabel = selectedSemester ?? '';
    final subjectLabel =
        selectedSubject?['title']?.toString() ?? '';
    final groupLabel = selectedGroup ?? '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black, width: 1.2),
      ),
      child: Column(
        children: [
          const Text(
            'GURUCHARAN UNIVERSITY, SILCHAR',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 3),
          const Text(
            "STUDENTS' ATTENDANCE REGISTER",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Divider(color: Colors.black),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Stream: SCIENCE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Session: $academicSession',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'For the month of $reportMonthLabel',
            style: const TextStyle(fontSize: 11),
          ),
          const SizedBox(height: 5),
          Text(
            'Class: $semesterLabel     '
            'Group: $groupLabel     '
            'Subject: $subjectLabel',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget registerTable() {
    final fixedColumns = <DataColumn>[
      const DataColumn(
        label: SizedBox(
          width: 35,
          child: Text('Sl.\nNo.', textAlign: TextAlign.center),
        ),
      ),
      const DataColumn(
        label: SizedBox(
          width: 90,
          child: Text('Roll No.', textAlign: TextAlign.center),
        ),
      ),
      const DataColumn(
        label: SizedBox(
          width: 170,
          child: Text(
            'NAME OF STUDENT',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ];

    final scrollableColumns = <DataColumn>[
      ...reportSessions.map((session) {
        final isSunday = session['isSunday'] == true;
        final date = session['date'] as DateTime;

        return DataColumn(
          label: SizedBox(
            width: 52,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isSunday
                      ? 'SUNDAY'
                      : session['teacher'].toString(),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: const TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  DateFormat('dd/MM').format(date),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 9),
                ),
              ],
            ),
          ),
        );
      }),
      const DataColumn(
        label: SizedBox(
          width: 65,
          child: Text(
            'Total\nClasses\nHeld',
            textAlign: TextAlign.center,
          ),
        ),
      ),
      const DataColumn(
        label: SizedBox(
          width: 40,
          child: Text('BF', textAlign: TextAlign.center),
        ),
      ),
      const DataColumn(
        label: SizedBox(
          width: 70,
          child: Text(
            'Total\nClasses\nAttended',
            textAlign: TextAlign.center,
          ),
        ),
      ),
      const DataColumn(
        label: SizedBox(
          width: 55,
          child: Text('PC\n(%)', textAlign: TextAlign.center),
        ),
      ),
    ];

    final fixedRows = <DataRow>[];
    final scrollableRows = <DataRow>[];

    for (int i = 0; i < reportData.length; i++) {
      final student = reportData[i];

      fixedRows.add(
        DataRow(
          cells: [
            DataCell(Text('${i + 1}')),
            DataCell(Text(student['roll_no'].toString())),
            DataCell(
              SizedBox(
                width: 170,
                child: Text(
                  student['name'].toString(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9),
                ),
              ),
            ),
          ],
        ),
      );

      final cells = <DataCell>[];

      for (final session in reportSessions) {
        final sessionId = session['id']?.toString();
        final isSunday = session['isSunday'] == true;

        final mark = sessionId == null
            ? ''
            : attendanceMark(student, sessionId);

        cells.add(
          DataCell(
            SizedBox(
              width: 52,
              child: Center(
                child: Text(
                  isSunday
                      ? sundayLetterForSerialNo(i + 1)
                      : mark,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isSunday
                        ? Colors.deepOrange
                        : mark.startsWith('P')
                            ? Colors.green.shade700
                            : mark.startsWith('A')
                                ? Colors.red.shade700
                                : Colors.black,
                  ),
                ),
              ),
            ),
          ),
        );
      }

      cells.addAll([
        DataCell(
          Center(
            child: Text(
              student['total_classes_held'].toString(),
              style: const TextStyle(fontSize: 9),
            ),
          ),
        ),
        const DataCell(
          Center(
            child: Text('—', style: TextStyle(fontSize: 9)),
          ),
        ),
        DataCell(
          Center(
            child: Text(
              student['total_attended'].toString(),
              style: const TextStyle(fontSize: 9),
            ),
          ),
        ),
        DataCell(
          Center(
            child: Text(
              '${(student['percentage'] as num).toStringAsFixed(1)}%',
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ]);

      scrollableRows.add(DataRow(cells: cells));
    }

    const headingStyle = TextStyle(
      fontSize: 9,
      fontWeight: FontWeight.bold,
      color: Colors.black,
    );

    const dataStyle = TextStyle(
      fontSize: 9,
      color: Colors.black,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DataTable(
          border: TableBorder.all(
            color: Colors.black54,
            width: 0.5,
          ),
          headingRowHeight: 50,
          dataRowMinHeight: 34,
          dataRowMaxHeight: 34,
          horizontalMargin: 4,
          columnSpacing: 5,
          headingTextStyle: headingStyle,
          dataTextStyle: dataStyle,
          columns: fixedColumns,
          rows: fixedRows,
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              border: TableBorder.all(
                color: Colors.black54,
                width: 0.5,
              ),
              headingRowHeight: 50,
              dataRowMinHeight: 34,
              dataRowMaxHeight: 34,
              horizontalMargin: 2,
              columnSpacing: 2,
              headingTextStyle: headingStyle,
              dataTextStyle: dataStyle,
              columns: scrollableColumns,
              rows: scrollableRows,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> exportExcel() async {
    if (!reportLoaded || reportData.isEmpty) {
      showMessage('No student data available to export.');
      return;
    }

    try {
      final excel = Excel.createExcel();

      final sheet = excel['Attendance Register'];

      sheet.appendRow([
        TextCellValue('GURUCHARAN UNIVERSITY, SILCHAR'),
      ]);

      sheet.appendRow([
        TextCellValue("STUDENTS' ATTENDANCE REGISTER"),
      ]);

      sheet.appendRow([
        TextCellValue('Stream: SCIENCE'),
        TextCellValue('Session: $academicSession'),
      ]);

      sheet.appendRow([
        TextCellValue('For the month of $reportMonthLabel'),
      ]);

      sheet.appendRow([
        TextCellValue('Class: $selectedSemester'),
        TextCellValue('Group: $selectedGroup'),
        TextCellValue('Subject: ${selectedSubject?['title']}'),
      ]);

      sheet.appendRow([]);

      final header = <CellValue>[
        TextCellValue('Sl. No.'),
        TextCellValue('Roll No.'),
        TextCellValue('NAME OF STUDENT'),
      ];

      for (final session in reportSessions) {
        final isSunday = session['isSunday'] == true;

        final teacher = session['teacher'].toString();

        final date = DateFormat('dd/MM').format(
          session['date'] as DateTime,
        );

        if (isSunday) {
          header.add(TextCellValue('SUNDAY\n$date'));
        } else {
          header.add(
            TextCellValue(
              teacher.isEmpty ? date : '$teacher\n$date',
            ),
          );
        }
      }

      header.addAll([
        TextCellValue('Total Classes Held'),
        TextCellValue('BF'),
        TextCellValue('Total Classes Attended'),
        TextCellValue('PC (%)'),
      ]);

      sheet.appendRow(header);

      for (int i = 0; i < reportData.length; i++) {
        final student = reportData[i];

        final row = <CellValue>[
          IntCellValue(i + 1),
          TextCellValue(student['roll_no'].toString()),
          TextCellValue(student['name'].toString()),
        ];

        for (final session in reportSessions) {
          final sessionId = session['id']?.toString();

          final isSunday = session['isSunday'] == true;

          row.add(
            TextCellValue(
              isSunday
                  ? sundayLetterForSerialNo(i + 1)
                  : sessionId == null
                      ? ''
                      : attendanceMark(student, sessionId),
            ),
          );
        }

        row.addAll([
          IntCellValue(
            student['total_classes_held'] as int,
          ),
          TextCellValue('—'),
          IntCellValue(
            student['total_attended'] as int,
          ),
          DoubleCellValue(
            (student['percentage'] as num).toDouble(),
          ),
        ]);

        sheet.appendRow(row);
      }

      final monthlySheet = excel['Monthly Summary'];

      monthlySheet.appendRow([
        TextCellValue('Month'),
        TextCellValue('Present'),
        TextCellValue('Absent'),
        TextCellValue('Total Entries'),
      ]);

      for (final month in monthlyData) {
        monthlySheet.appendRow([
          TextCellValue(month['month'].toString()),
          IntCellValue(month['present'] as int),
          IntCellValue(month['absent'] as int),
          IntCellValue(month['total'] as int),
        ]);
      }

      excel.delete('Sheet1');

      final fileName =
          'Attendance_Register_'
          '${DateFormat('yyyy_MM').format(startDate)}.xlsx';

      excel.save(fileName: fileName);

      showMessage('Attendance register exported to Excel.');
    } catch (e) {
      showMessage('Excel export failed: $e');
    }
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  int get totalPresent =>
      reportData.fold(
        0,
        (sum, item) => sum + (item['present'] as int),
      );

  int get totalAbsent =>
      reportData.fold(
        0,
        (sum, item) => sum + (item['absent'] as int),
      );

  int get totalEntries =>
      reportData.fold(
        0,
        (sum, item) => sum + (item['total'] as int),
      );

  Widget sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
      ),
    );
  }

  Widget subjectOption(Map<String, dynamic> subject) {
    return optionTile(
      title: subject['title'].toString(),
      selected: selectedSubject == subject,
      onChanged: (checked) {
        if (checked == true) {
          setState(() {
            selectedSubject = subject;
            clearReport();
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loadingAccess) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (departmentId == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Attendance Reports'),
        ),
        body: const Center(
          child: Text(
            'Unable to load department information. '
            'Please log in again or contact the administrator.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final theorySubjects = subjectOptions.where((subject) {
      return !subject['title']
          .toString()
          .toLowerCase()
          .contains('lab');
    }).toList();

    final labSubjects = subjectOptions.where((subject) {
      return subject['title']
          .toString()
          .toLowerCase()
          .contains('lab');
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance Reports'),
        actions: [
          IconButton(
            tooltip: 'Export Excel',
            icon: const Icon(Icons.download),
            onPressed: reportLoaded ? exportExcel : null,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sectionTitle('Select Semester'),

                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: semesters.map((semester) {
                    return optionTile(
                      title: semester,
                      selected: selectedSemester == semester,
                      onChanged: (checked) {
                        if (checked == true) {
                          setState(() {
                            selectedSemester = semester;
                            selectedSubject = null;
                            subjects = [];
                            subjectOptions = [];
                            clearReport();
                          });

                          loadSubjects();
                        }
                      },
                    );
                  }).toList(),
                ),

                const Divider(height: 28),

                sectionTitle('Select Student Group'),

                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: groups.map((group) {
                    return optionTile(
                      title: group,
                      selected: selectedGroup == group,
                      onChanged: (checked) {
                        if (checked == true) {
                          setState(() {
                            selectedGroup = group;
                            selectedSubject = null;
                            subjects = [];
                            subjectOptions = [];
                            clearReport();
                          });

                          loadSubjects();
                        }
                      },
                    );
                  }).toList(),
                ),

                const Divider(height: 28),

                sectionTitle('Select Subject'),

                if (subjectsLoading)
                  const LinearProgressIndicator(),

                if (!subjectsLoading &&
                    selectedSemester != null &&
                    selectedGroup != null) ...[
                  const Text(
                    'Theory Papers',
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                  const SizedBox(height: 6),

                  if (theorySubjects.isEmpty)
                    const Text('No theory papers available.')
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      children: theorySubjects
                          .map(subjectOption)
                          .toList(),
                    ),

                  const SizedBox(height: 14),

                  const Text(
                    'Lab Papers',
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                  const SizedBox(height: 6),

                  if (labSubjects.isEmpty)
                    const Text('No lab papers available.')
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      children: labSubjects
                          .map(subjectOption)
                          .toList(),
                    ),
                ],

                if (selectedSemester == null ||
                    selectedGroup == null)
                  const Text(
                    'Select semester and student group first.',
                  ),

                const Divider(height: 28),

                sectionTitle('Select Month'),

                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: chooseMonth,
                      icon: const Icon(Icons.calendar_month),
                      label: Text(
                        DateFormat('MMMM yyyy').format(startDate),
                      ),
                    ),

                    Text(
                      'Full month: '
                      '${DateFormat('dd/MM/yyyy').format(startDate)} – '
                      '${DateFormat('dd/MM/yyyy').format(endDate)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),

                const Divider(height: 28),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: loading ? null : generateReport,
                    icon: const Icon(Icons.analytics),
                    label: Text(
                      loading
                          ? 'Generating...'
                          : 'Generate Register',
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                      ),
                    ),
                  ),
                ),

                if (loading)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(
                      child: CircularProgressIndicator(),
                    ),
                  ),

                if (reportLoaded) ...[
                  const SizedBox(height: 28),

                  Row(
                    mainAxisAlignment:
                        MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Attendance Register',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text('${reportData.length} students'),
                    ],
                  ),

                  const SizedBox(height: 12),

                  registerHeading(),

                  const SizedBox(height: 8),

                  if (reportSessions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'No dates available for the selected month.',
                      ),
                    )
                  else
                    registerTable(),

                  const SizedBox(height: 16),

                  const Text(
                    'P = Present, A = Absent. PP/AA = two periods; '
                    'PPP/AAA = three periods. SUNDAY = Holiday.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    'BF = Brought Forward (manual carry-forward)',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey,
                    ),
                  ),

                  const SizedBox(height: 20),

                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Wrap(
                        spacing: 24,
                        runSpacing: 12,
                        children: [
                          Text('Present: $totalPresent'),
                          Text('Absent: $totalAbsent'),
                          Text('Total Entries: $totalEntries'),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: exportExcel,
                      icon: const Icon(Icons.file_download),
                      label: const Text(
                        'Export Register to Excel',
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

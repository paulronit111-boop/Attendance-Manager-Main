
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/teacher_photo_service.dart';

import 'students_screen.dart';
import 'attendance_screen.dart';
import 'attendance_report_screen.dart';
import 'class_records_screen.dart';
import 'manage_teachers_screen.dart';
import 'academic_calendar_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? teacherProfile;

  bool loadingProfile = true;
  bool isAdmin = false;

  DateTime currentDateTime = DateTime.now();
  Timer? clockTimer;

  @override
  void initState() {
    super.initState();
    loadTeacherProfile();

    clockTimer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) {
        if (mounted) {
          setState(() {
            currentDateTime = DateTime.now();
          });
        }
      },
    );
  }

  // --------------------------------------------------
  // DATE AND TIME
  // --------------------------------------------------

  String get timeBasedGreeting {
    final hour = currentDateTime.hour;

    if (hour >= 5 && hour < 12) {
      return 'Good Morning';
    } else if (hour >= 12 && hour < 17) {
      return 'Good Afternoon';
    } else {
      return 'Good Evening';
    }
  }

  String get formattedClock {
    final hour = currentDateTime.hour;
    final minute = currentDateTime.minute;
    final second = currentDateTime.second;

    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;

    return '${displayHour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}:'
        '${second.toString().padLeft(2, '0')} $period';
  }

  String get formattedDayAndDate {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];

    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    final day = weekdays[currentDateTime.weekday - 1];
    final month = months[currentDateTime.month - 1];

    return '$day, ${currentDateTime.day} $month ${currentDateTime.year}';
  }

  // --------------------------------------------------
  // LOAD PROFILE
  // --------------------------------------------------

  Future<void> loadTeacherProfile() async {
    try {
      final supabase = Supabase.instance.client;
      final user = supabase.auth.currentUser;

      if (user == null) return;

      final membership = await supabase
          .from('department_members')
          .select('role, teacher_profile_id')
          .eq('user_id', user.id)
          .eq('department_id', TeacherPhotoService.departmentId)
          .maybeSingle();

      if (membership == null) return;

      final role = membership['role']?.toString();
      final profileId =
          membership['teacher_profile_id']?.toString();

      final adminUser = role == 'admin';

      if (mounted) {
        setState(() {
          isAdmin = adminUser;
        });
      }

      if (profileId != null && profileId.isNotEmpty) {
        final profile = await supabase
            .from('teacher_profiles')
            .select('display_name, teacher_code, photo_url')
            .eq('id', profileId)
            .maybeSingle();

        if (mounted && profile != null) {
          setState(() {
            teacherProfile =
                Map<String, dynamic>.from(profile);
          });
        }
      } else if (adminUser && mounted) {
        setState(() {
          teacherProfile = {
            'display_name': 'Administrator',
            'teacher_code': 'ADMIN',
            'photo_url': null,
          };
        });
      }
    } catch (e) {
      debugPrint('PROFILE LOADING ERROR: $e');
    } finally {
      if (mounted) {
        setState(() {
          loadingProfile = false;
        });
      }
    }
  }

  // --------------------------------------------------
  // LOGOUT
  // --------------------------------------------------

  Future<void> logout(BuildContext context) async {
    await Supabase.instance.client.auth.signOut();

    if (!context.mounted) return;

    Navigator.of(context).pushNamedAndRemoveUntil(
      '/',
      (route) => false,
    );
  }

  // --------------------------------------------------
  // PROFILE PHOTO
  // --------------------------------------------------

  Widget profilePhoto(String? photoUrl, {double radius = 36}) {
    if (isAdmin) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Colors.white,
        child: ClipOval(
          child: Image.asset(
            'assets/images/department_logo.png',
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return Icon(
                Icons.school,
                size: radius,
                color: Colors.indigo,
              );
            },
          ),
        ),
      );
    }

    if (photoUrl != null && photoUrl.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Colors.indigo.shade100,
        child: ClipOval(
          child: Image.network(
            photoUrl,
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return Icon(
                Icons.person,
                size: radius,
                color: Colors.indigo,
              );
            },
          ),
        ),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.indigo.shade100,
      child: Icon(
        Icons.person,
        size: radius,
        color: Colors.indigo,
      ),
    );
  }

  // --------------------------------------------------
  // NAVIGATION
  // --------------------------------------------------

  void openScreen(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  // --------------------------------------------------
  // PROFILE INFORMATION
  // --------------------------------------------------

  String get displayName {
    return teacherProfile?['display_name']?.toString() ??
        (isAdmin ? 'Administrator' : 'Teacher');
  }

  String? get photoUrl {
    return teacherProfile?['photo_url']?.toString();
  }

  // --------------------------------------------------
  // WELCOME SECTION
  // --------------------------------------------------

  Widget welcomeSection({required bool desktop}) {
    if (loadingProfile) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(25),
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(desktop ? 26 : 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF1A237E),
            Color(0xFF3949AB),
            Color(0xFF5C6BC0),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.indigo.withValues(alpha: 0.18),
            blurRadius: 15,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: desktop
          ? Row(
              children: [
                profilePhoto(photoUrl, radius: 38),
                const SizedBox(width: 20),

                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$timeBasedGreeting, $displayName',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isAdmin
                            ? 'Administrator'
                            : 'Statistics Department',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 20),

                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.access_time,
                          color: Colors.white70,
                          size: 19,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formattedClock,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      formattedDayAndDate,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    profilePhoto(photoUrl, radius: 29),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            timeBasedGreeting,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Icon(
                      Icons.access_time,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 9),
                    Text(
                      formattedClock,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  formattedDayAndDate,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
    );
  }

  // --------------------------------------------------
  // DASHBOARD CARD
  // --------------------------------------------------

  Widget dashboardCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    required bool desktop,
  }) {
    return Card(
      elevation: 1,
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: Colors.grey.withValues(alpha: 0.15),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(desktop ? 22 : 17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                height: desktop ? 52 : 45,
                width: desktop ? 52 : 45,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  icon,
                  color: color,
                  size: desktop ? 28 : 24,
                ),
              ),

              const SizedBox(height: 17),

              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: desktop ? 16 : 14,
                  color: const Color(0xFF202536),
                ),
              ),

              const SizedBox(height: 6),

              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: desktop ? 13 : 11,
                  color: Colors.blueGrey.shade500,
                  height: 1.4,
                ),
              ),

              const SizedBox(height: 12),

              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(
                    Icons.arrow_forward,
                    color: color,
                    size: 18,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------
  // MENU DATA
  // --------------------------------------------------

  List<_DashboardMenuItem> get menuItems {
    return [
      if (isAdmin)
        _DashboardMenuItem(
          title: 'Manage Students',
          subtitle: 'Add, edit and view students',
          icon: Icons.people_outline,
          color: Colors.blue,
          screen: const StudentsScreen(),
        ),

      _DashboardMenuItem(
        title: 'Mark Attendance',
        subtitle: 'Record daily class attendance',
        icon: Icons.fact_check_outlined,
        color: Colors.green,
        screen: const AttendanceScreen(),
      ),

      _DashboardMenuItem(
        title: 'Academic Calendar',
        subtitle: 'Holidays, vacations, exams and events',
        icon: Icons.calendar_month_outlined,
        color: Colors.deepPurple,
        screen: const AcademicCalendarScreen(),
      ),

      if (isAdmin)
        _DashboardMenuItem(
          title: 'Attendance Reports',
          subtitle: 'View attendance and generate reports',
          icon: Icons.bar_chart,
          color: Colors.orange,
          screen: const AttendanceReportScreen(),
        ),

      _DashboardMenuItem(
        title: 'Class Records',
        subtitle: 'View and manage class records',
        icon: Icons.history,
        color: Colors.purple,
        screen: const ClassRecordsScreen(),
      ),

      if (isAdmin)
        _DashboardMenuItem(
          title: 'Manage Teachers',
          subtitle: 'Manage teacher profiles and photos',
          icon: Icons.manage_accounts_outlined,
          color: Colors.teal,
          screen: const ManageTeachersScreen(),
        ),
    ];
  }

  // --------------------------------------------------
  // SIDEBAR MENU ITEM
  // --------------------------------------------------

  Widget sidebarItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 3,
      ),
      child: Material(
        color: selected
            ? Colors.indigo.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 13,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: selected
                      ? Colors.indigo
                      : Colors.blueGrey.shade600,
                  size: 21,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected
                          ? FontWeight.bold
                          : FontWeight.w500,
                      color: selected
                          ? Colors.indigo
                          : Colors.blueGrey.shade800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------
  // DESKTOP SIDEBAR
  // --------------------------------------------------

  Widget desktopSidebar() {
    return Container(
      width: 255,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 25, 18, 22),
            child: Row(
              children: [
                Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    color: Colors.indigo.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/images/department_logo.png',
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return const Icon(
                          Icons.school,
                          color: Colors.indigo,
                          size: 29,
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Statistics',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Department',
                        style: TextStyle(
                          color: Colors.blueGrey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          const Padding(
            padding: EdgeInsets.fromLTRB(24, 25, 12, 9),
            child: Text(
              'MAIN MENU',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: Colors.blueGrey,
              ),
            ),
          ),

          sidebarItem(
            icon: Icons.dashboard_outlined,
            title: 'Dashboard',
            selected: true,
            onTap: () {},
          ),

          ...menuItems.map(
            (item) => sidebarItem(
              icon: item.icon,
              title: item.title,
              onTap: () => openScreen(context, item.screen),
            ),
          ),

          const Spacer(),

          const Divider(height: 1),

          sidebarItem(
            icon: Icons.logout,
            title: 'Sign Out',
            onTap: () => logout(context),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 20, 20),
            child: Text(
              'Statistics Department\nGurucharan University',
              style: TextStyle(
                color: Colors.blueGrey.shade400,
                fontSize: 10,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------
  // DESKTOP HEADER
  // --------------------------------------------------

  Widget desktopHeader() {
    return Container(
      height: 75,
      padding: const EdgeInsets.symmetric(horizontal: 30),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(
            color: Colors.grey.withValues(alpha: 0.15),
          ),
        ),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Dashboard',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Statistics Department Attendance Management System',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.blueGrey,
                  ),
                ),
              ],
            ),
          ),

          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 9,
            ),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.circle,
                  color: Colors.green,
                  size: 9,
                ),
                const SizedBox(width: 7),
                Text(
                  isAdmin ? 'Administrator' : 'Teacher',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 18),

          IconButton(
            tooltip: 'Logout',
            onPressed: () => logout(context),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------
  // DESKTOP DASHBOARD
  // --------------------------------------------------

  Widget desktopDashboard() {
    return Row(
      children: [
        desktopSidebar(),

        Expanded(
          child: Column(
            children: [
              desktopHeader(),

              Expanded(
                child: Container(
                  color: const Color(0xFFF5F7FB),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(30),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 1250,
                        ),
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            welcomeSection(desktop: true),

                            const SizedBox(height: 32),

                            const Text(
                              'Welcome to Statistics Department',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF202536),
                              ),
                            ),

                            const SizedBox(height: 7),

                            Text(
                              'Manage academic activities and attendance from one place.',
                              style: TextStyle(
                                color: Colors.blueGrey.shade600,
                                fontSize: 14,
                              ),
                            ),

                            const SizedBox(height: 27),

                            const Text(
                              'Quick Access',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            const SizedBox(height: 17),

                            LayoutBuilder(
                              builder: (context, constraints) {
                                final width = constraints.maxWidth;

                                final columns = width >= 1050
                                    ? 3
                                    : width >= 650
                                        ? 2
                                        : 1;

                                return GridView.builder(
                                  shrinkWrap: true,
                                  physics:
                                      const NeverScrollableScrollPhysics(),
                                  itemCount: menuItems.length,
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: columns,
                                    crossAxisSpacing: 18,
                                    mainAxisSpacing: 18,
                                    mainAxisExtent: 185,
                                  ),
                                  itemBuilder: (context, index) {
                                    final item = menuItems[index];

                                    return dashboardCard(
                                      title: item.title,
                                      subtitle: item.subtitle,
                                      icon: item.icon,
                                      color: item.color,
                                      desktop: true,
                                      onTap: () => openScreen(
                                        context,
                                        item.screen,
                                      ),
                                    );
                                  },
                                );
                              },
                            ),

                            const SizedBox(height: 30),

                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius:
                                    BorderRadius.circular(12),
                                border: Border.all(
                                  color: Colors.grey.withValues(
                                    alpha: 0.15,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.school_outlined,
                                    color: Colors.indigo,
                                    size: 27,
                                  ),
                                  const SizedBox(width: 13),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Gurucharan University, Silchar',
                                          style: TextStyle(
                                            fontWeight:
                                                FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          'Statistics Department',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.blueGrey,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    'Academic Dashboard',
                                    style: TextStyle(
                                      color: Colors.blueGrey.shade400,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------
  // MOBILE DASHBOARD
  // --------------------------------------------------

  Widget mobileDashboard() {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text(
          'Statistics Department',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () => logout(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            welcomeSection(desktop: false),

            const SizedBox(height: 25),

            const Text(
              'Welcome to Statistics Department',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 7),

            Text(
              'Manage academic activities and attendance.',
              style: TextStyle(
                color: Colors.blueGrey.shade600,
                fontSize: 13,
              ),
            ),

            const SizedBox(height: 22),

            const Text(
              'Quick Access',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 14),

            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: menuItems.length,
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 165,
              ),
              itemBuilder: (context, index) {
                final item = menuItems[index];

                return dashboardCard(
                  title: item.title,
                  subtitle: item.subtitle,
                  icon: item.icon,
                  color: item.color,
                  desktop: false,
                  onTap: () => openScreen(
                    context,
                    item.screen,
                  ),
                );
              },
            ),

            const SizedBox(height: 25),

            const Center(
              child: Text(
                'Gurucharan University, Silchar\nStatistics Department',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.blueGrey,
                  height: 1.6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------
  // MAIN BUILD
  // --------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 850) {
          return Scaffold(
            backgroundColor: const Color(0xFFF5F7FB),
            body: desktopDashboard(),
          );
        }

        return mobileDashboard();
      },
    );
  }

  @override
  void dispose() {
    clockTimer?.cancel();
    super.dispose();
  }
}

// --------------------------------------------------
// DASHBOARD MENU MODEL
// --------------------------------------------------

class _DashboardMenuItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Widget screen;

  const _DashboardMenuItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.screen,
  });
}

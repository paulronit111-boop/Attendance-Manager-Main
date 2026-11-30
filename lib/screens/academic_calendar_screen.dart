
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../config/supabase_config.dart';

class AcademicCalendarScreen extends StatefulWidget {
  const AcademicCalendarScreen({super.key});

  @override
  State<AcademicCalendarScreen> createState() =>
      _AcademicCalendarScreenState();
}

class _AcademicCalendarScreenState extends State<AcademicCalendarScreen> {
  final supabase = SupabaseConfig.client;

  final titleController = TextEditingController();
  final descriptionController = TextEditingController();

  String? departmentId;
  String? userRole;

  DateTime selectedDate = DateTime.now();
  String selectedType = 'holiday';

  List<Map<String, dynamic>> events = [];

  bool loading = true;
  bool saving = false;

  bool get isAdmin => userRole == 'admin';

  final Map<String, String> eventTypes = {
    'holiday': 'Holiday',
    'vacation': 'Vacation',
    'academic_event': 'Academic Event',
    'exam': 'Examination',
  };

  final Map<String, IconData> eventIcons = {
    'holiday': Icons.celebration,
    'vacation': Icons.beach_access,
    'academic_event': Icons.event,
    'exam': Icons.school,
  };

  final Map<String, Color> eventColors = {
    'holiday': Colors.red,
    'vacation': Colors.orange,
    'academic_event': Colors.blue,
    'exam': Colors.purple,
  };

  String formatDate(DateTime date) {
    return DateFormat('yyyy-MM-dd').format(date);
  }

  String displayDate(String date) {
    try {
      return DateFormat('dd MMM yyyy').format(DateTime.parse(date));
    } catch (_) {
      return date;
    }
  }

  @override
  void initState() {
    super.initState();
    initializeCalendar();
  }

  @override
  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // ============================================================
  // LOAD DEPARTMENT ACCESS
  // ============================================================

  Future<void> initializeCalendar() async {
    setState(() => loading = true);

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Please log in again.');
      }

      // Fetch the department membership of the logged-in user.
      // limit(1) avoids maybeSingle() failing if multiple rows exist.
      final membership = await supabase
          .from('department_members')
          .select('department_id, role')
          .eq('user_id', user.id)
          .limit(1)
          .maybeSingle();

      if (membership == null) {
        throw Exception('Department membership not found.');
      }

      if (!mounted) return;

      setState(() {
        departmentId = membership['department_id'].toString();
        userRole = membership['role'].toString();
      });

      await loadEvents();
    } catch (e) {
      showMessage('Error initializing calendar: $e');
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  // ============================================================
  // LOAD CALENDAR EVENTS
  // ============================================================

  Future<void> loadEvents() async {
    if (departmentId == null) return;

    try {
      final data = await supabase
          .from('academic_calendar')
          .select()
          .eq('department_id', departmentId!)
          .order('event_date', ascending: true);

      if (!mounted) return;

      setState(() {
        events = List<Map<String, dynamic>>.from(data);
      });
    } catch (e) {
      showMessage('Error loading calendar events: $e');
    }
  }

  // ============================================================
  // DATE PICKER
  // ============================================================

  Future<void> pickEventDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (picked != null && mounted) {
      setState(() {
        selectedDate = picked;
      });
    }
  }

  // ============================================================
  // ADD / EDIT EVENT DIALOG
  // ============================================================

  Future<void> showEventDialog({Map<String, dynamic>? event}) async {
    final isEditing = event != null;

    titleController.text = event?['title']?.toString() ?? '';
    descriptionController.text =
        event?['description']?.toString() ?? '';

    selectedType = event?['event_type']?.toString() ?? 'holiday';

    if (!eventTypes.containsKey(selectedType)) {
      selectedType = 'holiday';
    }

    if (event != null) {
      try {
        selectedDate = DateTime.parse(event['event_date'].toString());
      } catch (_) {
        selectedDate = DateTime.now();
      }
    } else {
      selectedDate = DateTime.now();
    }

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(isEditing ? 'Edit Calendar Event' : 'Add Calendar Event'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Event Title',
                        hintText: 'Enter event title',
                        border: OutlineInputBorder(),
                      ),
                    ),

                    const SizedBox(height: 16),

                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      decoration: const InputDecoration(
                        labelText: 'Event Type',
                        border: OutlineInputBorder(),
                      ),
                      items: eventTypes.entries.map((entry) {
                        return DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            selectedType = value;
                          });
                        }
                      },
                    ),

                    const SizedBox(height: 16),

                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: dialogContext,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );

                        if (picked != null) {
                          setDialogState(() {
                            selectedDate = picked;
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_month),
                      label: Text(
                        DateFormat('dd MMM yyyy').format(selectedDate),
                      ),
                    ),

                    const SizedBox(height: 16),

                    TextField(
                      controller: descriptionController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Description (Optional)',
                        hintText: 'Enter additional details',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          await saveEvent(
                            event: event,
                            closeDialog: () {
                              Navigator.pop(dialogContext);
                            },
                          );
                        },
                  child: Text(isEditing ? 'Update' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ============================================================
  // SAVE EVENT
  // ============================================================

  Future<void> saveEvent({
    Map<String, dynamic>? event,
    required VoidCallback closeDialog,
  }) async {
    final title = titleController.text.trim();

    if (title.isEmpty) {
      showMessage('Please enter an event title.');
      return;
    }

    if (departmentId == null) {
      showMessage('Department information is unavailable.');
      return;
    }

    setState(() => saving = true);

    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        throw Exception('Please log in again.');
      }

      final record = {
        'department_id': departmentId,
        'title': title,
        'event_date': formatDate(selectedDate),
        'event_type': selectedType,
        'description': descriptionController.text.trim().isEmpty
            ? null
            : descriptionController.text.trim(),
      };

      if (event == null) {
        await supabase.from('academic_calendar').insert({
          ...record,
          'created_by': user.id,
        });
      } else {
        await supabase
            .from('academic_calendar')
            .update({
              'title': record['title'],
              'event_date': record['event_date'],
              'event_type': record['event_type'],
              'description': record['description'],
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', event['id'].toString())
            .eq('department_id', departmentId!);
      }

      if (!mounted) return;

      closeDialog();

      showMessage(
        event == null
            ? 'Calendar event added successfully.'
            : 'Calendar event updated successfully.',
      );

      await loadEvents();
    } catch (e) {
      showMessage('Error saving event: $e');
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  // ============================================================
  // DELETE EVENT
  // ============================================================

  Future<void> deleteEvent(Map<String, dynamic> event) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Delete Event?'),
          content: Text(
            'Are you sure you want to delete '
            '"${event['title']}"?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirm != true || departmentId == null) return;

    try {
      await supabase
          .from('academic_calendar')
          .delete()
          .eq('id', event['id'].toString())
          .eq('department_id', departmentId!);

      showMessage('Event deleted successfully.');

      await loadEvents();
    } catch (e) {
      showMessage('Error deleting event: $e');
    }
  }

  // ============================================================
  // EVENT CARD
  // ============================================================

  Widget eventCard(Map<String, dynamic> event) {
    final type = event['event_type']?.toString() ?? 'holiday';

    final title = event['title']?.toString() ?? 'Untitled Event';

    final date = event['event_date']?.toString() ?? '';

    final description = event['description']?.toString() ?? '';

    final color = eventColors[type] ?? Colors.grey;

    final icon = eventIcons[type] ?? Icons.event;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(icon, color: color),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    displayDate(date),
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                  const SizedBox(height: 5),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      eventTypes[type] ?? type,
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),

                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(description),
                  ],
                ],
              ),
            ),

            if (isAdmin)
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') {
                    showEventDialog(event: event);
                  } else if (value == 'delete') {
                    deleteEvent(event);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit, size: 18),
                        SizedBox(width: 8),
                        Text('Edit'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete, color: Colors.red, size: 18),
                        SizedBox(width: 8),
                        Text('Delete'),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // MAIN SCREEN
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic Calendar'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: loading ? null : loadEvents,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => showEventDialog(),
              icon: const Icon(Icons.add),
              label: const Text('Add Event'),
            )
          : null,

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : departmentId == null
              ? const Center(
                  child: Text('Department information is unavailable.'),
                )
              : RefreshIndicator(
                  onRefresh: loadEvents,
                  child: events.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 150),
                            Icon(
                              Icons.event_busy,
                              size: 60,
                              color: Colors.grey,
                            ),
                            SizedBox(height: 16),
                            Center(
                              child: Text(
                                'No academic calendar events found.',
                                style: TextStyle(fontSize: 16),
                              ),
                            ),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(
                            16,
                            16,
                            16,
                            90,
                          ),
                          children: [
                            Text(
                              'Academic Calendar Events',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),

                            const SizedBox(height: 5),

                            Text(
                              isAdmin
                                  ? 'You can add, edit and delete events.'
                                  : 'View academic calendar events.',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),

                            const SizedBox(height: 16),

                            ...events.map(eventCard),
                          ],
                        ),
                ),
    );
  }
}

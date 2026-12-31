import 'dart:async';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  await NotificationService.initialize();

  runApp(const VoiceSchedulerApp());
}

class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    try {
      tz_data.initializeTimeZones();
      final timezoneInfo = await FlutterTimezone.getLocalTimezone();

String timezoneName = timezoneInfo.identifier;

if (timezoneName == 'Asia/Calcutta') {
  timezoneName = 'Asia/Kolkata';
}

tz.setLocalLocation(tz.getLocation(timezoneName));

      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      await _plugin.initialize(
        settings: const InitializationSettings(android: androidSettings),
      );

      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('Notification initialization error: $e');
    }
  }

  static Future<bool> scheduleTaskReminder({
    required int id,
    required String title,
    required DateTime reminderDateTime,
  }) async {
    if (reminderDateTime.isBefore(DateTime.now()) ||
        reminderDateTime.isAtSameMomentAs(DateTime.now())) {
      return false;
    }

    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

      // Exact alarm permission is requested when the user saves a reminder.
      final exactAllowed =
          await android?.requestExactAlarmsPermission() ?? false;

      await _plugin.zonedSchedule(
        id: id,
        title: 'Task Reminder',
        body: 'Your task "$title" is coming up.',
        scheduledDate: tz.TZDateTime.from(reminderDateTime, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'task_reminders',
            'Task Reminders',
            channelDescription: 'Reminders for your scheduled tasks',
            importance: Importance.max,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
        ),
        androidScheduleMode: exactAllowed
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return true;
    } catch (e) {
      debugPrint('Could not schedule reminder: $e');
      return false;
    }
  }

  static Future<void> cancelTaskReminder(int id) async {
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      debugPrint('Could not cancel reminder: $e');
    }
  }
}

final ValueNotifier<ThemeMode> schedulerThemeMode =
    ValueNotifier<ThemeMode>(ThemeMode.light);

class VoiceSchedulerApp extends StatelessWidget {
  const VoiceSchedulerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: schedulerThemeMode,
      builder: (context, mode, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Voice Intelligent Scheduler',
          themeMode: mode,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.light,
            scaffoldBackgroundColor: const Color(0xFFF7F8FC),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF5269C7),
              brightness: Brightness.light,
              surface: Colors.white,
            ),
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFFF7F8FC),
              foregroundColor: Color(0xFF202B3C),
              elevation: 0,
            ),
            cardTheme: CardThemeData(
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFFE8EAF2)),
              ),
            ),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF9B8AFB),
              brightness: Brightness.dark,
            ),
            scaffoldBackgroundColor: const Color(0xFF141722),
            cardTheme: CardThemeData(
              color: const Color(0xFF202432),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFF303648)),
              ),
            ),
          ),
          home: const AuthGate(),
        );
      },
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: Color(0xFF080D26),
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasData) return const SchedulerHomePage();
        return const LoginPage();
      },
    );
  }
}

class SchedulerTask {
  SchedulerTask({
    int? id,
    required this.title,
    required this.dateTime,
    this.subtitle = 'Personal task',
    this.priority = 'Medium',
    this.isCompleted = false,
    this.reminderEnabled = true,
    this.reminderMode = 'Custom reminder',
    this.reminderMinutesBefore = 10,
    DateTime? customReminderDateTime,
  })  : id = id ?? DateTime.now().microsecondsSinceEpoch.remainder(2000000000),
        customReminderDateTime =
            customReminderDateTime ?? dateTime.subtract(const Duration(minutes: 10));

  final int id;
  String title;
  DateTime dateTime;
  String subtitle;
  String priority;
  bool isCompleted;
  bool reminderEnabled;
  String reminderMode;
  int reminderMinutesBefore;
  DateTime customReminderDateTime;

  DateTime get reminderDateTime {
    if (reminderMode == 'Before task') {
      return dateTime.subtract(Duration(minutes: reminderMinutesBefore));
    }
    return customReminderDateTime;
  }
}

class SchedulerHomePage extends StatefulWidget {
  const SchedulerHomePage({super.key});

  @override
  State<SchedulerHomePage> createState() => _SchedulerHomePageState();
}

class _SchedulerHomePageState extends State<SchedulerHomePage> {
  int selectedTab = 0;
  DateTime selectedCalendarDate = DateTime.now();
  DateTime visibleCalendarMonth =
      DateTime(DateTime.now().year, DateTime.now().month);

  int currentBackground = 0;
  Timer? backgroundTimer;

  final stt.SpeechToText speech = stt.SpeechToText();
  bool speechEnabled = false;
  String recognizedText = 'Your voice text will appear here';

  final List<String> backgrounds = [
    'assets/backgrounds/bg1.jpg',
    'assets/backgrounds/bg2.jpg',
    'assets/backgrounds/bg3.jpg',
    'assets/backgrounds/bg4.jpg',
    'assets/backgrounds/bg5.jpg',
    'assets/backgrounds/bg6.jpg',
    'assets/backgrounds/bg7.jpg',
  ];

  late List<SchedulerTask> tasks;

  @override
  void initState() {
    super.initState();

    final now = DateTime.now();
    tasks = [
      SchedulerTask(
        title: 'College Classes',
        subtitle: 'Learning & Education',
        dateTime: DateTime(now.year, now.month, now.day, 9),
      ),
      SchedulerTask(
        title: 'DBMS Assignment',
        subtitle: 'Study Session',
        dateTime: DateTime(now.year, now.month, now.day, 14),
      ),
      SchedulerTask(
        title: 'Project Development',
        subtitle: 'Voice Intelligent Scheduler',
        dateTime: DateTime(now.year, now.month, now.day, 17),
      ),
    ];
    sortTasks();

    initializeSpeech();

    backgroundTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (!mounted) return;
      setState(() {
        currentBackground = (currentBackground + 1) % backgrounds.length;
      });
    });
  }

  Future<void> initializeSpeech() async {
    try {
      speechEnabled = await speech.initialize(
        onStatus: (status) {
          debugPrint('Speech status: $status');
          if (mounted) setState(() {});
        },
        onError: (error) {
          debugPrint('Speech error: ${error.errorMsg}');
          if (mounted) {
            setState(() {
              recognizedText = 'Voice error: ${error.errorMsg}';
            });
          }
        },
      );
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Speech initialization error: $e');
    }
  }

  Future<void> startListening() async {
    if (!speechEnabled) await initializeSpeech();

    if (!speechEnabled) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Speech recognition is not available.')),
      );
      return;
    }

    setState(() {
      recognizedText = 'Listening... Speak now!';
    });

    try {
      await speech.listen(
        onResult: (result) {
          if (!mounted) return;
          setState(() {
            recognizedText = result.recognizedWords;
          });
        },
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
      );
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Listening error: $e');
    }
  }

  Future<void> stopListening() async {
    await speech.stop();
    if (mounted) setState(() {});
  }

  void sortTasks() {
    tasks.sort((a, b) {
      if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
      return a.dateTime.compareTo(b.dateTime);
    });
  }

  // Voice sentence se date aur time ka basic estimate nikalta hai.
  Map<String, dynamic> parseVoiceCommand(String sentence) {
    final lower = sentence.toLowerCase().trim();
    final now = DateTime.now();
    DateTime taskDate = DateTime(now.year, now.month, now.day);

    if (lower.contains('tomorrow') || lower.contains('kal')) {
      taskDate = taskDate.add(const Duration(days: 1));
    }

    int hour = 9;
    int minute = 0;
    bool foundTime = false;

    final timeMatch = RegExp(
      r'\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b',
    ).firstMatch(lower);

    if (timeMatch != null) {
      hour = int.parse(timeMatch.group(1)!);
      minute = int.tryParse(timeMatch.group(2) ?? '0') ?? 0;
      final period = timeMatch.group(3);
      if (period == 'pm' && hour < 12) hour += 12;
      if (period == 'am' && hour == 12) hour = 0;
      foundTime = hour <= 23 && minute <= 59;
    } else {
      final twentyFourHourMatch = RegExp(
        r'\b(\d{1,2}):(\d{2})\b',
      ).firstMatch(lower);
      if (twentyFourHourMatch != null) {
        hour = int.parse(twentyFourHourMatch.group(1)!);
        minute = int.parse(twentyFourHourMatch.group(2)!);
        foundTime = hour <= 23 && minute <= 59;
      }
    }

    String title = lower;
    title = title.replaceAll(
      RegExp(r'\b(\d{1,2})(?::\d{2})?\s*(am|pm)\b'),
      ' ',
    );
    title = title.replaceAll(RegExp(r'\b\d{1,2}:\d{2}\b'), ' ');
    title = title.replaceAll(
      RegExp(
        r'\b(tomorrow|today|kal)\b'),
  '',
);
    title = title.replaceAll(RegExp(r'^[,.-]+|[,.-]+$'), '').trim();

    if (title.isEmpty) title = 'New task';

    return {
      'title': title[0].toUpperCase() + title.substring(1),
      'dateTime': DateTime(
        taskDate.year,
        taskDate.month,
        taskDate.day,
        hour,
        minute,
      ),
      'foundTime': foundTime,
    };
  }

  Future<void> createTaskFromVoice() async {
    final text = recognizedText.trim();
    if (text.isEmpty ||
        text == 'Your voice text will appear here' ||
        text == 'Listening... Speak now!') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please speak a task first.')),
      );
      return;
    }

    final parsed = parseVoiceCommand(text);
    await showTaskDialog(
      initialTitle: parsed['title'] as String,
      initialDateTime: parsed['dateTime'] as DateTime,
      fromVoice: true,
      timeWasDetected: parsed['foundTime'] as bool,
    );
  }

  Future<void> showTaskDialog({
    String initialTitle = '',
    DateTime? initialDateTime,
    bool fromVoice = false,
    bool timeWasDetected = true,
    SchedulerTask? editingTask,
  }) async {
    final titleController = TextEditingController(
      text: editingTask?.title ?? initialTitle,
    );
    final now = DateTime.now();
    DateTime selectedDate =
        initialDateTime ?? DateTime(now.year, now.month, now.day);
    final startingDateTime = editingTask?.dateTime ?? initialDateTime;
    if (startingDateTime != null) selectedDate = startingDateTime;
    TimeOfDay selectedTime = startingDateTime != null
        ? TimeOfDay.fromDateTime(startingDateTime)
        : TimeOfDay.fromDateTime(now.add(const Duration(hours: 1)));
    String selectedPriority = editingTask?.priority ?? 'Medium';

    bool reminderEnabled = editingTask?.reminderEnabled ?? true;
    String reminderMode =
        editingTask?.reminderMode ?? 'Custom reminder';
    int reminderMinutesBefore =
        editingTask?.reminderMinutesBefore ?? 10;
    DateTime customReminderDateTime =
        editingTask?.customReminderDateTime ??
            (startingDateTime ?? now.add(const Duration(hours: 1)))
                .subtract(const Duration(minutes: 10));
    TimeOfDay customReminderTime =
        TimeOfDay.fromDateTime(customReminderDateTime);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: Theme.of(context).colorScheme.surface,
              title: Text(
                editingTask != null
                    ? 'Edit Task'
                    : (fromVoice ? 'Confirm Voice Task' : 'Add New Task'),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Task name',
                        hintText: 'e.g. Python practice',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Date'),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: dialogContext,
                          initialDate: selectedDate,
                          firstDate: DateTime(now.year - 1),
                          lastDate: DateTime(now.year + 5),
                          builder: (context, child) => Theme(
                            data: Theme.of(context),
                            child: child!,
                          ),
                        );
                        if (picked != null) {
                          setDialogState(() => selectedDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_month),
                      label: Text(formatDate(selectedDate)),
                    ),
                    const SizedBox(height: 12),
                    const Text('Time'),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: dialogContext,
                          initialTime: selectedTime,
                          builder: (context, child) => Theme(
                            data: Theme.of(context),
                            child: child!,
                          ),
                        );
                        if (picked != null) {
                          setDialogState(() => selectedTime = picked);
                        }
                      },
                      icon: const Icon(Icons.access_time),
                      label: Text(selectedTime.format(dialogContext)),
                    ),
                    const SizedBox(height: 14),
                    const Text('Priority'),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: selectedPriority,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'High', child: Text('High')),
                        DropdownMenuItem(value: 'Medium', child: Text('Medium')),
                        DropdownMenuItem(value: 'Low', child: Text('Low')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedPriority = value);
                        }
                      },
                    ),
                    const SizedBox(height: 18),
                    const Divider(color: Colors.white24),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Task reminder',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text('Get a notification for this task'),
                      value: reminderEnabled,
                      activeColor: Colors.cyanAccent,
                      onChanged: (value) {
                        setDialogState(() => reminderEnabled = value);
                      },
                    ),
                    if (reminderEnabled) ...[
                      const SizedBox(height: 8),
                      const Text('Reminder preference'),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        value: reminderMode,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Custom reminder',
                            child: Text('Custom reminder'),
                          ),
                          DropdownMenuItem(
                            value: 'Before task',
                            child: Text('Before task'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => reminderMode = value);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      if (reminderMode == 'Before task') ...[
                        const Text('Remind me before'),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<int>(
                          value: reminderMinutesBefore,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 5, child: Text('5 minutes')),
                            DropdownMenuItem(value: 10, child: Text('10 minutes')),
                            DropdownMenuItem(value: 15, child: Text('15 minutes')),
                            DropdownMenuItem(value: 30, child: Text('30 minutes')),
                            DropdownMenuItem(value: 60, child: Text('1 hour')),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setDialogState(
                                () => reminderMinutesBefore = value,
                              );
                            }
                          },
                        ),
                      ] else ...[
                        const Text('Custom reminder date'),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final initial = customReminderDateTime.isBefore(now)
                                ? now
                                : customReminderDateTime;
                            final picked = await showDatePicker(
                              context: dialogContext,
                              initialDate: initial,
                              firstDate: DateTime(now.year - 1),
                              lastDate: DateTime(now.year + 5),
                              builder: (context, child) => Theme(
                                data: Theme.of(context),
                                child: child!,
                              ),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                customReminderDateTime = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                  customReminderTime.hour,
                                  customReminderTime.minute,
                                );
                              });
                            }
                          },
                          icon: const Icon(Icons.event),
                          label: Text(formatDate(customReminderDateTime)),
                        ),
                        const SizedBox(height: 8),
                        const Text('Custom reminder time'),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: dialogContext,
                              initialTime: customReminderTime,
                              builder: (context, child) => Theme(
                                data: Theme.of(context),
                                child: child!,
                              ),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                customReminderTime = picked;
                                customReminderDateTime = DateTime(
                                  customReminderDateTime.year,
                                  customReminderDateTime.month,
                                  customReminderDateTime.day,
                                  picked.hour,
                                  picked.minute,
                                );
                              });
                            }
                          },
                          icon: const Icon(Icons.access_time),
                          label: Text(customReminderTime.format(dialogContext)),
                        ),
                      ],
                    ],
                    if (fromVoice && !timeWasDetected) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'Time was not detected. Please select the correct time.',
                        style: TextStyle(
                          color: Colors.orangeAccent,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final title = titleController.text.trim();
                    if (title.isEmpty) return;

                    final taskDateTime = DateTime(
                      selectedDate.year,
                      selectedDate.month,
                      selectedDate.day,
                      selectedTime.hour,
                      selectedTime.minute,
                    );

                    late SchedulerTask savedTask;
                    setState(() {
                      if (editingTask != null) {
                        editingTask
                          ..title = title
                          ..dateTime = taskDateTime
                          ..priority = selectedPriority
                          ..reminderEnabled = reminderEnabled
                          ..reminderMode = reminderMode
                          ..reminderMinutesBefore = reminderMinutesBefore
                          ..customReminderDateTime = customReminderDateTime;
                        savedTask = editingTask;
                      } else {
                        savedTask = SchedulerTask(
                          title: title,
                          subtitle: fromVoice
                              ? 'Created using voice command'
                              : 'Personal task',
                          dateTime: taskDateTime,
                          priority: selectedPriority,
                          reminderEnabled: reminderEnabled,
                          reminderMode: reminderMode,
                          reminderMinutesBefore: reminderMinutesBefore,
                          customReminderDateTime: customReminderDateTime,
                        );
                        tasks.add(savedTask);
                      }
                      sortTasks();
                    });

                    await NotificationService.cancelTaskReminder(savedTask.id);
                    bool reminderScheduled = false;
                    if (reminderEnabled && !savedTask.isCompleted) {
                      reminderScheduled =
                          await NotificationService.scheduleTaskReminder(
                        id: savedTask.id,
                        title: savedTask.title,
                        reminderDateTime: savedTask.reminderDateTime,
                      );
                    }

                    if (!dialogContext.mounted) return;
                    Navigator.pop(dialogContext);
                    if (!mounted) return;

                    String message = editingTask != null
                        ? 'Task updated!'
                        : 'Task added to your schedule!';
                    if (reminderEnabled && !reminderScheduled) {
                      message += ' Reminder time is in the past or permission is unavailable.';
                    } else if (reminderScheduled) {
                      message += ' Reminder scheduled!';
                    } else {
                      message += ' Reminder is off.';
                    }
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      SnackBar(content: Text(message)),
                    );
                  },
                  child: const Text('Save Task'),
                ),
              ],
            );
          },
        );
      },
    );
    titleController.dispose();
  }

  String formatDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selected = DateTime(date.year, date.month, date.day);
    if (selected == today) return 'Today';
    if (selected == today.add(const Duration(days: 1))) return 'Tomorrow';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String formatTime(DateTime dateTime) {
    return TimeOfDay.fromDateTime(dateTime).format(context);
  }

  @override
  void dispose() {
    backgroundTimer?.cancel();
    unawaited(speech.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      buildDashboard(),
      buildCalendarPage(),
      buildTasksPage(),
      buildVoicePage(),
      buildSettingsPage(),
    ];
    return Scaffold(
      body: SafeArea(child: pages[selectedTab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedTab,
        onDestinationSelected: (index) => setState(() => selectedTab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Calendar'),
          NavigationDestination(icon: Icon(Icons.task_alt_outlined), selectedIcon: Icon(Icons.task_alt), label: 'Tasks'),
          NavigationDestination(icon: Icon(Icons.graphic_eq_rounded), selectedIcon: Icon(Icons.graphic_eq), label: 'Voice AI'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
      floatingActionButton: selectedTab == 2 || selectedTab == 0
          ? FloatingActionButton.extended(
              onPressed: () => showTaskDialog(),
              icon: const Icon(Icons.add),
              label: const Text('New task'),
            )
          : null,
    );
  }

  Color get accent => const Color(0xFF5269C7);
  Color get softAccent => const Color(0xFFEDEFFF);

  Widget pageHeader(String eyebrow, String title, {String? subtitle, Widget? action}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(eyebrow.toUpperCase(), style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                const SizedBox(height: 5),
                Text(title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
                if (subtitle != null) ...[
                  const SizedBox(height: 5),
                  Text(subtitle, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                ],
              ],
            ),
          ),
          if (action != null) action,
        ],
      ),
    );
  }

  

Widget buildDashboard() {
  final pending = tasks.where((t) => !t.isCompleted).length;
  final completed = tasks.where((t) => t.isCompleted).length;

  final now = DateTime.now();

  final todayTasks = tasks.where((t) =>
      t.dateTime.year == now.year &&
      t.dateTime.month == now.month &&
      t.dateTime.day == now.day).toList();

  final hour = now.hour;

  final greeting = hour < 12
      ? 'Good morning'
      : (hour < 17 ? 'Good afternoon' : 'Good evening');

  // Get the logged-in user's name from Firebase
  final user = FirebaseAuth.instance.currentUser;
  final displayName = (user?.displayName ?? '').trim();

  final greetingName = displayName.isNotEmpty
      ? displayName.split(' ').first
      : (user?.email?.split('@').first ?? 'there');

  return ListView(
    padding: const EdgeInsets.only(bottom: 24),
    children: [
      pageHeader(
        'VOICE INTELLIGENT SCHEDULER',
        'Hello, $greetingName 👋',
        subtitle: '$greeting! Let’s make today productive.',
        action: IconButton(
          tooltip: 'Settings',
          onPressed: () => setState(() => selectedTab = 4),
          icon: const Icon(Icons.tune_rounded),
        ),
      ),

      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Color(0xFFF0EEFF),
                Color(0xFFEAF3FF)
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(25),
            border: Border.all(color: const Color(0xFFE1E5FA)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'How may I assist you today?',
                      style: TextStyle(
                        color: Color(0xFF263354),
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    width: 62,
                    height: 62,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          Color(0xFFC9B9FF),
                          Color(0xFF8278E8),
                        ],
                      ),
                    ),
                    child: const Icon(
                      Icons.graphic_eq_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Plan your day naturally with your voice assistant.',
                style: TextStyle(
                  color: Color(0xFF68728B),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _quickAction(
                    'Add a task',
                    Icons.add_task,
                    () => showTaskDialog(),
                  ),
                  _quickAction(
                    'Open calendar',
                    Icons.calendar_month,
                    () => setState(() => selectedTab = 1),
                  ),
                  _quickAction(
                    'Set reminder',
                    Icons.notifications_active_outlined,
                    () => showTaskDialog(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () =>
                      setState(() => selectedTab = 3),
                  icon: const Icon(Icons.mic_none_rounded),
                  label: const Text('Talk to Voice AI'),
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),

      Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Row(
          children: [
            Expanded(
              child: _statCard(
                'Pending tasks',
                '$pending',
                Icons.pending_actions,
                const Color(0xFF5269C7),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _statCard(
                'Completed',
                '$completed',
                Icons.check_circle_outline,
                const Color(0xFF299B79),
              ),
            ),
          ],
        ),
      ),

      Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                "Today's schedule",
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TextButton(
              onPressed: () =>
                  setState(() => selectedTab = 2),
              child: const Text('View all'),
            ),
          ],
        ),
      ),

      if (todayTasks.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'No tasks planned for today. Add a task to get started.',
          ),
        )
      else
        ...todayTasks.take(4).map(taskCard),

      Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
        child: const Text(
          'Explore workspace',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),

      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.65,
          children: [
            _featureTile(
              'Calendar',
              'Plan your dates',
              Icons.calendar_month_outlined,
              () => setState(() => selectedTab = 1),
            ),
            _featureTile(
              'Tasks & projects',
              'Stay on track',
              Icons.checklist_rounded,
              () => setState(() => selectedTab = 2),
            ),
            _featureTile(
              'Voice assistant',
              'Speak naturally',
              Icons.graphic_eq_rounded,
              () => setState(() => selectedTab = 3),
            ),
            _featureTile(
              'Settings',
              'Personalize app',
              Icons.settings_outlined,
              () => setState(() => selectedTab = 4),
            ),
          ],
        ),
      ),
    ],
  );
}


  Widget _quickAction(String label, IconData icon, VoidCallback onTap) => ActionChip(
    avatar: Icon(icon, size: 17, color: accent), label: Text(label),
    backgroundColor: Colors.white, side: const BorderSide(color: Color(0xFFDDE2F5)), onPressed: onTap);

  Widget _statCard(String label, String value, IconData icon, Color color) => Card(
    child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
      CircleAvatar(backgroundColor: color.withValues(alpha: .12), child: Icon(icon, color: color, size: 20)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
      ])),
    ])));

  Widget _featureTile(String title, String subtitle, IconData icon, VoidCallback onTap) => Card(
    child: InkWell(borderRadius: BorderRadius.circular(20), onTap: onTap,
      child: Padding(padding: const EdgeInsets.all(13), child: Row(children: [
        Icon(icon, color: accent, size: 25), const SizedBox(width: 9),
        Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
          const SizedBox(height: 3), Text(subtitle, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 10)),
        ])),
        const Icon(Icons.chevron_right, size: 17),
      ]))));

  Widget buildCalendarPage() {
    final first = DateTime(visibleCalendarMonth.year, visibleCalendarMonth.month, 1);
    final days = DateTime(visibleCalendarMonth.year, visibleCalendarMonth.month + 1, 0).day;
    final offset = first.weekday - 1;
    final selectedTasks = tasks.where((t) =>
      t.dateTime.year == selectedCalendarDate.year &&
      t.dateTime.month == selectedCalendarDate.month &&
      t.dateTime.day == selectedCalendarDate.day).toList();
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      pageHeader('PLANNER', 'Calendar', subtitle: 'Your schedule, all in one place.'),
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
        Row(children: [
          IconButton(onPressed: () => setState(() => visibleCalendarMonth = DateTime(visibleCalendarMonth.year, visibleCalendarMonth.month - 1)), icon: const Icon(Icons.chevron_left)),
          Expanded(child: Center(child: Text('${_monthName(visibleCalendarMonth.month)} ${visibleCalendarMonth.year}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)))),
          IconButton(onPressed: () => setState(() => visibleCalendarMonth = DateTime(visibleCalendarMonth.year, visibleCalendarMonth.month + 1)), icon: const Icon(Icons.chevron_right)),
        ]),
        const SizedBox(height: 10),
        Row(children: ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'].map((d) => Expanded(child: Center(child: Text(d, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 11, fontWeight: FontWeight.w700))))).toList()),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          itemCount: offset + days, gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 5, crossAxisSpacing: 5),
          itemBuilder: (context, index) {
            if (index < offset) return const SizedBox();
            final day = index - offset + 1;
            final date = DateTime(visibleCalendarMonth.year, visibleCalendarMonth.month, day);
            final hasTask = tasks.any((t) => t.dateTime.year == date.year && t.dateTime.month == date.month && t.dateTime.day == date.day);
            final selected = date.year == selectedCalendarDate.year && date.month == selectedCalendarDate.month && date.day == selectedCalendarDate.day;
            final today = DateTime.now();
            final isToday = date.year == today.year && date.month == today.month && date.day == today.day;
            return InkWell(borderRadius: BorderRadius.circular(12), onTap: () => setState(() => selectedCalendarDate = date),
              child: Container(decoration: BoxDecoration(color: selected ? accent : (isToday ? accent.withValues(alpha: .09) : Colors.transparent), borderRadius: BorderRadius.circular(12), border: isToday && !selected ? Border.all(color: accent.withValues(alpha: .45)) : null),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('$day', style: TextStyle(color: selected ? Colors.white : null, fontWeight: selected || isToday ? FontWeight.w800 : FontWeight.w500)),
                  const SizedBox(height: 3),
                  if (hasTask) Container(width: 5, height: 5, decoration: BoxDecoration(color: selected ? Colors.white : const Color(0xFF8A78E8), shape: BoxShape.circle)),
                ])));
          },
        ),
      ])))),
      Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 8), child: Row(children: [
        Expanded(child: Text('${selectedCalendarDate.day} ${_monthName(selectedCalendarDate.month)}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
        TextButton(onPressed: () => setState(() { selectedCalendarDate = DateTime.now(); visibleCalendarMonth = DateTime(DateTime.now().year, DateTime.now().month); }), child: const Text('Today')),
      ])),
      if (selectedTasks.isEmpty)
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
          Icon(Icons.event_available_outlined, size: 34, color: Theme.of(context).hintColor),
          const SizedBox(height: 8), const Text('Nothing scheduled for this date'),
          const SizedBox(height: 8), OutlinedButton.icon(onPressed: () => showTaskDialog(initialDateTime: selectedCalendarDate), icon: const Icon(Icons.add), label: const Text('Add task')),
        ]))))
      else ...selectedTasks.map(taskCard),
      if (selectedTasks.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: OutlinedButton.icon(onPressed: () => showTaskDialog(initialDateTime: selectedCalendarDate), icon: const Icon(Icons.add), label: const Text('Add task on this date'))),
    ]);
  }

  String _monthName(int month) => const ['January','February','March','April','May','June','July','August','September','October','November','December'][month - 1];

  Widget buildTasksPage() {
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      pageHeader('WORKSPACE', 'Tasks & Projects', subtitle: 'Organize priorities and keep moving.'),
      Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 8), child: Row(children: [
        Expanded(child: Text('${tasks.where((t) => !t.isCompleted).length} active tasks', style: TextStyle(color: Theme.of(context).hintColor))),
        FilledButton.tonalIcon(onPressed: () => showTaskDialog(), icon: const Icon(Icons.add), label: const Text('Add task')),
      ])),
      if (tasks.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No tasks yet. Add your first task.')))
      else ...tasks.map(taskCard),
    ]);
  }

  Widget buildVoicePage() {
    final listening = speech.isListening;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 28), children: [
      pageHeader('YOUR AI ASSISTANT', 'Voice Assistant', subtitle: 'Speak naturally. Let’s organize your day.'),
      const SizedBox(height: 20),
      Card(child: Padding(padding: const EdgeInsets.all(22), child: Column(children: [
        const Text('How can I help you today?', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 25),
        AnimatedContainer(duration: const Duration(milliseconds: 350), width: listening ? 154 : 138, height: listening ? 154 : 138,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: const RadialGradient(colors: [Color(0xFFE1D9FF), Color(0xFF9B8AEF), Color(0xFF6F7DDB)]), boxShadow: [BoxShadow(color: const Color(0xFF8879E7).withValues(alpha: listening ? .42 : .22), blurRadius: listening ? 38 : 25, spreadRadius: listening ? 8 : 3)]),
          child: Icon(listening ? Icons.graphic_eq_rounded : Icons.auto_awesome_rounded, color: Colors.white, size: 55)),
        const SizedBox(height: 18),
        Text(listening ? 'Listening to you…' : (speechEnabled ? 'Your assistant is ready' : 'Preparing voice recognition…'), style: TextStyle(color: listening ? accent : Theme.of(context).hintColor, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        Icon(Icons.multiline_chart_rounded, size: 35, color: accent.withValues(alpha: .75)),
        const SizedBox(height: 16),
        Container(width: double.infinity, padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: .55), borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('CONVERSATION TRANSCRIPT', style: TextStyle(color: accent, fontSize: 10, letterSpacing: 1.1, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8), Text(recognizedText, style: const TextStyle(fontSize: 14)),
          ])),
        const SizedBox(height: 18),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: listening ? stopListening : startListening,
          icon: Icon(listening ? Icons.stop_rounded : Icons.mic_rounded),
          label: Text(listening ? 'Stop listening' : 'Start speaking'),
          style: FilledButton.styleFrom(backgroundColor: listening ? const Color(0xFFCB5D6A) : accent, padding: const EdgeInsets.symmetric(vertical: 15)),
        )),
        const SizedBox(height: 9),
        SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: listening ? null : createTaskFromVoice, icon: const Icon(Icons.task_alt), label: const Text('Create task from transcript'))),
      ]))),
      const SizedBox(height: 18),
      const Text('Try saying', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      ...['Add DBMS assignment tomorrow at 5 PM','Show my schedule for today','Remind me about my project'].map((v) => Card(child: ListTile(leading: Icon(Icons.lightbulb_outline, color: accent), title: Text(v, style: const TextStyle(fontSize: 13))))),
    ]);
  }

  Widget buildSettingsPage() {
    final dark = schedulerThemeMode.value == ThemeMode.dark;
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      pageHeader('PREFERENCES', 'Settings', subtitle: 'Make the workspace feel right for you.'),
      Padding(padding: const EdgeInsets.all(16), child: Card(child: Column(children: [
        ListTile(leading: const CircleAvatar(child: Icon(Icons.person_outline)), title: Text(FirebaseAuth.instance.currentUser?.email ?? 'Signed in user'), subtitle: const Text('Account')),
        const Divider(height: 1),
        SwitchListTile(
          secondary: Icon(dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined, color: accent),
          title: const Text('Dark theme'), subtitle: const Text('Switch between light and dark appearance'),
          value: dark, onChanged: (value) => schedulerThemeMode.value = value ? ThemeMode.dark : ThemeMode.light,
        ),
        const Divider(height: 1),
        ListTile(leading: Icon(Icons.notifications_active_outlined, color: accent), title: const Text('Reminders'), subtitle: const Text('Custom task reminder settings'), onTap: () => setState(() => selectedTab = 2)),
        const Divider(height: 1),
        ListTile(leading: const Icon(Icons.logout, color: Color(0xFFCB5D6A)), title: const Text('Sign out'), onTap: () async => FirebaseAuth.instance.signOut()),
      ]))),
      const Padding(padding: EdgeInsets.all(20), child: Text('Voice Intelligent Scheduler • Plan smart, live better', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey))),
    ]);
  }


  void toggleTaskCompleted(SchedulerTask task, bool? value) {
    setState(() {
      task.isCompleted = value ?? false;
      sortTasks();
    });

    if (task.isCompleted) {
      unawaited(NotificationService.cancelTaskReminder(task.id));
    } else if (task.reminderEnabled) {
      unawaited(NotificationService.scheduleTaskReminder(
        id: task.id,
        title: task.title,
        reminderDateTime: task.reminderDateTime,
      ));
    }
  }

  void deleteTask(SchedulerTask task) {
    setState(() => tasks.remove(task));
    unawaited(NotificationService.cancelTaskReminder(task.id));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Task deleted.')),
    );
  }

  Color priorityColor(String priority) {
    switch (priority) {
      case 'High':
        return Colors.redAccent;
      case 'Low':
        return Colors.greenAccent;
      default:
        return Colors.orangeAccent;
    }
  }

  Widget taskCard(SchedulerTask task) {
    final theme = Theme.of(context);
    final priority = priorityColor(task.priority);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(children: [
            Checkbox(
              value: task.isCompleted,
              activeColor: accent,
              onChanged: (value) => toggleTaskCompleted(task, value),
            ),
            const SizedBox(width: 4),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(task.title, style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700,
                  decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                  color: task.isCompleted ? theme.disabledColor : theme.colorScheme.onSurface,
                )),
                const SizedBox(height: 5),
                Text('${task.subtitle} • ${formatDate(task.dateTime)} • ${formatTime(task.dateTime)}',
                  style: TextStyle(color: theme.hintColor, fontSize: 11)),
                const SizedBox(height: 7),
                Wrap(spacing: 7, runSpacing: 5, children: [
                  Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(color: priority.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
                    child: Text('${task.priority} priority', style: TextStyle(color: priority, fontSize: 10, fontWeight: FontWeight.w700))),
                  if (task.reminderEnabled)
                    Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: accent.withValues(alpha: .09), borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.notifications_active_outlined, size: 11, color: accent),
                        const SizedBox(width: 4),
                        Text('${formatDate(task.reminderDateTime)} • ${formatTime(task.reminderDateTime)}', style: TextStyle(color: accent, fontSize: 10)),
                      ])),
                ]),
              ],
            )),
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') showTaskDialog(editingTask: task);
                if (value == 'delete') deleteTask(task);
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit task')),
                PopupMenuItem(value: 'delete', child: Text('Delete task')),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool obscurePassword = true;
  bool isLoading = false;
  bool showForm = false;
  bool isSignUp = false;

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void openAuthForm(bool signUp) {
    setState(() {
      isSignUp = signUp;
      showForm = true;
      nameController.clear();
      emailController.clear();
      passwordController.clear();
    });
  }

  Future<void> login() async {
    final name = nameController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name, email and password.')),
      );
      return;
    }

    setState(() => isLoading = true);
    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Name is shown on the login form too. Save it to the profile after
      // successful authentication; Firebase still verifies email + password.
      if ((credential.user?.displayName ?? '').trim().isEmpty) {
        await credential.user?.updateDisplayName(name);
        await credential.user?.reload();
      }
    } on FirebaseAuthException catch (e) {
      String message = 'Login failed. Please try again.';
      if (e.code == 'user-not-found') {
        message = 'No account found. Please choose Sign Up first.';
      } else if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        message = 'Incorrect email or password.';
      } else if (e.code == 'invalid-email') {
        message = 'Please enter a valid email address.';
      } else if (e.code == 'too-many-requests') {
        message = 'Too many attempts. Please try again later.';
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> signUp() async {
    final name = nameController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all three fields.')),
      );
      return;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid email address.')),
      );
      return;
    }
    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password must be at least 6 characters.')),
      );
      return;
    }

    setState(() => isLoading = true);
    try {
      final credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      await credential.user?.updateDisplayName(name);
      await credential.user?.reload();
      // AuthGate opens the scheduler after Firebase creates the account.
    } on FirebaseAuthException catch (e) {
      String message = 'Could not create account. Please try again.';
      if (e.code == 'email-already-in-use') {
        message = 'This email is already registered. Please use Login.';
      } else if (e.code == 'weak-password') {
        message = 'Please choose a stronger password (at least 6 characters).';
      } else if (e.code == 'invalid-email') {
        message = 'Please enter a valid email address.';
      } else if (e.code == 'operation-not-allowed') {
        message = 'Email/Password sign-in is disabled in Firebase Authentication.';
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> resetPassword() async {
    final email = emailController.text.trim();
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your email address first.')),
      );
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password reset email sent. Check your inbox.')),
      );
    } on FirebaseAuthException catch (e) {
      final message = e.code == 'invalid-email'
          ? 'Please enter a valid email address.'
          : 'Could not send reset email. Please try again.';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Something went wrong. Please try again.')),
      );
    }
  }

  Widget _fieldLabel(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
      );

  InputDecoration _decoration(String hint, IconData icon, ThemeData theme) {
    return InputDecoration(
      prefixIcon: Icon(icon),
      hintText: hint,
      filled: true,
      fillColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: .35),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _brand(ThemeData theme) {
    return Column(
      children: [
        Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(25),
            gradient: const LinearGradient(
              colors: [Color(0xFF8F83E8), Color(0xFF5479D2)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF5269C7).withValues(alpha: .22),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 42),
        ),
        const SizedBox(height: 20),
        const Text(
          'VOICE INTELLIGENT SCHEDULER',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            letterSpacing: 1.8,
            fontWeight: FontWeight.w800,
            color: Color(0xFF6476C8),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          showForm ? (isSignUp ? 'Create your account' : 'Welcome back') : 'Plan your day, your way',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 7),
        Text(
          showForm
              ? (isSignUp ? 'Join and organize your day intelligently.' : 'Sign in to continue to your schedule.')
              : 'Your day, organized intelligently.',
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.hintColor, fontSize: 14),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const accent = Color(0xFF5269C7);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _brand(theme),
                  const SizedBox(height: 30),
                  if (!showForm) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Get started',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              height: 52,
                              child: FilledButton(
                                onPressed: () => openAuthForm(false),
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                child: const Text('LOGIN', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 52,
                              child: OutlinedButton(
                                onPressed: () => openAuthForm(true),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: accent,
                                  side: const BorderSide(color: accent),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                child: const Text('SIGN UP', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                IconButton(
                                  tooltip: 'Back',
                                  onPressed: isLoading ? null : () => setState(() => showForm = false),
                                  icon: const Icon(Icons.arrow_back),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    isSignUp ? 'Create a new account' : 'Login to your account',
                                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            _fieldLabel('Name'),
                            TextField(
                              controller: nameController,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              decoration: _decoration('Enter your full name', Icons.person_outline, theme),
                            ),
                            const SizedBox(height: 16),
                            _fieldLabel('Email address'),
                            TextField(
                              controller: emailController,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              textInputAction: TextInputAction.next,
                              decoration: _decoration('Enter your email', Icons.mail_outline, theme),
                            ),
                            const SizedBox(height: 16),
                            _fieldLabel('Password'),
                            TextField(
                              controller: passwordController,
                              obscureText: obscurePassword,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => isSignUp ? signUp() : login(),
                              decoration: _decoration('Enter your password', Icons.lock_outline, theme).copyWith(
                                suffixIcon: IconButton(
                                  onPressed: () => setState(() => obscurePassword = !obscurePassword),
                                  icon: Icon(obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                                ),
                              ),
                            ),
                            if (!isSignUp)
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: isLoading ? null : resetPassword,
                                  child: const Text('Forgot password?'),
                                ),
                              )
                            else
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  'Password must contain at least 6 characters.',
                                  style: TextStyle(color: theme.hintColor, fontSize: 12),
                                ),
                              ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: FilledButton(
                                onPressed: isLoading ? null : (isSignUp ? signUp : login),
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                child: isLoading
                                    ? const SizedBox(
                                        width: 21,
                                        height: 21,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : Text(
                                        isSignUp ? 'CREATE ACCOUNT' : 'LOGIN',
                                        style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Center(
                              child: TextButton(
                                onPressed: isLoading
                                    ? null
                                    : () => openAuthForm(!isSignUp),
                                child: Text(
                                  isSignUp
                                      ? 'Already have an account? Login'
                                      : 'New here? Create an account',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Text(
                    'PLAN SMART  •  LIVE BETTER',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: theme.hintColor,
                      fontSize: 10,
                      letterSpacing: 1.7,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

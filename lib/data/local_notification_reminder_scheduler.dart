import 'dart:async';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminder_scheduler.dart';

/// Only one reminder exists, so it always uses the same notification id
const int _reminderId = 1;

/// Marks taps on the study reminder, as opposed to any other notification
const String _reminderPayload = 'review';

const NotificationDetails _details = NotificationDetails(
  android: AndroidNotificationDetails(
    'study_reminder',
    'Study reminder',
    channelDescription: 'A daily reminder to review your due cards',
    category: AndroidNotificationCategory.reminder,
  ),
  iOS: DarwinNotificationDetails(),
);

/// [ReminderScheduler] backed by flutter_local_notifications. Android timing
/// is inexact, so it needs no exact-alarm permission and may arrive a few
/// minutes late while the phone saves battery
final class LocalNotificationReminderScheduler implements ReminderScheduler {
  LocalNotificationReminderScheduler([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final StreamController<void> _taps = StreamController<void>.broadcast();
  Future<void>? _ready;
  bool _launchChecked = false;

  @override
  Stream<void> get taps => _taps.stream;

  @override
  Future<ReminderPermission> permission() async {
    await _initialize();
    final bool? enabled;
    if (Platform.isAndroid) {
      enabled = await _android?.areNotificationsEnabled();
    } else if (Platform.isIOS) {
      enabled = (await _ios?.checkPermissions())?.isEnabled;
    } else {
      enabled = false;
    }
    return enabled ?? false
        ? ReminderPermission.granted
        : ReminderPermission.denied;
  }

  @override
  Future<ReminderPermission> requestPermission() async {
    await _initialize();
    final bool? granted;
    if (Platform.isAndroid) {
      granted = await _android?.requestNotificationsPermission();
    } else if (Platform.isIOS) {
      granted = await _ios?.requestPermissions(alert: true, sound: true);
    } else {
      granted = false;
    }
    return granted ?? false
        ? ReminderPermission.granted
        : ReminderPermission.denied;
  }

  @override
  Future<void> scheduleDaily(int minutesAfterMidnight) async {
    await _initialize();
    // Wall-clock fields from the device clock; tz.local is the same zone.
    final next = nextReminderAt(DateTime.now(), minutesAfterMidnight);
    await _plugin.zonedSchedule(
      id: _reminderId,
      scheduledDate: tz.TZDateTime(
        tz.local,
        next.year,
        next.month,
        next.day,
        next.hour,
        next.minute,
      ),
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: 'Time to review',
      body: 'A few minutes now keeps your cards ready for the exam.',
      payload: _reminderPayload,
      // Repeats every day at the same local time.
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  @override
  Future<void> cancel() async {
    await _initialize();
    await _plugin.cancel(id: _reminderId);
  }

  @override
  Future<bool> launchedFromReminder() async {
    if (_launchChecked) return false;
    _launchChecked = true;
    await _initialize();
    final details = await _plugin.getNotificationAppLaunchDetails();
    return (details?.didNotificationLaunchApp ?? false) &&
        details?.notificationResponse?.payload == _reminderPayload;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  Future<void> _initialize() => _ready ??= _setUp();

  Future<void> _setUp() async {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(await _localLocation());
    await _plugin.initialize(
      settings: const InitializationSettings(
        // A white status-bar icon (res/drawable/ic_stat_reminder.xml), as
        // Android requires; res/raw/keep.xml keeps it in the release build.
        android: AndroidInitializationSettings('@drawable/ic_stat_reminder'),
        // Permission is asked when the user turns reminders on, not at start.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == _reminderPayload) _taps.add(null);
      },
    );
  }

  /// The device's time zone. If its name is unknown to the time zone
  /// database, a zone with the same current offset keeps the wall-clock time
  /// right until the next daylight-saving change
  Future<tz.Location> _localLocation() async {
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      return tz.getLocation(zone.identifier);
    } on Object {
      final offset = DateTime.now().timeZoneOffset;
      for (final location in tz.timeZoneDatabase.locations.values) {
        if (location.currentTimeZone.offset == offset) return location;
      }
      return tz.UTC;
    }
  }
}

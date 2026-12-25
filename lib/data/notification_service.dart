import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;
import '../models/income_template.dart';
import '../models/transfer_template.dart';
import '../models/income_source.dart';
import '../utils/currency_symbol.dart';
import 'auto_bill_service.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _channelId = 'income_reminders';
  static const _channelName = 'Income Reminders';
  static const _channelDesc = 'Reminders to tap your income buttons';

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    ),
  );

  static const int billIdOffset = 200000;

  static const _billDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'automatic_bills',
      'Automatic bills',
      channelDescription: 'Tells you when an automatic bill is recorded',
      icon: '@mipmap/ic_launcher',
    ),
  );

  static const _urgentBillDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'bills_need_attention',
      'Bills that need attention',
      channelDescription: 'Warns you when an automatic bill could not be paid',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.reminder,
      icon: '@mipmap/ic_launcher',
    ),
  );

  Set<String> _plannedBills = {};
  bool _billPlanLoaded = false;

  /// Swaps the scheduled bill notices for [notices].
  Future<void> replaceBillNotifications(List<PlannedBillNotice> notices) async {
    final now = DateTime.now();
    final wanted = {
      for (final n in notices.where((n) => n.when.isAfter(now)))
        '${n.id}|${n.when.toIso8601String()}|${n.title}|${n.body}': n,
    };
    if (_billPlanLoaded &&
        wanted.length == _plannedBills.length &&
        _plannedBills.containsAll(wanted.keys)) {
      return;
    }
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (pending.id >= billIdOffset && pending.id < testNotificationId) {
        await _plugin.cancel(pending.id);
      }
    }
    for (final n in wanted.values) {
      await _plugin.zonedSchedule(
        n.id,
        n.title,
        n.body,
        _fromDateTime(n.when),
        n.urgent ? _urgentBillDetails : _billDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
    _plannedBills = wanted.keys.toSet();
    _billPlanLoaded = true;
  }

  static const int testNotificationId = 99999999;

  Future<void> init() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
      CurrencyDetector.cachedTimezone = name;
    } catch (_) {}
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    await _plugin.initialize(settings);
    _initialized = true;
  }

  Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  tz.TZDateTime _nextOccurrence(int day) {
    final now = tz.TZDateTime.now(tz.local);
    final lastDayThis = DateTime(now.year, now.month + 1, 0).day;
    final clampedDay = day > lastDayThis ? lastDayThis : day;

    var next = tz.TZDateTime(tz.local, now.year, now.month, clampedDay, 12, 0);
    if (!next.isAfter(now)) {
      final lastDayNext = DateTime(now.year, now.month + 2, 0).day;
      final clampedNext = day > lastDayNext ? lastDayNext : day;
      next = tz.TZDateTime(
        tz.local,
        now.year,
        now.month + 1,
        clampedNext,
        12,
        0,
      );
    }
    return next;
  }

  tz.TZDateTime _nextWeekly(int weekday) {
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, 12, 0);
    while (next.weekday != weekday || !next.isAfter(now)) {
      next = next.add(const Duration(days: 1));
    }
    return next;
  }

  tz.TZDateTime _nextDaily() {
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, 12, 0);
    if (!next.isAfter(now)) {
      next = next.add(const Duration(days: 1));
    }
    return next;
  }

  tz.TZDateTime _fromDateTime(DateTime dt) {
    return tz.TZDateTime.from(dt, tz.local);
  }

  Future<void> scheduleIncomeReminder(IncomeTemplate t) async {
    if (t.id == null || t.reminderDay == null) return;
    if (t.cadence == IncomeCadence.hourly) return;
    await cancelIncomeReminder(t.id!);

    final tz.TZDateTime when;
    final DateTimeComponents repeat;
    switch (t.cadence) {
      case IncomeCadence.daily:
        when = _nextDaily();
        repeat = DateTimeComponents.time;
        break;
      case IncomeCadence.weekly:
        when = _nextWeekly(t.reminderDay!);
        repeat = DateTimeComponents.dayOfWeekAndTime;
        break;
      case IncomeCadence.monthly:
        when = _nextOccurrence(t.reminderDay!);
        repeat = DateTimeComponents.dayOfMonthAndTime;
        break;
      case IncomeCadence.hourly:
        return;
    }

    try {
      await _plugin.zonedSchedule(
        t.id!,
        '${t.icon} ${t.name}',
        'Time to record your income — tap to open Kovira',
        when,
        _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: repeat,
      );
    } catch (e) {
      try {
        await _plugin.zonedSchedule(
          t.id!,
          '${t.icon} ${t.name}',
          'Time to record your income — tap to open Kovira',
          when,
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: repeat,
        );
      } catch (e2) {
        // ignore: empty_catches
      }
    }
  }

  Future<void> snoozeReminder(IncomeTemplate t, int days) async {
    if (t.id == null) return;
    await cancelIncomeReminder(t.id!);
    final when = DateTime.now().add(Duration(days: days));
    final at12 = DateTime(when.year, when.month, when.day, 12, 0);
    try {
      await _plugin.zonedSchedule(
        t.id!,
        '${t.icon} ${t.name}',
        'Snoozed reminder — time to record your income',
        _fromDateTime(at12),
        _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (e) {
      try {
        await _plugin.zonedSchedule(
          t.id!,
          '${t.icon} ${t.name}',
          'Snoozed reminder — time to record your income',
          _fromDateTime(at12),
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } catch (_) {}
    }
  }

  Future<void> cancelIncomeReminder(int templateId) async {
    await _plugin.cancel(templateId);
  }

  static const int _transferIdOffset = 100000;

  int _transferNotifId(int transferTemplateId) =>
      _transferIdOffset + transferTemplateId;

  Future<void> scheduleTransferReminder(
    TransferTemplate t, {
    required IncomeSource fromSrc,
    required IncomeSource toSrc,
  }) async {
    if (t.id == null || t.reminderDay == null) return;
    final notifId = _transferNotifId(t.id!);
    await _plugin.cancel(notifId);
    final title =
        '${fromSrc.icon} → ${toSrc.icon} ${fromSrc.name} → ${toSrc.name}';
    const body = 'Time for your monthly transfer — tap to open Kovira';
    try {
      await _plugin.zonedSchedule(
        notifId,
        title,
        body,
        _nextOccurrence(t.reminderDay!),
        _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
      );
    } catch (e) {
      try {
        await _plugin.zonedSchedule(
          notifId,
          title,
          body,
          _nextOccurrence(t.reminderDay!),
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
        );
      } catch (_) {}
    }
  }

  Future<void> cancelTransferReminder(int templateId) async {
    await _plugin.cancel(_transferNotifId(templateId));
  }

  Future<void> cancelAll() async {
    _billPlanLoaded = false;
    await _plugin.cancelAll();
  }

  Future<String> fireTestNotification() async {
    try {
      await init();
      await requestPermission();
      final granted = await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.areNotificationsEnabled();
      await _plugin.show(
        testNotificationId,
        '🔔 Test notification',
        'If you see this, notifications are working. Tap to dismiss.',
        _details,
      );
      return 'Fired test notification.\nPermission granted: $granted';
    } catch (e) {
      return 'Error: $e';
    }
  }

  Future<String> scheduledReminders() async {
    try {
      await init();
      final pending = await _plugin.pendingNotificationRequests();
      if (pending.isEmpty) return 'No reminders scheduled.';
      return pending
          .map((n) => 'ID ${n.id}: ${n.title} — ${n.body ?? ""}')
          .join('\n');
    } catch (e) {
      return 'Error: $e';
    }
  }
}

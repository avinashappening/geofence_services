import 'dart:async';
import 'dart:developer' as dev;
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geofencing_api/geofencing_api.dart';
import 'package:geofencing_service/service/regions_store.dart';

import '../models/command_data.dart';
import '../models/geofence_state.dart';

@pragma('vm:entry-point')
void startGeofencingService() {
  FlutterForegroundTask.setTaskHandler(GeofencingServiceHandler());
}

class GeofencingServiceHandler extends TaskHandler {
  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  int _notificationId = 0;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // Initialize notifications
    await _initializeNotifications();

    // setup
    Geofencing.instance.setup(allowsMockLocation: true);
    Geofencing.instance
        .addGeofenceStatusChangedListener(_onGeofenceStatusChanged);
    Geofencing.instance.addLocationChangedListener(_onLocationChanged);
    Geofencing.instance.addGeofenceErrorCallbackListener(_onGeofenceError);

    // get regions from share store
    final Set<GeofenceRegion> regions =
        await RegionsStore.instance.getRegions();

    // start geofencing service
    await Geofencing.instance.start(regions: regions);

    // Note: Initial state will be sent when the first location update arrives
    // via the _onLocationChanged callback
  }

  Future<void> _initializeNotifications() async {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (_) {},
    );

    // Create notification channel for Android
    if (Platform.isAndroid) {
      const AndroidNotificationChannel channel = AndroidNotificationChannel(
        'geofence_notifications',
        'Geofence Notifications',
        description: 'Notifications for geofence enter and exit events',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      );

      await _notificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);
    }
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    // not use
  }

  @override
  Future<void> onDestroy(DateTime timestamp) async {
    Geofencing.instance
        .removeGeofenceStatusChangedListener(_onGeofenceStatusChanged);
    Geofencing.instance.removeLocationChangedListener(_onLocationChanged);
    Geofencing.instance.removeGeofenceErrorCallbackListener(_onGeofenceError);
    await Geofencing.instance.stop();
  }

  @override
  void onReceiveData(Object data) {
    if (CommandData.containsCommand(data)) {
      final CommandData commandData = data as CommandData;
      _handleCommandData(commandData);
    }
  }

  void _handleCommandData(CommandData commandData) {
    final Command command = commandData.command;
    final Object? data = commandData.data;
    if (command == Command.addRegion) {
      final regionJson = data as Map<String, dynamic>;
      final region = GeofenceRegion.fromJson(regionJson);
      Geofencing.instance.addRegion(region);
    } else if (command == Command.removeRegionById) {
      final regionId = data as String;
      Geofencing.instance.removeRegionById(regionId);
    } else if (command == Command.clearRegions) {
      Geofencing.instance.clearAllRegions();
    }
  }

  Future<void> _onLocationChanged(Location location) async {
    final GeofenceState geofenceState = GeofenceState(
      regions: Geofencing.instance.regions,
      lastLocation: location,
    );

    // Send data to main isolate.
    FlutterForegroundTask.sendDataToMain(geofenceState.toJson());
  }

  Future<void> _onGeofenceStatusChanged(
    GeofenceRegion geofenceRegion,
    GeofenceStatus geofenceStatus,
    Location location,
  ) async {
    _onLocationChanged(location);

    // Show notification based on geofence status
    await _showGeofenceNotification(geofenceRegion, geofenceStatus);
  }

  Future<void> _showGeofenceNotification(
    GeofenceRegion region,
    GeofenceStatus status,
  ) async {
    String title;
    String body;

    // Determine notification content based on status
    switch (status) {
      case GeofenceStatus.enter:
        title = 'Entered Geofence Region';
        body = 'You entered: ${region.id}';
        break;
      case GeofenceStatus.exit:
        title = 'Exited Geofence Region';
        body = 'You exited: ${region.id}';
        break;
      case GeofenceStatus.dwell:
        title = 'Dwelling in Geofence Region';
        body = 'You are dwelling in: ${region.id}';
        break;
    }

    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'geofence_notifications',
      'Geofence Notifications',
      channelDescription: 'Notifications for geofence enter and exit events',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
      enableVibration: true,
      playSound: true,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notificationsPlugin.show(
      _notificationId++,
      title,
      body,
      notificationDetails,
    );

    dev.log('Geofence notification shown: $title - $body');
  }

  void _onGeofenceError(Object error, StackTrace stackTrace) {
    dev.log('geofence error: $error\n$stackTrace');
  }
}

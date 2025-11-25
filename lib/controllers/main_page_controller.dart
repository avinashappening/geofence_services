import 'package:flutter/material.dart';
import 'package:geofencing_api/geofencing_api.dart';

import '../../models/geofence_state.dart';
import '../../service/geofencing_service.dart';
import '../utils/error_handler_mixin.dart';
import 'base_controller.dart';

class MainPageController extends BaseController with ErrorHandlerMixin {
  final ValueNotifier<GeofenceState?> geofenceStateListenable =
      ValueNotifier(null);

  void _startGeofencingService() async {
    try {
      // dummy regions
      final Set<GeofenceRegion> regions = {
        GeofenceRegion.circular(
          id: 'region_1',
          data: {
            'name': 'Geofence Region',
          },
          center: const LatLng(27.097271, 83.402318),
          radius: 10,
        ),
      };

      // If service is already running, stop it first to ensure clean state
      if (await GeofencingService.instance.isRunningService) {
        await GeofencingService.instance.stop();
        // Wait for the service to fully stop before restarting
        await Future.delayed(const Duration(milliseconds: 1000));
      }

      GeofencingService.instance.start(regions: regions);
    } catch (e, s) {
      handleError(e, s);
    }
  }

  void _onGeofenceStateChanged(GeofenceState state) {
    geofenceStateListenable.value = state;
  }

  @override
  void attach(State state) {
    super.attach(state);
    GeofencingService.instance
        .addGeofenceStateChangedCallback(_onGeofenceStateChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startGeofencingService();
    });
  }

  @override
  void dispose() {
    GeofencingService.instance
        .removeGeofenceStateChangedCallback(_onGeofenceStateChanged);
    geofenceStateListenable.dispose();
    super.dispose();
  }
}

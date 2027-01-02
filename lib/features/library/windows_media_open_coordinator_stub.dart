import 'package:flutter/material.dart';

import '../../core/storage/app_preferences.dart';
import '../servers/session_controller.dart';

class WindowsMediaOpenCoordinator {
  WindowsMediaOpenCoordinator({
    required GlobalKey<NavigatorState> navigatorKey,
    required AppPreferences preferences,
    required SessionController session,
  });

  void initialize() {}

  void dispose() {}
}

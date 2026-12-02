import 'package:flutter/material.dart';

/// Coordinates cross-screen tab jumps and global dialog routing cleanly.
class AppNavigation {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  static final ValueNotifier<int?> homeTabRequest = ValueNotifier<int?>(null);

  static void switchHomeTab(int tabIndex) {
    homeTabRequest.value = tabIndex;
  }
}

import 'package:flutter/foundation.dart';

/// Coordinates cross-screen tab jumps (e.g. returning directly to Home or Story Library).
class AppNavigation {
  static final ValueNotifier<int?> homeTabRequest = ValueNotifier<int?>(null);

  static void switchHomeTab(int tabIndex) {
    homeTabRequest.value = tabIndex;
  }
}

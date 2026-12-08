import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/error_handling.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Before runApp, so even an error while the first frame builds is caught.
  GlobalErrorHandler().install();
  runApp(const ProviderScope(child: MindStackApp()));
}

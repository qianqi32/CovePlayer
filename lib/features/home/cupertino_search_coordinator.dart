import '../../app/cove_motion.dart';

import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_scope.dart';
import '../../core/storage/app_preferences.dart';
import '../servers/session_controller.dart';
import 'cupertino_search_page.dart';

void openCupertinoSearch(
  BuildContext context, {
  required SessionController session,
  required AppPreferences preferences,
  Color? backgroundColor,
  ValueNotifier<CoveCupertinoArtwork>? artwork,
}) {
  Navigator.of(context).push(
    coveCupertinoPageRoute<void>(
      context,
      builder: (_) => CoveCupertinoGeneralScope(
        preferences: preferences,
        notifier: artwork,
        child: CupertinoSearchPage(
          preferences: preferences,
          session: session,
          backgroundColor: backgroundColor,
        ),
      ),
    ),
  );
}

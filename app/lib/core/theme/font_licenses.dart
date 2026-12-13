import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool _registered = false;

/// Unmodified official Cairo file: distribute its copyright and OFL with it.
void registerBundledHeadingLicense() {
  if (_registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() async* {
    final emoji = await rootBundle.loadString(
      'assets/fonts/NOTO-EMOJI-OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(const ['Noto Emoji — Google LLC'], emoji);
    final text = await rootBundle.loadString('assets/fonts/CAIRO-OFL.txt');
    yield LicenseEntryWithLineBreaks(const [
      'Cairo — The Cairo Project Authors',
    ], text);
  });
}

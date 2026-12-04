import 'dart:io';

import 'package:flutter/services.dart';

/// Loads OneVault's bundled fonts so layout tests measure real glyph widths
/// (the default test font draws every glyph as a full em square, which
/// overstates widths). Material icons are loaded too.
Future<void> loadRealFonts() async {
  Future<ByteData> bytes(String path) async =>
      ByteData.sublistView(Uint8List.fromList(await File(path).readAsBytes()));
  const families = {
    'Inter': [
      'assets/fonts/Inter-Regular.ttf',
      'assets/fonts/Inter-Medium.ttf',
      'assets/fonts/Inter-SemiBold.ttf',
    ],
    'JetBrainsMono': [
      'assets/fonts/JetBrainsMono-Regular.ttf',
      'assets/fonts/JetBrainsMono-Medium.ttf',
    ],
    'Doto': ['assets/fonts/Doto.ttf'],
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key);
    for (final f in entry.value) {
      loader.addFont(bytes(f));
    }
    await loader.load();
  }
}

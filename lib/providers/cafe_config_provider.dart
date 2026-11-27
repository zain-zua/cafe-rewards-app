import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/cafe_config.dart';

/// The café this build is for. Set once at startup by `bootstrap()`
/// (via `overrideWithValue`), so screens read the name, colours and
/// loyalty rules from here instead of hardcoding them.
///
/// Deliberately has no default: forgetting to set it fails loudly rather
/// than quietly showing the wrong café.
final cafeConfigProvider = Provider<CafeConfig>(
  (ref) => throw UnimplementedError('cafeConfigProvider was not overridden'),
);

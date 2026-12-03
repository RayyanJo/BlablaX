import 'package:flutter/foundation.dart';

/// Simple, self-contained auth state for routing.
///
/// This lives in its own file (rather than in `app_router.dart`) so the
/// network layer can flip it when a session is unrecoverable (e.g. a
/// refresh-token failure) without importing the router — the router
/// imports feature screens, which import the network layer, so importing
/// the router from the network layer would be a cycle.
///
/// Set `authState.value = true` after a successful login and `false` on
/// logout / unrecoverable session expiry. The router listens to it.
final ValueNotifier<bool> authState = ValueNotifier<bool>(false);

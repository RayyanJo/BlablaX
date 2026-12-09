import 'package:flutter/material.dart';

/// The app-wide [RouteObserver], shared by screens that need to know
/// when they become visible again (e.g. the chat screen re-joining its
/// room when the user comes Back from another chat — reliability
/// round, item 7). Registered on the [GoRouter] in `app_router.dart`;
/// widget tests pass it to their [MaterialApp] via `navigatorObservers`.
final RouteObserver<ModalRoute<void>> routeObserver =
    RouteObserver<ModalRoute<void>>();

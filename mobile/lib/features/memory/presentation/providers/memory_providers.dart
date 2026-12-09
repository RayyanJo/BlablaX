// BlablaX — Conversation Memory providers (Riverpod).
//
// The repository talks to the live backend through the shared live Dio
// (base URL from --dart-define BLABLAX_API_URL, stored access token
// attached). Screens take an optional repository override so widget
// tests can inject a fake without touching the network.

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:blablax/core/network/live_dio.dart';
import '../../data/repositories/memory_repository.dart';

final _memoryDioProvider = Provider<Dio>((ref) {
  return buildLiveDio();
});

final memoryRepositoryProvider = Provider<MemoryRepository>((ref) {
  return MemoryRepositoryImpl(ref.watch(_memoryDioProvider));
});

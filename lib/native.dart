import 'package:flutter/services.dart';

/// Thin wrapper around the Kotlin side (MethodChannel `irecorder/native`).
class Native {
  static const _ch = MethodChannel('irecorder/native');

  static Future<Map<String, dynamic>?> status() => _ch.invokeMapMethod<String, dynamic>('status');

  static Future<T?> call<T>(String method, [Map<String, dynamic>? args]) => _ch.invokeMethod<T>(method, args);
}

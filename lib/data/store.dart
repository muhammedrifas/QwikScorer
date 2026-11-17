import 'dart:convert';
import 'package:flutter/services.dart';

abstract interface class LocalStore {
  Future<String?> read(String key);
  Future<void> change(Map<String,String> writes, List<String> deletes);
  Future<String?> legacy();
}

class AndroidStore implements LocalStore {
  static const channel = MethodChannel('app.crease.scorer/match');
  @override
  Future<String?> read(String key) => channel.invokeMethod<String>('readKey',key);
  @override
  Future<String?> legacy() => channel.invokeMethod<String>('legacy');
  @override
  Future<void> change(Map<String,String> writes, List<String> deletes) =>
      channel.invokeMethod<void>('change',jsonEncode({'writes':writes,'deletes':deletes}));
}

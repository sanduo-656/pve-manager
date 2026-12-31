import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

final preferences = Appearance();

class Appearance extends ChangeNotifier {
  ThemeMode mode = ThemeMode.system;
  bool english = false;
  Future<void> load() async {
    try {
      final db = await SharedPreferences.getInstance();
      mode =
          ThemeMode.values
              .where((m) => m.name == db.getString('appearance.mode'))
              .firstOrNull ??
          ThemeMode.system;
      english = db.getBool('appearance.english') ?? false;
      notifyListeners();
    } on Object {
      return;
    }
  }

  Future<void> change({ThemeMode? theme, bool? en}) async {
    mode = theme ?? mode;
    english = en ?? english;
    notifyListeners();
    try {
      final db = await SharedPreferences.getInstance();
      await db.setString('appearance.mode', mode.name);
      await db.setBool('appearance.english', english);
    } on Object {
      return;
    }
  }
}

class WakeOnLan {
  static bool valid(String mac) => RegExp(
    r'^[a-fA-F0-9]{2}([:-])[a-fA-F0-9]{2}(?:\1[a-fA-F0-9]{2}){4}$',
  ).hasMatch(mac);
  static Uint8List packet(String mac) {
    if (!valid(mac)) throw const FormatException('MAC 地址格式不正确');
    final bytes = mac
        .split(RegExp('[:-]'))
        .map((s) => int.parse(s, radix: 16))
        .toList();
    return Uint8List.fromList([
      ...List.filled(6, 255),
      for (int i = 0; i < 16; i++) ...bytes,
    ]);
  }

  static Future<String?> read(String key) async =>
      (await SharedPreferences.getInstance()).getString('wol.$key');
  static Future<void> save(String key, String mac) async {
    if (!valid(mac)) throw const FormatException('MAC 地址格式不正确');
    if (!await (await SharedPreferences.getInstance()).setString(
      'wol.$key',
      mac.toUpperCase().replaceAll('-', ':'),
    )) {
      throw const FileSystemException();
    }
  }

  static Future<void> send(String mac) async {
    final data = packet(mac);
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    try {
      socket.broadcastEnabled = true;
      if (socket.send(data, InternetAddress('255.255.255.255'), 9) !=
          data.length) {
        throw const SocketException('无法发送唤醒包');
      }
    } finally {
      socket.close();
    }
  }
}

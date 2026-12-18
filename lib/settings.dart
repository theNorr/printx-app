import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App settings, saved on the phone.
class Settings extends ChangeNotifier {
  late SharedPreferences _p;

  String host = '192.168.4.1';
  String printerName = '';
  String cartridge = 'black'; // black | color
  String mode = 'handheld'; // handheld | a4kit
  String density = 'high'; // A4 kit: high | low
  bool trimMargins = true;
  bool dither = true;

  bool get color => cartridge == 'color';
  bool get kit => mode == 'a4kit';
  String? get kitDensity => kit ? density : null;
  bool get configured => _p.getString('host') != null;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    host = _p.getString('host') ?? host;
    printerName = _p.getString('printerName') ?? '';
    cartridge = _p.getString('cartridge') ?? cartridge;
    trimMargins = _p.getBool('trimMargins') ?? true;
    mode = _p.getString('mode') ?? mode;
    density = _p.getString('density') ?? density;
    dither = _p.getBool('dither') ?? true;
  }

  Future<void> setPrinter(String h, String name) async {
    host = h;
    printerName = name;
    await _p.setString('host', h);
    await _p.setString('printerName', name);
    notifyListeners();
  }

  Future<void> setCartridge(String c) async {
    cartridge = c;
    await _p.setString('cartridge', c);
    notifyListeners();
  }

  Future<void> setMode(String m) async {
    mode = m;
    await _p.setString('mode', m);
    notifyListeners();
  }

  Future<void> setDensity(String d) async {
    density = d;
    await _p.setString('density', d);
    notifyListeners();
  }

  Future<void> setTrim(bool v) async {
    trimMargins = v;
    await _p.setBool('trimMargins', v);
    notifyListeners();
  }

  Future<void> setDither(bool v) async {
    dither = v;
    await _p.setBool('dither', v);
    notifyListeners();
  }
}

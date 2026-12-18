// Print X TCP protocol (port 8266). See
// https://github.com/theNorr/printx-liberated/blob/main/docs/protocol.md

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'encoder.dart';

const int kPort = 8266;
const List<int> _hdr = [0x6a, 0xa6, 0xab];

class PrinterException implements Exception {
  final String message;
  PrinterException(this.message);
  @override
  String toString() => message;
}

/// Progress of a print job.
class PrintProgress {
  final int pass; // 1-based swath the user should sweep now
  final int total;
  final bool waitingForSweep;
  PrintProgress(this.pass, this.total, this.waitingForSweep);
}

class PrintXConnection {
  final Socket _socket;
  final List<int> _buf = [];
  final _data = StreamController<void>.broadcast();
  bool _closed = false;
  DateTime _lastHb = DateTime.now();

  PrintXConnection._(this._socket) {
    _socket.listen((d) {
      _buf.addAll(d);
      _data.add(null);
    }, onDone: () {
      _closed = true;
      _data.add(null);
    }, onError: (_) {
      _closed = true;
      _data.add(null);
    });
  }

  static Future<PrintXConnection> connect(String host, {Duration timeout = const Duration(seconds: 5)}) async {
    try {
      final s = await Socket.connect(host, kPort, timeout: timeout);
      s.setOption(SocketOption.tcpNoDelay, true);
      return PrintXConnection._(s);
    } on SocketException catch (e) {
      throw PrinterException('Cannot reach the Print X at $host (${e.osError?.message ?? e.message})');
    }
  }

  Future<void> close() async {
    _closed = true;
    try {
      await _socket.close();
    } catch (_) {}
    _socket.destroy();
  }

  Future<void> _send(List<int> b) async {
    _socket.add(b);
    await _socket.flush();
  }

  Future<void> _cmd(int code, [List<int> extra = const []]) => _send([..._hdr, code, ...extra]);

  int _find(int from) {
    for (var i = from; i + 3 <= _buf.length; i++) {
      if (_buf[i] == 0x6a && _buf[i + 1] == 0xa6 && _buf[i + 2] == 0xab) return i;
    }
    return -1;
  }

  /// Pop one complete frame (bytes after the header).
  List<int>? _pop() {
    final i = _find(0);
    if (i < 0) {
      if (_buf.length > 2) _buf.removeRange(0, _buf.length - 2);
      return null;
    }
    final start = i + 3;
    var end = _find(start);
    if (end < 0) {
      end = _buf.length;
      final n = end - start;
      if (n < 1) return null;
      final code = _buf[start];
      if (code == 0x51 && _buf[end - 1] != 0) return null;
      if (code == 0x5e && n < 9) return null;
      if ((code == 0x4a || code == 0x54 || code == 0x14 || code == 0x18) && n < 2) return null;
    }
    final f = _buf.sublist(start, end);
    _buf.removeRange(0, end);
    return f;
  }

  /// Wait for a frame starting with [code]; sends heartbeats while waiting if [heartbeat].
  Future<List<int>> _wait(int code, Duration timeout, {bool heartbeat = false, bool Function()? cancel}) async {
    final end = DateTime.now().add(timeout);
    while (true) {
      List<int>? f;
      while ((f = _pop()) != null) {
        if (f![0] == code) return f;
      }
      if (_closed) throw PrinterException('The printer closed the connection');
      final now = DateTime.now();
      if (now.isAfter(end)) throw TimeoutException('no reply ${code.toRadixString(16)}');
      if (cancel != null && cancel()) throw _Cancelled();
      if (heartbeat && now.difference(_lastHb) >= const Duration(milliseconds: 1500)) {
        await _cmd(0x51);
        _lastHb = now;
      }
      try {
        await _data.stream.first.timeout(const Duration(milliseconds: 500));
      } on TimeoutException {
        // loop: heartbeat / timeout checks
      }
    }
  }

  /// Ask for the printer's name (EVEBOT_xxxx).
  Future<String> hello() async {
    await _cmd(0x51);
    final f = await _wait(0x51, const Duration(seconds: 3));
    final body = f.sublist(1);
    final z = body.indexOf(0);
    return String.fromCharCodes(z >= 0 ? body.sublist(0, z) : body);
  }

  /// Send all swaths. The printer prints each one while the user sweeps it over the paper.
  /// Returns false if cancelled (the job is then ended cleanly with an empty last swath).
  Future<bool> printSwaths(List<Uint8List> swaths, bool color,
      {int extra = 0, // A4 kit: 1 = high density
      void Function(PrintProgress)? onProgress,
      bool Function()? isCancelled,
      Duration passTimeout = const Duration(minutes: 5)}) async {
    if (swaths.isEmpty) return true;
    final list = [...swaths];
    final padded = list.length == 1;
    if (padded) list.add(color ? blankColor() : blankMono()); // a job must end with an A3 swath
    final total = swaths.length; // what the user has to sweep

    await _cmd(0x5a);
    try {
      await _wait(0x4a, const Duration(seconds: 10));
    } on TimeoutException {
      throw PrinterException('The printer is not ready (busy or in an error state - restart it)');
    }

    final last = list.length - 1;
    final mode = color ? 0x00 : 0x01;
    for (var n = 0; n < list.length; n++) {
      var data = list[n];
      final cancelled = n > 0 && (isCancelled?.call() ?? false);
      if (cancelled) data = color ? blankColor() : blankMono();
      final flag = n == 0 ? 0xa1 : (n == last || cancelled) ? 0xa3 : 0xa2;
      final len = data.length;
      await _cmd(0x54, [(len >> 24) & 255, (len >> 16) & 255, (len >> 8) & 255, len & 255, flag, mode, extra]);
      try {
        await _wait(0x54, const Duration(seconds: 10));
        await _send(data);
        await _wait(0x14, const Duration(seconds: 60));
      } on TimeoutException {
        throw PrinterException('Transfer of strip ${n + 1} failed');
      }
      // the empty end-of-job swath needs no sweep and the printer doesn't confirm it
      final isPad = (padded && n == last) || cancelled;
      if (!isPad) onProgress?.call(PrintProgress(n + 1, total, true));
      _lastHb = DateTime.now();
      try {
        await _wait(0x18, isPad ? const Duration(seconds: 3) : passTimeout, heartbeat: true);
      } on TimeoutException {
        if (flag != 0xa3) throw PrinterException('No sweep for strip ${n + 1} - job stopped');
      }
      if (cancelled) return false;
    }
    return true;
  }
}

class _Cancelled implements Exception {}

/// Is the host up? Connecting to the print port makes the Print X beep, so knock on a
/// closed port instead: "connection refused" also means the host is there.
Future<bool> hostUp(String host) async {
  try {
    final s = await Socket.connect(host, 9, timeout: const Duration(milliseconds: 1500));
    s.destroy();
    return true;
  } on SocketException catch (e) {
    final code = e.osError?.errorCode;
    return code == 111 || code == 61 || code == 10061; // ECONNREFUSED (Linux/Android, BSD, Windows)
  }
}

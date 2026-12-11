// Find Print X printers: the printer's own access point (192.168.4.1) and a scan of the
// local /24 network(s) for port 8266. Note: every connection makes the printer beep, so
// this only runs when the user asks for it.

import 'dart:async';
import 'dart:io';

import 'protocol.dart';

class FoundPrinter {
  final String host;
  final String name;
  FoundPrinter(this.host, this.name);
}

Future<List<String>> _candidates() async {
  final hosts = <String>{'192.168.4.1'};
  for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    for (final a in ni.addresses) {
      if (a.isLoopback) continue;
      final p = a.address.split('.');
      if (p.length != 4) continue;
      for (var i = 1; i < 255; i++) {
        final h = '${p[0]}.${p[1]}.${p[2]}.$i';
        if (h != a.address) hosts.add(h);
      }
    }
  }
  return hosts.toList();
}

/// Scan for printers. [onFound] is called as soon as one answers.
Future<List<FoundPrinter>> discover({void Function(FoundPrinter)? onFound}) async {
  final hosts = await _candidates();
  final found = <FoundPrinter>[];

  // connect + ask for the name in one go (one beep per printer), 64 hosts at a time
  for (var i = 0; i < hosts.length; i += 64) {
    final batch = hosts.sublist(i, i + 64 > hosts.length ? hosts.length : i + 64);
    await Future.wait(batch.map((h) async {
      PrintXConnection? c;
      try {
        c = await PrintXConnection.connect(h, timeout: const Duration(milliseconds: 700));
        final name = await c.hello();
        if (name.startsWith('EVEBOT')) {
          final p = FoundPrinter(h, name);
          found.add(p);
          onFound?.call(p);
        }
      } catch (_) {
      } finally {
        await c?.close();
      }
    }));
  }
  return found;
}

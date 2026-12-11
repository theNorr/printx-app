import 'package:flutter/material.dart';

import '../main.dart';
import '../printer/discovery.dart';
import '../printer/protocol.dart';

class PrinterScreen extends StatefulWidget {
  const PrinterScreen({super.key});
  @override
  State<PrinterScreen> createState() => _PrinterScreenState();
}

class _PrinterScreenState extends State<PrinterScreen> {
  final _host = TextEditingController(text: settings.host);
  final _found = <FoundPrinter>[];
  bool _scanning = false;
  String? _message;

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _found.clear();
      _message = null;
    });
    await discover(onFound: (p) {
      if (mounted) setState(() => _found.add(p));
    });
    if (mounted) {
      setState(() {
        _scanning = false;
        if (_found.isEmpty) _message = 'No Print X found. Is it on, and is the phone on the same network?';
      });
    }
  }

  Future<void> _useManual() async {
    final h = _host.text.trim();
    if (h.isEmpty) return;
    setState(() => _message = 'Connecting to $h...');
    PrintXConnection? c;
    try {
      c = await PrintXConnection.connect(h);
      final name = await c.hello();
      await settings.setPrinter(h, name);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _message = '$e');
    } finally {
      await c?.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Printer')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.icon(
          onPressed: _scanning ? null : _scan,
          icon: _scanning
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.search),
          label: Text(_scanning ? 'Searching...' : 'Find printers'),
        ),
        const SizedBox(height: 6),
        Text('Each Print X that is found beeps once.',
            textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
        const SizedBox(height: 12),
        for (final p in _found)
          Card(
            child: ListTile(
              leading: const Icon(Icons.print_rounded),
              title: Text(p.name),
              subtitle: Text(p.host == '192.168.4.1' ? '${p.host} (printer\'s own Wi-Fi)' : p.host),
              trailing: settings.host == p.host ? Icon(Icons.check_circle, color: cs.primary) : null,
              onTap: () async {
                await settings.setPrinter(p.host, p.name);
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ),
        const SizedBox(height: 16),
        Text('Or enter the address', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _host,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(border: OutlineInputBorder(), hintText: '192.168.1.55'),
              onSubmitted: (_) => _useManual(),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(onPressed: _useManual, child: const Text('Use')),
        ]),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () {
            _host.text = '192.168.4.1';
            _useManual();
          },
          child: const Text('Use the printer\'s own Wi-Fi (EVEBOT_xxxx, 192.168.4.1)'),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_message!, style: TextStyle(color: cs.error)),
          ),
        const SizedBox(height: 24),
        Text(
          'On its own Wi-Fi the printer is always 192.168.4.1 (password 12345678). '
          'To use it on your home network, flash the patch from printx-firmware.',
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
        ),
      ]),
    );
  }
}

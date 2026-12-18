import 'package:flutter/material.dart';

import '../printer/encoder.dart';
import '../printer/protocol.dart';

Future<void> showPrintSheet(BuildContext context, String host, RenderResult r) {
  return showModalBottomSheet(
    context: context,
    isDismissible: false,
    enableDrag: false,
    showDragHandle: false,
    builder: (_) => _PrintSheet(host: host, result: r),
  );
}

class _PrintSheet extends StatefulWidget {
  final String host;
  final RenderResult result;
  const _PrintSheet({required this.host, required this.result});
  @override
  State<_PrintSheet> createState() => _PrintSheetState();
}

enum _State { connecting, printing, done, cancelled, failed }

class _PrintSheetState extends State<_PrintSheet> {
  _State _state = _State.connecting;
  int _pass = 0, _total = 0;
  String _error = '';
  bool _cancel = false;

  @override
  void initState() {
    super.initState();
    _print();
  }

  Future<void> _print() async {
    PrintXConnection? c;
    try {
      c = await PrintXConnection.connect(widget.host);
      if (!mounted) return;
      setState(() => _state = _State.printing);
      final ok = await c.printSwaths(
        widget.result.swaths,
        widget.result.color,
        extra: widget.result.extra,
        onProgress: (p) {
          if (mounted) setState(() {
            _pass = p.pass;
            _total = p.total;
          });
        },
        isCancelled: () => _cancel,
      );
      if (mounted) setState(() => _state = ok ? _State.done : _State.cancelled);
    } catch (e) {
      if (mounted) setState(() {
        _state = _State.failed;
        _error = '$e';
      });
    } finally {
      await c?.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final finished = _state == _State.done || _state == _State.cancelled || _state == _State.failed;
    // with a colour job the first strip is the printer's blank lead-in
    final leadIn = widget.result.color && _pass == 1;
    final kit = widget.result.kit != null;

    Widget body;
    switch (_state) {
      case _State.connecting:
        body = Column(children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text('Connecting to ${widget.host}...', style: t.titleMedium),
        ]);
      case _State.printing:
        body = Column(children: [
          Text(_total == 0 ? 'Sending...' : (kit ? 'Printing strip $_pass of $_total' : 'Sweep strip $_pass of $_total'),
              style: t.headlineSmall),
          const SizedBox(height: 6),
          Text(
            kit
                ? 'The A4 kit moves the printer and feeds the paper by itself.'
                : leadIn
                    ? 'First a short empty pass - sweep once to start.'
                    : 'Hold the Print X flat on the paper and sweep it once.',
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          LinearProgressIndicator(
            value: _total == 0 ? null : (_pass - 1) / _total,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
          ),
        ]);
      case _State.done:
        body = Column(children: [
          Icon(Icons.check_circle_rounded, size: 56, color: cs.primary),
          const SizedBox(height: 12),
          Text('Done', style: t.headlineSmall),
        ]);
      case _State.cancelled:
        body = Column(children: [
          Icon(Icons.cancel_outlined, size: 56, color: cs.outline),
          const SizedBox(height: 12),
          Text('Cancelled', style: t.headlineSmall),
        ]);
      case _State.failed:
        body = Column(children: [
          Icon(Icons.error_outline_rounded, size: 56, color: cs.error),
          const SizedBox(height: 12),
          Text('Printing failed', style: t.headlineSmall),
          const SizedBox(height: 6),
          Text(_error, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
        ]);
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          body,
          const SizedBox(height: 24),
          if (finished)
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))
          else
            TextButton(
              onPressed: _cancel || _state != _State.printing ? null : () => setState(() => _cancel = true),
              child: Text(_cancel ? 'Cancelling after this strip...' : 'Cancel'),
            ),
        ]),
      ),
    );
  }
}

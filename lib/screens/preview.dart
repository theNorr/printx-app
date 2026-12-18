import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../main.dart';
import '../printer/encoder.dart';
import 'print_sheet.dart';

/// Shows exactly what will be printed (after scaling and dithering) and the Print button.
class PrintPreview extends StatefulWidget {
  final RenderJob? job;
  const PrintPreview({super.key, required this.job});
  @override
  State<PrintPreview> createState() => _PrintPreviewState();
}

class _PrintPreviewState extends State<PrintPreview> {
  RenderResult? _result;
  ui.Image? _image;
  bool _busy = false;
  RenderJob? _pending;
  Timer? _debounce;

  @override
  void didUpdateWidget(PrintPreview old) {
    super.didUpdateWidget(old);
    if (widget.job != old.job) _schedule();
  }

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      _pending = widget.job;
      _run();
    });
  }

  Future<void> _run() async {
    if (_busy || _pending == null) return;
    final job = _pending!;
    _pending = null;
    setState(() => _busy = true);
    final r = await compute(render, job);
    ui.Image? img;
    if (r.cols > 0) {
      final c = Completer<ui.Image>();
      ui.decodeImageFromPixels(r.previewRgba, r.cols, r.rows, ui.PixelFormat.rgba8888, c.complete);
      img = await c.future;
    }
    if (!mounted) return;
    setState(() {
      _result = r;
      _image = img;
      _busy = false;
    });
    if (_pending != null) _run();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = _result;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        constraints: const BoxConstraints(minHeight: 140, maxHeight: 360),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.outlineVariant),
        ),
        padding: const EdgeInsets.all(12),
        child: Stack(alignment: Alignment.center, children: [
          if (_image != null && r != null)
            AspectRatio(
              // printer pixels are not square: columns at 214 dpi, rows at 305/341 dpi
              aspectRatio: (r.cols / r.hdpi) / (r.rows / r.vdpi),
              child: RawImage(image: _image, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
            )
          else if (!_busy)
            Text('Nothing to print', style: TextStyle(color: Colors.grey.shade600)),
          if (_busy) const CircularProgressIndicator(),
        ]),
      ),
      const SizedBox(height: 8),
      if (r != null && r.cols > 0)
        Text(
          '${r.widthMm.toStringAsFixed(0)} × ${r.heightMm.toStringAsFixed(0)} mm · '
          '${r.swaths.length} ${r.kit != null ? 'strips' : (r.swaths.length == 1 ? 'sweep' : 'sweeps')} · '
          '${r.kit != null ? 'A4 kit, ${r.kit} density' : (r.color ? 'colour' : 'black')}',
          textAlign: TextAlign.center,
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
      const SizedBox(height: 12),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: (r == null || r.swaths.isEmpty || _busy)
            ? null
            : () => showPrintSheet(context, settings.host, r),
        icon: const Icon(Icons.print_rounded),
        label: const Text('Print'),
      ),
    ]);
  }
}

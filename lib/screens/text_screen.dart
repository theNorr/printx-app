import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../main.dart';
import '../printer/encoder.dart';
import 'preview.dart';

const double _pxPerMm = 8.0; // render text at 8 px/mm (~203 dpi), then scale to the printer

class TextScreen extends StatefulWidget {
  final String initialText;
  const TextScreen({super.key, this.initialText = ''});
  @override
  State<TextScreen> createState() => _TextScreenState();
}

class _TextScreenState extends State<TextScreen> {
  late final TextEditingController _text = TextEditingController(text: widget.initialText);
  double _heightMm = 8;
  bool _bold = true;
  bool _frame = false;
  TextAlign _align = TextAlign.left;
  RenderJob? _job;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _text.addListener(_update);
    settings.addListener(_update);
    _update();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    settings.removeListener(_update);
    _text.dispose();
    super.dispose();
  }

  void _update() {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), _renderText);
  }

  Future<void> _renderText() async {
    final text = _text.text.trimRight();
    if (text.isEmpty) {
      if (mounted) setState(() => _job = null);
      return;
    }
    final fontPx = _heightMm * _pxPerMm;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.black,
          fontSize: fontPx,
          height: 1.15,
          fontWeight: _bold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      textAlign: _align,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: kMaxMm * _pxPerMm - 4 * _pxPerMm);

    final pad = (_frame ? 3.0 : 1.0) * _pxPerMm;
    final w = (tp.width + 2 * pad).ceil(), h = (tp.height + 2 * pad).ceil();
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = Colors.white);
    tp.paint(canvas, Offset(pad, pad));
    if (_frame) {
      final stroke = 0.6 * _pxPerMm;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(stroke / 2, stroke / 2, w - stroke, h - stroke),
            Radius.circular(1.5 * _pxPerMm)),
        Paint()
          ..color = Colors.black
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
    }
    final image = await rec.endRecording().toImage(w, h);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (bytes == null || !mounted) return;
    setState(() {
      _job = RenderJob(Uint8List.view(bytes.buffer), w, h,
          color: settings.color, widthMm: w / _pxPerMm, trim: !_frame, dither: false, kit: settings.kitDensity);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Text & labels')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _text,
          maxLines: null,
          minLines: 2,
          autofocus: widget.initialText.isEmpty,
          decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Type your text'),
        ),
        const SizedBox(height: 16),
        Text('Letter height: ${_heightMm.toStringAsFixed(0)} mm', style: Theme.of(context).textTheme.titleSmall),
        Slider(
          value: _heightMm,
          min: 3,
          max: 40,
          divisions: 37,
          label: '${_heightMm.round()} mm',
          onChanged: (v) {
            _heightMm = v;
            _update();
          },
        ),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SegmentedButton<TextAlign>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: TextAlign.left, icon: Icon(Icons.format_align_left)),
              ButtonSegment(value: TextAlign.center, icon: Icon(Icons.format_align_center)),
              ButtonSegment(value: TextAlign.right, icon: Icon(Icons.format_align_right)),
            ],
            selected: {_align},
            onSelectionChanged: (s) {
              _align = s.first;
              _update();
            },
          ),
          FilterChip(
            label: const Text('Bold'),
            selected: _bold,
            onSelected: (v) {
              _bold = v;
              _update();
            },
          ),
          FilterChip(
            label: const Text('Label frame'),
            selected: _frame,
            onSelected: (v) {
              _frame = v;
              _update();
            },
          ),
        ]),
        const SizedBox(height: 20),
        PrintPreview(job: _job),
      ]),
    );
  }
}

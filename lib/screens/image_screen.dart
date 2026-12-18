import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../main.dart';
import '../printer/encoder.dart';
import 'preview.dart';

class _Decoded {
  final Uint8List rgba;
  final int width, height;
  _Decoded(this.rgba, this.width, this.height);
}

_Decoded? _decode(String path) {
  var im = img.decodeImage(File(path).readAsBytesSync());
  if (im == null) return null;
  im = img.bakeOrientation(im);
  if (im.width > 2400) im = img.copyResize(im, width: 2400, interpolation: img.Interpolation.average);
  im = im.convert(format: img.Format.uint8, numChannels: 4, alpha: 255);
  return _Decoded(im.getBytes(order: img.ChannelOrder.rgba), im.width, im.height);
}

class ImageScreen extends StatefulWidget {
  final String path;
  const ImageScreen({super.key, required this.path});
  @override
  State<ImageScreen> createState() => _ImageScreenState();
}

class _ImageScreenState extends State<ImageScreen> {
  _Decoded? _img;
  String? _error;
  double _widthMm = 100;
  bool _rotate = false;
  _Decoded? _rotated; // cached 90° version

  @override
  void initState() {
    super.initState();
    compute(_decode, widget.path).then((d) {
      if (!mounted) return;
      setState(() {
        _img = d;
        if (d == null) _error = 'Could not open this image.';
      });
    });
    settings.addListener(_changed);
  }

  @override
  void dispose() {
    settings.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  _Decoded _rotate90(_Decoded d) {
    final r = Uint8List(d.rgba.length);
    for (var y = 0; y < d.height; y++) {
      for (var x = 0; x < d.width; x++) {
        final s = (y * d.width + x) * 4, t = (x * d.height + (d.height - 1 - y)) * 4;
        r.setRange(t, t + 4, d.rgba, s);
      }
    }
    return _Decoded(r, d.height, d.width);
  }

  RenderJob? _job() {
    var d = _img;
    if (d == null) return null;
    if (_rotate) d = _rotated ??= _rotate90(d);
    return RenderJob(d.rgba, d.width, d.height,
        color: settings.color, widthMm: _widthMm, trim: settings.trimMargins, dither: settings.dither, kit: settings.kitDensity);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Print image')),
      body: _error != null
          ? Center(child: Text(_error!))
          : _img == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  PrintPreview(job: _job()),
                  const SizedBox(height: 20),
                  Text('Width: ${_widthMm.round()} mm', style: Theme.of(context).textTheme.titleSmall),
                  Slider(
                    value: _widthMm,
                    min: 20,
                    max: kMaxMm,
                    divisions: 32,
                    label: '${_widthMm.round()} mm',
                    onChanged: (v) => setState(() => _widthMm = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Rotate 90°'),
                    value: _rotate,
                    onChanged: (v) => setState(() => _rotate = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Trim white margins'),
                    value: settings.trimMargins,
                    onChanged: settings.setTrim,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Dithering'),
                    subtitle: const Text('Shades of grey as dot patterns. Off for line art and text.'),
                    value: settings.dither,
                    onChanged: settings.setDither,
                  ),
                  const SizedBox(height: 4),
                  Text('Cartridge: ${settings.color ? 'tri-color' : 'black'} (change on the start page)',
                      style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                ]),
    );
  }
}

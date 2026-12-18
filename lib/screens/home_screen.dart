import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../main.dart';
import '../printer/protocol.dart';
import 'image_screen.dart';
import 'printer_screen.dart';
import 'text_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool? _online;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    settings.addListener(_changed);
    _check();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    settings.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    setState(() {});
    _check();
  }

  Future<void> _check() async {
    final up = await hostUp(settings.host);
    if (mounted) setState(() => _online = up);
  }

  Future<void> _pickImage() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (f == null || !mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ImageScreen(path: f.path)));
  }

  Future<void> _takePhoto() async {
    final f = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2400);
    if (f == null || !mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ImageScreen(path: f.path)));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final status = _online == null ? 'Checking...' : (_online! ? 'Online' : 'Not reachable');
    final statusColor = _online == null ? cs.outline : (_online! ? Colors.green : cs.error);

    return Scaffold(
      appBar: AppBar(title: const Text('Print X'), centerTitle: false),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              leading: CircleAvatar(
                backgroundColor: cs.primaryContainer,
                child: Icon(Icons.print_rounded, color: cs.onPrimaryContainer),
              ),
              title: Text(settings.printerName.isNotEmpty ? settings.printerName : 'Print X'),
              subtitle: Row(children: [
                Container(
                    width: 8, height: 8, decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Flexible(child: Text('$status · ${settings.host}', overflow: TextOverflow.ellipsis)),
              ]),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrinterScreen())),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Cartridge', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Text('The printer can\'t tell which one is installed',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'black', label: Text('Black'), icon: Icon(Icons.circle)),
                      ButtonSegment(value: 'color', label: Text('Tri-color'), icon: Icon(Icons.palette_outlined)),
                    ],
                    selected: {settings.cartridge},
                    onSelectionChanged: (s) => settings.setCartridge(s.first),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('How you print', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'handheld', label: Text('By hand'), icon: Icon(Icons.pan_tool_outlined)),
                      ButtonSegment(value: 'a4kit', label: Text('A4 kit'), icon: Icon(Icons.description_outlined)),
                    ],
                    selected: {settings.mode},
                    onSelectionChanged: (s) => settings.setMode(s.first),
                  ),
                ),
                if (settings.kit) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    const Expanded(child: Text('Print density')),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'low', label: Text('Low')),
                        ButtonSegment(value: 'high', label: Text('High')),
                      ],
                      selected: {settings.density},
                      onSelectionChanged: (s) => settings.setDensity(s.first),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    settings.color
                        ? 'The A4 kit prints in black only for now. Use the black cartridge.'
                        : 'High prints every line twice: darker and more even, but slower.',
                    style: TextStyle(color: settings.color ? cs.error : cs.onSurfaceVariant, fontSize: 13),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _BigTile(icon: Icons.image_outlined, label: 'Image', onTap: _pickImage)),
            const SizedBox(width: 8),
            Expanded(
                child: _BigTile(
                    icon: Icons.text_fields_rounded,
                    label: 'Text & labels',
                    onTap: () =>
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const TextScreen())))),
          ]),
          const SizedBox(height: 8),
          _BigTile(icon: Icons.photo_camera_outlined, label: 'Take a photo', onTap: _takePhoto, small: true),
          const SizedBox(height: 16),
          Card(
            color: cs.surfaceContainerHighest,
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.swipe_rounded, color: cs.primary),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(settings.kit
                        ? 'Put a sheet in the A4 kit before you press Print. The kit moves the printer '
                            'and feeds the paper by itself.'
                        : 'After you press Print, hold the Print X flat on the paper and sweep it '
                            'once per strip. The app tells you which strip is next.')),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Text('Tip: share an image or text from any app to Print X.',
              textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
        ],
      ),
    );
  }
}

class _BigTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool small;
  const _BigTile({required this.icon, required this.label, required this.onTap, this.small = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: small ? 16 : 28, horizontal: 16),
          child: small
              ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, color: cs.primary),
                  const SizedBox(width: 10),
                  Text(label, style: Theme.of(context).textTheme.titleSmall),
                ])
              : Column(children: [
                  Icon(icon, size: 36, color: cs.primary),
                  const SizedBox(height: 10),
                  Text(label, style: Theme.of(context).textTheme.titleMedium),
                ]),
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

import '../../core/glass.dart';
import '../../core/theme.dart';
import 'private_store.dart';

/// Photos, voice notes and videos kept in the private folder: picking,
/// recording and playing them back.

/// A photo from the private folder. Shows a soft placeholder while it loads.
class PrivateImage extends StatelessWidget {
  const PrivateImage(this.rel, {super.key, this.fit = BoxFit.cover, this.width, this.height});
  final String? rel;
  final BoxFit fit;
  final double? width, height;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final empty = Container(width: width, height: height, color: p.surface2, alignment: Alignment.center, child: Icon(Icons.image_outlined, color: p.muted));
    if (rel == null) return empty;
    final root = PrivateStore.rootPath;
    if (root != null) return _img(File('$root/$rel'), empty);
    return FutureBuilder(future: PrivateStore.file(rel!), builder: (context, s) => s.data == null ? empty : _img(s.data!, empty));
  }

  Widget _img(File f, Widget empty) => Image.file(f, fit: fit, width: width, height: height, gaplessPlayback: true, errorBuilder: (_, _, _) => empty);
}

/// Asks camera or gallery, then keeps the photo. Returns its relative path.
Future<String?> pickPhoto(BuildContext context, String folder, {bool selfie = false, bool cameraOnly = false}) async {
  final from = cameraOnly ? ImageSource.camera : await _source(context, 'Add a photo');
  if (from == null) return null;
  try {
    final x = await ImagePicker().pickImage(source: from, maxWidth: 1600, maxHeight: 1600, imageQuality: 85, preferredCameraDevice: selfie ? CameraDevice.front : CameraDevice.rear);
    if (x == null) return null;
    return await PrivateStore.keep(x.path, folder);
  } catch (e) {
    if (context.mounted) toast(context, 'Couldn\'t get that photo. Check camera and photo permissions.');
    return null;
  }
}

/// Asks camera or gallery, then keeps the video (up to [maxSeconds]).
Future<String?> pickVideo(BuildContext context, String folder, {int maxSeconds = 90}) async {
  final from = await _source(context, 'Add a video', camera: 'Record now');
  if (from == null) return null;
  try {
    final x = await ImagePicker().pickVideo(source: from, maxDuration: Duration(seconds: maxSeconds), preferredCameraDevice: CameraDevice.front);
    if (x == null) return null;
    return await PrivateStore.keep(x.path, folder);
  } catch (e) {
    if (context.mounted) toast(context, 'Couldn\'t get that video. Check camera permissions.');
    return null;
  }
}

/// Picks an audio file someone sent you (a WhatsApp voice note saved to Files).
Future<String?> pickAudioFile(BuildContext context, String folder) async {
  try {
    final r = await FilePicker.pickFiles(type: FileType.audio);
    final path = r.isEmpty ? null : r.first.path;
    if (path == null) return null;
    return await PrivateStore.keep(path, folder);
  } catch (e) {
    if (context.mounted) toast(context, 'Couldn\'t open that file.');
    return null;
  }
}

Future<ImageSource?> _source(BuildContext context, String title, {String camera = 'Take a photo'}) => showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: context.pal.text)),
          const SizedBox(height: 8),
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: Text(camera), onTap: () => Navigator.pop(context, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from the phone'), onTap: () => Navigator.pop(context, ImageSource.gallery)),
          const SizedBox(height: 8),
        ]),
      ),
    );

/// A sheet to record a voice note, up to two minutes. Returns its relative path.
Future<String?> recordVoice(BuildContext context, String folder) => showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isDismissible: false,
      builder: (_) => _Recorder(folder: folder),
    );

class _Recorder extends StatefulWidget {
  const _Recorder({required this.folder});
  final String folder;
  @override
  State<_Recorder> createState() => _RecorderState();
}

class _RecorderState extends State<_Recorder> {
  final _rec = AudioRecorder();
  String? _rel;
  bool _on = false;
  int _secs = 0;
  Timer? _tick;
  static const _max = 120;

  @override
  void dispose() {
    _tick?.cancel();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      if (!await _rec.hasPermission()) {
        if (mounted) toast(context, 'Allow the microphone to record a voice note.');
        return;
      }
      final (rel, abs) = await PrivateStore.fresh(widget.folder, '.m4a');
      await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 96000), path: abs);
      _rel = rel;
      setState(() {
        _on = true;
        _secs = 0;
      });
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => _secs++);
        if (_secs >= _max) _stop();
      });
    } catch (_) {
      if (mounted) toast(context, 'Recording isn\'t available on this device.');
    }
  }

  Future<void> _stop() async {
    _tick?.cancel();
    await _rec.stop();
    if (mounted) Navigator.pop(context, _rel);
  }

  Future<void> _cancel() async {
    _tick?.cancel();
    if (_on) {
      await _rec.cancel();
      await PrivateStore.remove(_rel);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final mm = (_secs ~/ 60).toString(), ss = (_secs % 60).toString().padLeft(2, '0');
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_on ? 'Recording… $mm:$ss' : 'Record a voice note', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: p.text)),
          const SizedBox(height: 6),
          Text(_on ? 'Tap stop when you\'re done (2 minutes at most).' : 'Hand the phone to them, or play their message out loud and record it.', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 13)),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: _on ? _stop : _start,
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(shape: BoxShape.circle, color: _on ? p.bad : p.accent),
              child: Icon(_on ? Icons.stop_rounded : Icons.mic_rounded, color: Colors.white, size: 40),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(onPressed: _cancel, child: const Text('Cancel')),
        ]),
      ),
    );
  }
}

/// Plays a voice note from the private folder. One at a time across the app.
class VoiceButton extends StatefulWidget {
  const VoiceButton(this.rel, {super.key, this.label = 'Play', this.autoplay = false});
  final String? rel;
  final String label;
  final bool autoplay;
  @override
  State<VoiceButton> createState() => _VoiceButtonState();
}

class _VoiceButtonState extends State<VoiceButton> {
  static final _player = AudioPlayer();
  static _VoiceButtonState? _current;
  bool _playing = false;
  StreamSubscription<void>? _done;

  @override
  void initState() {
    super.initState();
    _done = _player.onPlayerComplete.listen((_) {
      if (mounted && _current == this) setState(() => _playing = false);
    });
    if (widget.autoplay) WidgetsBinding.instance.addPostFrameCallback((_) => _toggle());
  }

  @override
  void dispose() {
    _done?.cancel();
    if (_current == this) {
      _player.stop();
      _current = null;
    }
    super.dispose();
  }

  Future<void> _toggle() async {
    if (widget.rel == null) return;
    if (_playing) {
      await _player.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    try {
      final prev = _current;
      if (prev != null && prev != this && prev.mounted) prev.setState(() => prev._playing = false);
      _current = this;
      await _player.stop();
      await _player.play(DeviceFileSource((await PrivateStore.file(widget.rel!)).path));
      if (mounted) setState(() => _playing = true);
    } catch (_) {
      if (mounted) toast(context, 'Couldn\'t play that voice note.');
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
        onPressed: widget.rel == null ? null : _toggle,
        icon: Icon(_playing ? Icons.stop_rounded : Icons.play_arrow_rounded),
        label: Text(_playing ? 'Stop' : widget.label),
      );
}

/// A full-screen player for a private video.
class VideoPage extends StatefulWidget {
  const VideoPage({super.key, required this.rel, this.title = ''});
  final String rel;
  final String title;
  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  VideoPlayerController? _c;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    PrivateStore.file(widget.rel).then((f) async {
      final c = VideoPlayerController.file(f);
      try {
        await c.initialize();
        if (!mounted) return c.dispose();
        c.addListener(() {
          if (mounted) setState(() {});
        });
        setState(() => _c = c);
        await c.play();
      } catch (_) {
        await c.dispose();
        if (mounted) setState(() => _failed = true);
      }
    });
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(widget.title)),
      body: Center(
        child: _failed
            ? const Text('This video can\'t be played.', style: TextStyle(color: Colors.white70))
            : c == null
                ? const CircularProgressIndicator()
                : GestureDetector(
                    onTap: () => c.value.isPlaying ? c.pause() : c.play(),
                    child: Stack(alignment: Alignment.center, children: [
                      AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c)),
                      if (!c.value.isPlaying) const Icon(Icons.play_circle_fill_rounded, color: Colors.white70, size: 72),
                      Positioned(left: 0, right: 0, bottom: 0, child: VideoProgressIndicator(c, allowScrubbing: true)),
                    ]),
                  ),
      ),
    );
  }
}

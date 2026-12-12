import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

class RecordedAudioClip {
  final Uint8List bytes;
  final String mimeType;
  const RecordedAudioClip(this.bytes, this.mimeType);
}

class WebAudioRecorder {
  web.MediaRecorder? _recorder;
  web.MediaStream? _stream;
  final List<web.Blob> _chunks = [];
  Completer<RecordedAudioClip?>? _stopCompleter;
  String _mimeType = 'audio/webm';

  Future<bool> start() async {
    try {
      _chunks.clear();
      final constraints = web.MediaStreamConstraints(audio: true.toJS);
      _stream = await web.window.navigator.mediaDevices.getUserMedia(constraints).toDart;

      // iPhone Safari supports audio/mp4; Chrome/Android supports audio/webm
      if (web.MediaRecorder.isTypeSupported('audio/webm;codecs=opus')) {
        _mimeType = 'audio/webm';
      } else if (web.MediaRecorder.isTypeSupported('audio/mp4')) {
        _mimeType = 'audio/mp4';
      } else {
        _mimeType = '';
      }

      _recorder = _mimeType.isNotEmpty
          ? web.MediaRecorder(_stream!, web.MediaRecorderOptions(mimeType: _mimeType))
          : web.MediaRecorder(_stream!);

      _recorder!.ondataavailable = ((web.BlobEvent e) {
        if (e.data.size > 0) {
          _chunks.add(e.data);
        }
      }).toJS;

      _recorder!.onstop = ((web.Event _) async {
        try {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          final rawMime = (_recorder?.mimeType ?? _mimeType).trim();
          final cleanMime = rawMime.isEmpty ? 'audio/mp4' : rawMime.split(';').first.trim();
          final jsParts = _chunks.map((b) => b as JSAny).toList().toJS;
          final blob = web.Blob(jsParts, web.BlobPropertyBag(type: cleanMime));
          final buf = await blob.arrayBuffer().toDart;
          final bytes = buf.toDart.asUint8List();
          _cleanupStream();
          if (_stopCompleter != null && !_stopCompleter!.isCompleted) {
            _stopCompleter!.complete(bytes.isEmpty ? null : RecordedAudioClip(bytes, cleanMime));
          }
        } catch (_) {
          _cleanupStream();
          if (_stopCompleter != null && !_stopCompleter!.isCompleted) {
            _stopCompleter!.complete(null);
          }
        }
      }).toJS;

      _recorder!.start(250);
      return true;
    } catch (_) {
      _cleanupStream();
      return false;
    }
  }

  Future<RecordedAudioClip?> stop() async {
    if (_recorder == null) return null;
    _stopCompleter = Completer<RecordedAudioClip?>();
    try {
      if (_recorder!.state != 'inactive') {
        _recorder!.stop();
      } else {
        _cleanupStream();
        return null;
      }
      return await _stopCompleter!.future.timeout(
        const Duration(seconds: 4),
        onTimeout: () {
          _cleanupStream();
          return null;
        },
      );
    } catch (_) {
      _cleanupStream();
      return null;
    }
  }

  void _cleanupStream() {
    try {
      final tracks = _stream?.getTracks().toDart ?? [];
      for (final t in tracks) {
        t.stop();
      }
    } catch (_) {}
    _stream = null;
    _recorder = null;
  }
}

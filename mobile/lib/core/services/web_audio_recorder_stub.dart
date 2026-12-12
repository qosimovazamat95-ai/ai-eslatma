import 'package:flutter/foundation.dart';

class RecordedAudioClip {
  final Uint8List bytes;
  final String mimeType;
  const RecordedAudioClip(this.bytes, this.mimeType);
}

class WebAudioRecorder {
  void unlockAudioPlayback() {}
  Future<bool> start() async => false;
  Future<RecordedAudioClip?> stop() async => null;

  Future<bool> playWavBytes(
    Uint8List wavBytes, {
    double playbackRate = 1.0,
    VoidCallback? onEnded,
  }) async =>
      false;

  void stopPlayback() {}
}

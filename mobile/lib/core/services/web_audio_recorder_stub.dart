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

  void startPcmStream() {}
  void enqueuePcmChunk(Uint8List pcmBytes, {int sampleRate = 24000, double playbackRate = 1.0}) {}
  void finishPcmStream({VoidCallback? onAllEnded}) => onAllEnded?.call();

  Future<bool> playWavBytes(
    Uint8List wavBytes, {
    double playbackRate = 1.0,
    VoidCallback? onEnded,
  }) async =>
      false;

  void stopPlayback() {}
}

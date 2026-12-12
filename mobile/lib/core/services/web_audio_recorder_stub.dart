import 'dart:typed_data';

class RecordedAudioClip {
  final Uint8List bytes;
  final String mimeType;
  const RecordedAudioClip(this.bytes, this.mimeType);
}

class WebAudioRecorder {
  Future<bool> start() async => false;
  Future<RecordedAudioClip?> stop() async => null;
}

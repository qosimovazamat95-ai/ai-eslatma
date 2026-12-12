import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

class RecordedAudioClip {
  final Uint8List bytes;
  final String mimeType;
  const RecordedAudioClip(this.bytes, this.mimeType);
}

class WebAudioRecorder {
  web.AudioContext? _audioCtx;
  web.MediaStream? _stream;
  web.MediaStreamAudioSourceNode? _sourceNode;
  web.ScriptProcessorNode? _processorNode;
  web.GainNode? _silentGain;
  web.AudioBufferSourceNode? _activePlayback;

  final List<web.AudioBufferSourceNode> _streamSources = [];
  double _nextStreamTime = 0;
  bool _streamFinished = false;
  VoidCallback? _onStreamEnded;

  final List<int> _pcmBytes = [];
  bool _recording = false;

  web.AudioContext _ensureAudioContext() {
    final ctx = _audioCtx ??= web.AudioContext();
    if (ctx.state == 'suspended') {
      ctx.resume();
    }
    return ctx;
  }

  /// Must be called inside a user gesture (tap) so iOS Safari unlocks audio output
  /// for asynchronous responses arriving seconds later.
  void unlockAudioPlayback() {
    try {
      final ctx = _ensureAudioContext();
      final buf = ctx.createBuffer(1, 1, ctx.sampleRate);
      final src = ctx.createBufferSource();
      src.buffer = buf;
      src.connect(ctx.destination);
      src.start(0);
    } catch (_) {}
  }

  Future<bool> start() async {
    try {
      unlockAudioPlayback();
      _pcmBytes.clear();
      _recording = true;

      final constraints = web.MediaStreamConstraints(audio: true.toJS);
      _stream = await web.window.navigator.mediaDevices.getUserMedia(constraints).toDart;

      final ctx = _ensureAudioContext();
      final inputRate = ctx.sampleRate;
      const targetRate = 16000;

      _sourceNode = ctx.createMediaStreamSource(_stream!);
      _processorNode = ctx.createScriptProcessor(4096, 1, 1);
      _silentGain = ctx.createGain();
      _silentGain!.gain.value = 0.0;

      _processorNode!.onaudioprocess = ((web.AudioProcessingEvent e) {
        if (!_recording) return;
        try {
          final inputBuf = e.inputBuffer;
          final floatData = inputBuf.getChannelData(0).toDart;
          if (floatData.isEmpty) return;

          final ratio = inputRate / targetRate;
          final outLen = (floatData.length / ratio).floor();
          for (int i = 0; i < outLen; i++) {
            final idx = i * ratio;
            final i0 = idx.floor();
            final i1 = (i0 + 1 < floatData.length) ? i0 + 1 : i0;
            final frac = idx - i0;
            final sample = floatData[i0] * (1.0 - frac) + floatData[i1] * frac;
            final clamped = sample.clamp(-1.0, 1.0);
            final int16 = (clamped * 32767.0).round();
            _pcmBytes.add(int16 & 0xFF);
            _pcmBytes.add((int16 >> 8) & 0xFF);
          }
        } catch (_) {}
      }).toJS;

      _sourceNode!.connect(_processorNode!);
      _processorNode!.connect(_silentGain!);
      _silentGain!.connect(ctx.destination);
      return true;
    } catch (_) {
      _cleanupRecording();
      return false;
    }
  }

  Future<RecordedAudioClip?> stop() async {
    _recording = false;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final bytes = Uint8List.fromList(_pcmBytes);
    _pcmBytes.clear();
    _cleanupRecording();
    if (bytes.length < 320) {
      return null;
    }
    return RecordedAudioClip(bytes, 'audio/pcm;rate=16000');
  }

  void startPcmStream() {
    stopPlayback();
    final ctx = _ensureAudioContext();
    _nextStreamTime = ctx.currentTime + 0.02;
    _streamFinished = false;
    _onStreamEnded = null;
  }

  void enqueuePcmChunk(
    Uint8List pcmBytes, {
    int sampleRate = 24000,
    double playbackRate = 1.0,
  }) {
    if (pcmBytes.length < 2) return;
    try {
      final ctx = _ensureAudioContext();
      final numSamples = pcmBytes.length ~/ 2;
      final floats = Float32List(numSamples);
      final bd = ByteData.sublistView(pcmBytes);
      for (int i = 0; i < numSamples; i++) {
        floats[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
      }
      final buf = ctx.createBuffer(1, numSamples, sampleRate);
      buf.copyToChannel(floats.toJS, 0);

      final src = ctx.createBufferSource();
      src.buffer = buf;
      src.playbackRate.value = playbackRate;
      src.connect(ctx.destination);

      final startAt = math.max(ctx.currentTime + 0.015, _nextStreamTime);
      _nextStreamTime = startAt + (buf.duration / playbackRate);
      _streamSources.add(src);

      src.onended = ((web.Event _) {
        _streamSources.remove(src);
        if (_streamFinished && _streamSources.isEmpty) {
          final cb = _onStreamEnded;
          _onStreamEnded = null;
          cb?.call();
        }
      }).toJS;

      src.start(startAt);
    } catch (_) {}
  }

  void finishPcmStream({VoidCallback? onAllEnded}) {
    _streamFinished = true;
    if (_streamSources.isEmpty) {
      onAllEnded?.call();
    } else {
      _onStreamEnded = onAllEnded;
    }
  }

  Future<bool> playWavBytes(
    Uint8List wavBytes, {
    double playbackRate = 1.0,
    VoidCallback? onEnded,
  }) async {
    try {
      stopPlayback();
      final ctx = _ensureAudioContext();
      final freshBytes = Uint8List.fromList(wavBytes);
      final decoded = await ctx.decodeAudioData(freshBytes.buffer.toJS).toDart;
      final src = ctx.createBufferSource();
      src.buffer = decoded;
      src.playbackRate.value = playbackRate;
      src.connect(ctx.destination);
      src.onended = ((web.Event _) {
        if (identical(_activePlayback, src)) {
          _activePlayback = null;
        }
        onEnded?.call();
      }).toJS;
      _activePlayback = src;
      src.start(0);
      return true;
    } catch (_) {
      return false;
    }
  }

  void stopPlayback() {
    _streamFinished = false;
    _onStreamEnded = null;
    for (final src in List<web.AudioBufferSourceNode>.from(_streamSources)) {
      try {
        src.stop(0);
      } catch (_) {}
      try {
        src.disconnect();
      } catch (_) {}
    }
    _streamSources.clear();
    try {
      _activePlayback?.stop(0);
    } catch (_) {}
    try {
      _activePlayback?.disconnect();
    } catch (_) {}
    _activePlayback = null;
  }

  void _cleanupRecording() {
    _recording = false;
    try {
      _processorNode?.disconnect();
    } catch (_) {}
    try {
      _sourceNode?.disconnect();
    } catch (_) {}
    try {
      _silentGain?.disconnect();
    } catch (_) {}
    _processorNode = null;
    _sourceNode = null;
    _silentGain = null;
    try {
      final tracks = _stream?.getTracks().toDart ?? [];
      for (final t in tracks) {
        t.stop();
      }
    } catch (_) {}
    _stream = null;
  }
}

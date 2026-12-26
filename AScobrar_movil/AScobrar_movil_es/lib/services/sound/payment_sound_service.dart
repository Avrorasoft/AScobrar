import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';

class PaymentSoundService {
  PaymentSoundService._();
  static final PaymentSoundService instance = PaymentSoundService._();

  final AudioPlayer _payPlayer = AudioPlayer();
  final AudioPlayer _alarmPlayer = AudioPlayer();
  Uint8List? _cachedPayWav;
  Uint8List? _cachedAlarmWav;

  Future<void> playPaymentSuccess() async {
    try {
      _cachedPayWav ??= _buildSuccessChimeWav();
      await _payPlayer.stop();
      await _payPlayer.play(BytesSource(_cachedPayWav!));
    } catch (_) {
      // Ignora si el dispositivo está silenciado o sin salida de audio
    }
  }

  Future<void> playOverdueAlarm() async {
    try {
      _cachedAlarmWav ??= _buildOverdueAlarmWav();
      await _alarmPlayer.stop();
      await _alarmPlayer.play(BytesSource(_cachedAlarmWav!));
    } catch (_) {
      // Ignora si el dispositivo está silenciado o sin salida de audio
    }
  }

  Future<void> stopAlarm() async {
    try {
      await _alarmPlayer.stop();
    } catch (_) {}
  }

  Uint8List _buildSuccessChimeWav() {
    const sampleRate = 22050;
    const totalMs = 340;
    const numSamples = (sampleRate * totalMs) ~/ 1000;
    final dataSize = numSamples * 2;
    final bytes = ByteData(44 + dataSize);

    _writeWavHeader(bytes, sampleRate, dataSize);

    const splitSample = (sampleRate * 140) ~/ 1000;
    for (var i = 0; i < numSamples; i++) {
      final t = i / sampleRate;
      final isFirstNote = i < splitSample;
      final freq = isFirstNote ? 880.0 : 1318.5; // A5 -> E6
      final localPos = isFirstNote
          ? (i / splitSample)
          : ((i - splitSample) / (numSamples - splitSample));
      final env = math.sin(localPos * math.pi).clamp(0.0, 1.0);
      final sample = (math.sin(2 * math.pi * freq * t) * 0.45 * env * 32767).round();
      bytes.setInt16(44 + i * 2, sample.clamp(-32767, 32767), Endian.little);
    }

    return bytes.buffer.asUint8List();
  }

  Uint8List _buildOverdueAlarmWav() {
    const sampleRate = 22050;
    const totalMs = 680;
    const numSamples = (sampleRate * totalMs) ~/ 1000;
    final dataSize = numSamples * 2;
    final bytes = ByteData(44 + dataSize);

    _writeWavHeader(bytes, sampleRate, dataSize);

    for (var i = 0; i < numSamples; i++) {
      final t = i / sampleRate;
      final ms = (i * 1000) / sampleRate;
      double freq = 0;
      double amp = 0;

      if (ms < 180) {
        freq = 920.0;
        amp = 0.42;
      } else if (ms >= 210 && ms < 390) {
        freq = 640.0;
        amp = 0.42;
      } else if (ms >= 430 && ms < 640) {
        freq = 920.0;
        amp = 0.45;
      }

      final sample = freq > 0
          ? (math.sin(2 * math.pi * freq * t) * amp * 32767).round()
          : 0;
      bytes.setInt16(44 + i * 2, sample.clamp(-32767, 32767), Endian.little);
    }

    return bytes.buffer.asUint8List();
  }

  void _writeWavHeader(ByteData bytes, int sampleRate, int dataSize) {
    void writeStr(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        bytes.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeStr(0, 'RIFF');
    bytes.setUint32(4, 36 + dataSize, Endian.little);
    writeStr(8, 'WAVE');
    writeStr(12, 'fmt ');
    bytes.setUint32(16, 16, Endian.little);
    bytes.setUint16(20, 1, Endian.little);
    bytes.setUint16(22, 1, Endian.little);
    bytes.setUint32(24, sampleRate, Endian.little);
    bytes.setUint32(28, sampleRate * 2, Endian.little);
    bytes.setUint16(32, 2, Endian.little);
    bytes.setUint16(34, 16, Endian.little);
    writeStr(36, 'data');
    bytes.setUint32(40, dataSize, Endian.little);
  }
}

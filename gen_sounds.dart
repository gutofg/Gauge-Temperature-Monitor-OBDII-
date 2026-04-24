import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

void writeWav(String filename, double duration, double Function(double) waveFunc, int sampleRate) {
  final numSamples = (duration * sampleRate).toInt();
  final data = ByteData(numSamples * 2);
  
  for (var i = 0; i < numSamples; i++) {
    final t = i / sampleRate;
    final sample = waveFunc(t);
    // Convert to 16-bit PCM
    int pcm = (sample * 32767).toInt();
    if (pcm > 32767) pcm = 32767;
    if (pcm < -32768) pcm = -32768;
    data.setInt16(i * 2, pcm, Endian.little);
  }

  final out = File(filename).openSync(mode: FileMode.write);
  out.writeStringSync('RIFF');
  out.writeUint32Sync(36 + data.lengthInBytes, Endian.little);
  out.writeStringSync('WAVE');
  out.writeStringSync('fmt ');
  out.writeUint32Sync(16, Endian.little); // Subchunk1Size
  out.writeUint16Sync(1, Endian.little); // AudioFormat (PCM)
  out.writeUint16Sync(1, Endian.little); // NumChannels
  out.writeUint32Sync(sampleRate, Endian.little); // SampleRate
  out.writeUint32Sync(sampleRate * 2, Endian.little); // ByteRate
  out.writeUint16Sync(2, Endian.little); // BlockAlign
  out.writeUint16Sync(16, Endian.little); // BitsPerSample
  out.writeStringSync('data');
  out.writeUint32Sync(data.lengthInBytes, Endian.little);
  
  out.writeFromSync(data.buffer.asUint8List());
  out.closeSync();
}

extension SyncWriter on RandomAccessFile {
  void writeStringSync(String s) {
    writeFromSync(s.codeUnits);
  }
  void writeUint32Sync(int v, Endian e) {
    var b = ByteData(4);
    b.setUint32(0, v, e);
    writeFromSync(b.buffer.asUint8List());
  }
  void writeUint16Sync(int v, Endian e) {
    var b = ByteData(2);
    b.setUint16(0, v, e);
    writeFromSync(b.buffer.asUint8List());
  }
}

void main() {
  Directory('assets/sounds').createSync(recursive: true);
  
  // Sound 1: Blip (High short beep)
  writeWav('assets/sounds/blip.wav', 0.2, (t) {
    final freq = 1200.0;
    final env = max(0.0, 1.0 - t / 0.2);
    return sin(2 * pi * freq * t) * env;
  }, 44100);

  // Sound 2: Warble (Warning Siren)
  writeWav('assets/sounds/warble.wav', 0.5, (t) {
    final freq = 600.0 + 200.0 * sin(2 * pi * 10 * t);
    return sin(2 * pi * freq * t);
  }, 44100);

  // Sound 3: Triple Beep
  writeWav('assets/sounds/triple_beep.wav', 0.6, (t) {
    final freq = 800.0;
    // Envelope pulses
    final env = (sin(2 * pi * 5 * t) > 0) ? 1.0 : 0.0;
    return sin(2 * pi * freq * t) * env;
  }, 44100);
  
  print('Generated 3 wav files.');
}

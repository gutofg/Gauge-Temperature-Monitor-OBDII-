import 'dart:io';
import 'dart:typed_data';

void writeWav(String filename, double duration, double Function(double) waveFunc, int sampleRate) {
  final numSamples = (duration * sampleRate).toInt();
  final data = ByteData(numSamples * 2);
  
  for (var i = 0; i < numSamples; i++) {
    final t = i / sampleRate;
    final sample = waveFunc(t);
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
  out.writeUint32Sync(16, Endian.little);
  out.writeUint16Sync(1, Endian.little);
  out.writeUint16Sync(1, Endian.little);
  out.writeUint32Sync(sampleRate, Endian.little);
  out.writeUint32Sync(sampleRate * 2, Endian.little);
  out.writeUint16Sync(2, Endian.little);
  out.writeUint16Sync(16, Endian.little);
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
  
  // Sound 4: Complete Silence
  writeWav('assets/sounds/silence.wav', 1.0, (t) {
    return 0.0;
  }, 44100);
  
  print('Generated silence.wav');
}

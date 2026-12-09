import 'dart:typed_data';

/// Guesses the container format from magic bytes so iOS AVPlayer gets a
/// usable MIME type for extensionless temp files written by BytesSource.
String? audioMimeTypeFor(Uint8List bytes) {
  if (bytes.length < 12) return null;
  String tag(int offset) =>
      String.fromCharCodes(bytes.sublist(offset, offset + 4));
  return switch (tag(0)) {
    'RIFF' => 'audio/wav',
    'OggS' => 'audio/ogg',
    'fLaC' => 'audio/flac',
    'ID3' => 'audio/mpeg',
    _ when bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0 => 'audio/mpeg',
    _ when tag(4) == 'ftyp' => 'audio/mp4',
    _ => null,
  };
}

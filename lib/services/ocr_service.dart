import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// OCR dokladu pomocí ML Kit (on-device, latinka).
class OcrService {
  final TextRecognizer _recognizer =
      TextRecognizer(script: TextRecognitionScript.latin);

  /// Vrátí řádky dokladu seřazené shora dolů. Řádky ML Kitu, které leží
  /// vedle sebe (např. "CELKEM" vlevo a "245,00" vpravo), se spojí do jednoho.
  Future<List<String>> readLines(String imagePath) async {
    final result =
        await _recognizer.processImage(InputImage.fromFilePath(imagePath));
    final lines = <TextLine>[
      for (final b in result.blocks) ...b.lines,
    ]..sort((a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy));

    final rows = <List<TextLine>>[];
    for (final l in lines) {
      final last = rows.isEmpty ? null : rows.last;
      if (last != null) {
        final ref = last.first.boundingBox;
        final tolerance = ref.height * 0.55;
        if ((l.boundingBox.center.dy - ref.center.dy).abs() <= tolerance) {
          last.add(l);
          continue;
        }
      }
      rows.add([l]);
    }
    return [
      for (final r in rows)
        (r..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left)))
            .map((l) => l.text)
            .join('  '),
    ];
  }

  Future<void> dispose() => _recognizer.close();
}

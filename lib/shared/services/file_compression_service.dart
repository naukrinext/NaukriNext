import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';
import '../../core/security/security_validators.dart';

class CompressedUploadResult {
  const CompressedUploadResult({
    required this.bytes,
    required this.fileName,
    required this.originalBytesCount,
    required this.compressedBytesCount,
    required this.contentType,
  });

  final Uint8List bytes;
  final String fileName;
  final int originalBytesCount;
  final int compressedBytesCount;
  final String contentType;

  String get summaryLabel {
    final origKb = math.max(1, (originalBytesCount / 1024).round());
    final compKb = math.max(1, (compressedBytesCount / 1024).round());
    return '$origKb KB -> $compKb KB';
  }
}

/// Cross-platform pure-Dart compression service that shrinks uploaded images and
/// documents (PNG/JPG/WEBP, PDF, DOCX, DOC, RTF, TXT) down to ~30 KB before
/// uploading to Supabase Storage while preserving valid magic headers and readability.
class FileCompressionService {
  const FileCompressionService._();

  static const int targetUploadBytes = 30 * 1024; // 30 KB target
  static const int _maxZipEntries = 160;
  static const int _maxZipEntryBytes = 4 * 1024 * 1024;
  static const int _maxTotalUncompressedBytes = 16 * 1024 * 1024;

  static Future<CompressedUploadResult> compressForUpload({
    required Uint8List bytes,
    required String fileName,
    required UploadKind kind,
    String extractedText = '',
    int targetBytes = targetUploadBytes,
  }) async {
    final preCheck = SecurityValidators.validateUploadFile(
      fileName: fileName,
      bytes: bytes,
      kind: kind,
    );
    if (!preCheck.isValid) {
      throw Exception(preCheck.error!);
    }

    final trimmedName = fileName.trim().isEmpty ? 'upload.bin' : fileName.trim();
    final lower = trimmedName.toLowerCase();
    final ext = lower.contains('.') ? lower.split('.').last : '';

    CompressedUploadResult result;
    if (const {'png', 'jpg', 'jpeg', 'webp'}.contains(ext)) {
      result = _compressImage(
        rawBytes: bytes,
        fileName: trimmedName,
        ext: ext,
        targetBytes: targetBytes,
        isKycScan: kind == UploadKind.kycDocument,
      );
    } else if (ext == 'docx' || (ext == 'doc' && _isZipBytes(bytes))) {
      result = _compressDocx(
        rawBytes: bytes,
        fileName: trimmedName,
        extractedText: extractedText,
        targetBytes: targetBytes,
      );
    } else if (ext == 'pdf' || ext == 'doc') {
      result = await _compressPdfOrLegacyDoc(
        rawBytes: bytes,
        fileName: trimmedName,
        ext: ext,
        kind: kind,
        extractedText: extractedText,
        targetBytes: targetBytes,
      );
    } else if (ext == 'rtf') {
      result = _compressRtf(rawBytes: bytes, fileName: trimmedName, targetBytes: targetBytes);
    } else {
      result = _compressText(rawBytes: bytes, fileName: trimmedName, targetBytes: targetBytes);
    }

    final postCheck = SecurityValidators.validateUploadFile(
      fileName: result.fileName,
      bytes: result.bytes,
      kind: kind,
    );
    if (!postCheck.isValid) {
      return CompressedUploadResult(
        bytes: bytes,
        fileName: trimmedName,
        originalBytesCount: bytes.length,
        compressedBytesCount: bytes.length,
        contentType: _mimeForExt(ext),
      );
    }
    return result;
  }

  static CompressedUploadResult _compressImage({
    required Uint8List rawBytes,
    required String fileName,
    required String ext,
    required int targetBytes,
    required bool isKycScan,
  }) {
    img.Image? decoded;
    try {
      decoded = img.decodeImage(rawBytes);
    } catch (_) {
      decoded = null;
    }
    if (decoded == null || decoded.width <= 0 || decoded.height <= 0 || decoded.width * decoded.height > 25000000) {
      return CompressedUploadResult(
        bytes: rawBytes,
        fileName: fileName,
        originalBytesCount: rawBytes.length,
        compressedBytesCount: rawBytes.length,
        contentType: _mimeForExt(ext),
      );
    }

    final flattened = _flattenOntoWhite(decoded);
    final maxDims = isKycScan ? const [960, 720, 560, 420, 320, 240] : const [512, 384, 300, 240, 180, 140];
    const qualities = [82, 70, 58, 46, 36, 28, 20, 14];

    Uint8List? bestBytes;
    for (final maxDim in maxDims) {
      final resized = _resizeMaxEdge(flattened, maxDim);
      for (final q in qualities) {
        final jpg = Uint8List.fromList(img.encodeJpg(resized, quality: q));
        if (bestBytes == null || jpg.length < bestBytes.length) {
          bestBytes = jpg;
        }
        if (jpg.length <= targetBytes) {
          if (rawBytes.length <= targetBytes && jpg.length >= rawBytes.length && ext == 'jpg') {
            return CompressedUploadResult(
              bytes: rawBytes,
              fileName: fileName,
              originalBytesCount: rawBytes.length,
              compressedBytesCount: rawBytes.length,
              contentType: 'image/jpeg',
            );
          }
          return CompressedUploadResult(
            bytes: jpg,
            fileName: _replaceExtension(fileName, 'jpg'),
            originalBytesCount: rawBytes.length,
            compressedBytesCount: jpg.length,
            contentType: 'image/jpeg',
          );
        }
      }
    }

    final chosen = (bestBytes != null && bestBytes.length < rawBytes.length) ? bestBytes : rawBytes;
    final chosenExt = identical(chosen, bestBytes) ? 'jpg' : ext;
    return CompressedUploadResult(
      bytes: chosen,
      fileName: _replaceExtension(fileName, chosenExt),
      originalBytesCount: rawBytes.length,
      compressedBytesCount: chosen.length,
      contentType: _mimeForExt(chosenExt),
    );
  }

  static CompressedUploadResult _compressDocx({
    required Uint8List rawBytes,
    required String fileName,
    required String extractedText,
    required int targetBytes,
  }) {
    if (rawBytes.length <= targetBytes) {
      return CompressedUploadResult(
        bytes: rawBytes,
        fileName: fileName,
        originalBytesCount: rawBytes.length,
        compressedBytesCount: rawBytes.length,
        contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
    }

    try {
      final decoded = ZipDecoder().decodeBytes(rawBytes);

      // Pass 1: Compress embedded media JPEGs/PNGs & drop thumbnails at Deflate level 9.
      final pass1 = _repackDocxArchive(decoded, stripAllMedia: false);
      if (pass1.isNotEmpty && pass1.length <= targetBytes) {
        return CompressedUploadResult(
          bytes: pass1,
          fileName: fileName,
          originalBytesCount: rawBytes.length,
          compressedBytesCount: pass1.length,
          contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        );
      }

      // Pass 2: Strip bloated media/embeddings while preserving full XML text & structure.
      final pass2 = _repackDocxArchive(decoded, stripAllMedia: true);
      if (pass2.isNotEmpty && pass2.length <= targetBytes) {
        return CompressedUploadResult(
          bytes: pass2,
          fileName: fileName,
          originalBytesCount: rawBytes.length,
          compressedBytesCount: pass2.length,
          contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        );
      }

      // Pass 3: Rebuild minimal clean OOXML DOCX from extracted text if bloat XML remained large.
      if (extractedText.trim().isNotEmpty) {
        final pass3 = _buildMinimalDocx(extractedText, maxChars: 18000);
        if (pass3.isNotEmpty && pass3.length <= targetBytes) {
          return CompressedUploadResult(
            bytes: pass3,
            fileName: fileName,
            originalBytesCount: rawBytes.length,
            compressedBytesCount: pass3.length,
            contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          );
        }
      }

      final smallest = [
        if (pass1.isNotEmpty) pass1,
        if (pass2.isNotEmpty) pass2,
        rawBytes,
      ].reduce((a, b) => a.length <= b.length ? a : b);
      return CompressedUploadResult(
        bytes: smallest,
        fileName: fileName,
        originalBytesCount: rawBytes.length,
        compressedBytesCount: smallest.length,
        contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
    } catch (_) {
      return CompressedUploadResult(
        bytes: rawBytes,
        fileName: fileName,
        originalBytesCount: rawBytes.length,
        compressedBytesCount: rawBytes.length,
        contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
    }
  }

  static Uint8List _repackDocxArchive(Archive src, {required bool stripAllMedia}) {
    final out = Archive();
    int entryCount = 0;
    int totalUncompressed = 0;

    for (final f in src) {
      if (++entryCount > _maxZipEntries) break;
      if (!f.isFile || f.name.contains('..')) continue;
      if (f.size < 0 || f.size > _maxZipEntryBytes) continue;
      totalUncompressed += f.size;
      if (totalUncompressed > _maxTotalUncompressedBytes) break;

      final lower = f.name.toLowerCase();
      if (lower.startsWith('docprops/thumbnail')) continue;
      if (stripAllMedia && (lower.startsWith('word/media/') || lower.startsWith('word/embeddings/') || lower.startsWith('customxml/'))) {
        continue;
      }

      var data = f.content;
      if (!stripAllMedia && lower.startsWith('word/media/') && (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp'))) {
        img.Image? decoded;
        try {
          decoded = img.decodeImage(data);
        } catch (_) {
          decoded = null;
        }
        if (decoded != null && decoded.width > 0 && decoded.height > 0 && decoded.width * decoded.height <= 25000000) {
          final small = _resizeMaxEdge(_flattenOntoWhite(decoded), 280);
          final jpg = Uint8List.fromList(img.encodeJpg(small, quality: 45));
          if (jpg.length < data.length) {
            data = jpg;
          }
        }
      }

      out.addFile(ArchiveFile.bytes(f.name, data));
    }

    return ZipEncoder().encodeBytes(out, level: DeflateLevel.bestCompression);
  }

  static Uint8List _buildMinimalDocx(String text, {required int maxChars}) {
    final clipped = text.length > maxChars ? text.substring(0, maxChars) : text;
    final lines = clipped.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).take(350);

    final docBuilder = XmlBuilder();
    docBuilder.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    docBuilder.element(
      'w:document',
      attributes: {'xmlns:w': 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'},
      nest: () {
        docBuilder.element('w:body', nest: () {
          for (final line in lines) {
            docBuilder.element('w:p', nest: () {
              docBuilder.element('w:r', nest: () {
                docBuilder.element('w:t', nest: line);
              });
            });
          }
        });
      },
    );

    const contentTypes =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>';
    const rels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';

    final out = Archive()
      ..addFile(ArchiveFile.string('[Content_Types].xml', contentTypes))
      ..addFile(ArchiveFile.string('_rels/.rels', rels))
      ..addFile(ArchiveFile.string('word/document.xml', docBuilder.buildDocument().toXmlString()));
    return ZipEncoder().encodeBytes(out, level: DeflateLevel.bestCompression);
  }

  static Future<CompressedUploadResult> _compressPdfOrLegacyDoc({
    required Uint8List rawBytes,
    required String fileName,
    required String ext,
    required UploadKind kind,
    required String extractedText,
    required int targetBytes,
  }) async {
    if (ext == 'pdf' && rawBytes.length <= targetBytes) {
      return CompressedUploadResult(
        bytes: rawBytes,
        fileName: fileName,
        originalBytesCount: rawBytes.length,
        compressedBytesCount: rawBytes.length,
        contentType: 'application/pdf',
      );
    }

    // For scanned PDFs or KYC certificates with little selectable text, re-pack embedded JPEGs tightly <= 30 KB.
    if (ext == 'pdf' && (kind == UploadKind.kycDocument || extractedText.trim().length < 25)) {
      final embeddedJpgs = _extractEmbeddedPdfJpegs(rawBytes);
      if (embeddedJpgs.isNotEmpty) {
        final pdfBytes = await _buildImagePdf(embeddedJpgs, targetBytes: targetBytes);
        if (pdfBytes != null && pdfBytes.length < rawBytes.length) {
          return CompressedUploadResult(
            bytes: pdfBytes,
            fileName: fileName,
            originalBytesCount: rawBytes.length,
            compressedBytesCount: pdfBytes.length,
            contentType: 'application/pdf',
          );
        }
      }
    }

    // For text-rich PDFs or legacy binary .doc files, build ultra-compact standard Helvetica compressed PDF (~5-22 KB).
    if (extractedText.trim().length >= 20) {
      for (final cap in const [16000, 11000, 7500, 5000, 3200]) {
        final compactPdf = await _buildCompactTextPdf(
          title: _replaceExtension(fileName, '').replaceAll('_', ' ').trim(),
          text: extractedText.length > cap ? extractedText.substring(0, cap) : extractedText,
        );
        if (compactPdf.length <= targetBytes || cap == 3200) {
          if (compactPdf.length < rawBytes.length || ext == 'doc') {
            return CompressedUploadResult(
              bytes: compactPdf,
              fileName: _replaceExtension(fileName, 'pdf'),
              originalBytesCount: rawBytes.length,
              compressedBytesCount: compactPdf.length,
              contentType: 'application/pdf',
            );
          }
          break;
        }
      }
    }

    return CompressedUploadResult(
      bytes: rawBytes,
      fileName: fileName,
      originalBytesCount: rawBytes.length,
      compressedBytesCount: rawBytes.length,
      contentType: ext == 'doc' ? 'application/msword' : 'application/pdf',
    );
  }

  static Future<Uint8List> _buildCompactTextPdf({required String title, required String text}) async {
    final doc = pw.Document(compress: true);
    final lines = text
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((e) => _asciiSafePdfText(e.trim()))
        .where((e) => e.isNotEmpty)
        .take(360)
        .toList();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(26),
        build: (_) => [
          if (title.isNotEmpty) ...[
            pw.Text(
              _asciiSafePdfText(title),
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
            ),
            pw.SizedBox(height: 6),
            pw.Divider(thickness: 0.8, color: PdfColors.grey400),
            pw.SizedBox(height: 6),
          ],
          ...lines.map(
            (line) => pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 3),
              child: pw.Text(line, style: const pw.TextStyle(fontSize: 9.2, lineSpacing: 1.4)),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<Uint8List?> _buildImagePdf(List<Uint8List> rawImages, {required int targetBytes}) async {
    final usable = rawImages.take(4).toList();
    if (usable.isEmpty) return null;
    final perPageBudget = math.max(5 * 1024, ((targetBytes - 2048) / usable.length).floor());
    final compressedImgs = <Uint8List>[];

    for (final raw in usable) {
      final comp = _compressImage(
        rawBytes: raw,
        fileName: 'page.jpg',
        ext: 'jpg',
        targetBytes: perPageBudget,
        isKycScan: true,
      );
      compressedImgs.add(comp.bytes);
    }

    final doc = pw.Document(compress: true);
    for (final bytes in compressedImgs) {
      final mem = pw.MemoryImage(bytes);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(16),
          build: (_) => pw.Center(child: pw.Image(mem, fit: pw.BoxFit.contain)),
        ),
      );
    }
    final out = await doc.save();
    return out;
  }

  static List<Uint8List> _extractEmbeddedPdfJpegs(Uint8List rawBytes) {
    final found = <Uint8List>[];
    int i = 0;
    while (i < rawBytes.length - 4 && found.length < 4) {
      if (rawBytes[i] == 0xFF && rawBytes[i + 1] == 0xD8 && rawBytes[i + 2] == 0xFF) {
        int j = i + 3;
        while (j < rawBytes.length - 1) {
          if (rawBytes[j] == 0xFF && rawBytes[j + 1] == 0xD9) {
            final slice = Uint8List.sublistView(rawBytes, i, j + 2);
            if (slice.length > 1024 && img.decodeImage(slice) != null) {
              found.add(slice);
            }
            i = j + 2;
            break;
          }
          j++;
        }
        if (j >= rawBytes.length - 1) break;
      } else {
        i++;
      }
    }
    return found;
  }

  static CompressedUploadResult _compressRtf({
    required Uint8List rawBytes,
    required String fileName,
    required int targetBytes,
  }) {
    if (rawBytes.length <= targetBytes) {
      return CompressedUploadResult(
        bytes: rawBytes,
        fileName: fileName,
        originalBytesCount: rawBytes.length,
        compressedBytesCount: rawBytes.length,
        contentType: 'application/rtf',
      );
    }
    var rtf = latin1.decode(rawBytes);
    rtf = rtf.replaceAll(RegExp(r'\{\\\*?\\(pict|object|shppict)[^{}]*(\{[^{}]*\}[^{}]*)*\}', dotAll: true), '');
    rtf = rtf.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
    var out = Uint8List.fromList(latin1.encode(rtf));
    if (out.length > targetBytes) {
      final cut = latin1.decode(out.sublist(0, targetBytes - 2));
      out = Uint8List.fromList(latin1.encode('$cut}'));
    }
    return CompressedUploadResult(
      bytes: out,
      fileName: fileName,
      originalBytesCount: rawBytes.length,
      compressedBytesCount: out.length,
      contentType: 'application/rtf',
    );
  }

  static CompressedUploadResult _compressText({
    required Uint8List rawBytes,
    required String fileName,
    required int targetBytes,
  }) {
    var txt = utf8.decode(rawBytes, allowMalformed: true).replaceAll('\r\n', '\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    var out = Uint8List.fromList(utf8.encode(txt));
    while (out.length > targetBytes && txt.length > 128) {
      txt = txt.substring(0, (txt.length * 0.85).floor());
      out = Uint8List.fromList(utf8.encode(txt));
    }
    return CompressedUploadResult(
      bytes: out,
      fileName: fileName,
      originalBytesCount: rawBytes.length,
      compressedBytesCount: out.length,
      contentType: 'text/plain',
    );
  }

  static img.Image _flattenOntoWhite(img.Image src) {
    final canvas = img.Image(width: src.width, height: src.height, numChannels: 3);
    img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(canvas, src);
    return canvas;
  }

  static img.Image _resizeMaxEdge(img.Image src, int maxEdge) {
    final longest = math.max(src.width, src.height);
    if (longest <= maxEdge) return src;
    final scale = maxEdge / longest;
    final w = math.max(1, (src.width * scale).round());
    final h = math.max(1, (src.height * scale).round());
    return img.copyResize(src, width: w, height: h, interpolation: img.Interpolation.linear);
  }

  static String _asciiSafePdfText(String s) {
    return s
        .replaceAll('•', '-')
        .replaceAll('·', '|')
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('₹', 'INR ')
        .replaceAll(RegExp(r'[^\x20-\x7E]'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
  }

  static String _replaceExtension(String name, String newExt) {
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    return newExt.isEmpty ? base : '$base.$newExt';
  }

  static bool _isZipBytes(Uint8List b) => b.length >= 4 && b[0] == 0x50 && b[1] == 0x4B && b[2] == 0x03 && b[3] == 0x04;

  static String _mimeForExt(String ext) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'pdf':
        return 'application/pdf';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'doc':
        return 'application/msword';
      case 'rtf':
        return 'application/rtf';
      default:
        return 'application/octet-stream';
    }
  }
}

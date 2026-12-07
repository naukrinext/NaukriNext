import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/user_models.dart';

/// Built-in Naukri ATS Resume Maker, Interview Q&A PDF & Digital Offer PDF Engine.
class ResumePdfService {
  const ResumePdfService._();

  static String _pdfSafe(String raw) {
    // Standard Helvetica PDF Type1 font supports WinAnsi/Latin-1; normalize common Unicode
    // punctuation and replace unsupported glyphs (e.g., emojis) to prevent doc.save crashes.
    return raw
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('•', '*')
        .replaceAll('₹', 'Rs.')
        .replaceAll('·', '|')
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll(RegExp(r'[^\x09\x0A\x0D\x20-\x7E\xA0-\xFF]'), '');
  }

  static Future<Uint8List> buildAtsResumePdf({
    required AppProfile account,
    required CandidateProfile profile,
    required List<CandidateSkill> skills,
    required List<CandidateExperience> experiences,
    required List<CandidateEducation> educations,
    required List<CandidateProject> projects,
    String template = 'classic',
  }) async {
    final doc = pw.Document();
    final accent = template == 'modern' ? PdfColor.fromHex('#275DF5') : PdfColor.fromHex('#121224');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) => [
          pw.Text(_pdfSafe(account.fullName).toUpperCase(), style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: accent)),
          if (profile.headline.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            pw.Text(_pdfSafe(profile.headline), style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
          ],
          pw.SizedBox(height: 6),
          pw.Text(
            _pdfSafe([
              account.email,
              if (account.phone != null && account.phone!.isNotEmpty) account.phone!,
              if (profile.currentCityName.isNotEmpty) profile.currentCityName,
              'Notice: ${profile.noticePeriodDays}d',
            ].join('  |  ')),
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
          ),
          pw.Divider(color: accent, thickness: 1.2),

          if (profile.summary.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Text('PROFESSIONAL SUMMARY', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: accent)),
            pw.SizedBox(height: 4),
            pw.Text(_pdfSafe(profile.summary), style: const pw.TextStyle(fontSize: 10, lineSpacing: 2)),
          ],

          if (skills.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('CORE SKILLS', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: accent)),
            pw.SizedBox(height: 4),
            pw.Text(
              _pdfSafe(skills.map((s) => s.isVerifiedBadge ? '${s.skillName} (Verified)' : s.skillName).join('  *  ')),
              style: const pw.TextStyle(fontSize: 10),
            ),
          ],

          if (experiences.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text('WORK EXPERIENCE', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: accent)),
            pw.SizedBox(height: 6),
            ...experiences.map((e) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 8),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Expanded(
                            child: pw.Text(
                              _pdfSafe('${e.designation} - ${e.companyName}'),
                              style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold),
                            ),
                          ),
                          pw.SizedBox(width: 8),
                          pw.Text(
                            '${e.startDate.year} - ${e.isCurrent ? "Present" : (e.endDate?.year.toString() ?? "")}',
                            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey600),
                          ),
                        ],
                      ),
                      if (e.description.isNotEmpty)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 3),
                          child: pw.Text(_pdfSafe(e.description), style: const pw.TextStyle(fontSize: 9.5, lineSpacing: 1.8)),
                        ),
                    ],
                  ),
                )),
          ],

          if (projects.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text('KEY PROJECTS', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: accent)),
            pw.SizedBox(height: 6),
            ...projects.map((p) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(_pdfSafe('${p.title}${p.roleName.isNotEmpty ? " (${p.roleName})" : ""}'), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                      if (p.description.isNotEmpty) pw.Text(_pdfSafe(p.description), style: const pw.TextStyle(fontSize: 9.5)),
                    ],
                  ),
                )),
          ],

          if (educations.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text('EDUCATION', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: accent)),
            pw.SizedBox(height: 6),
            ...educations.map((ed) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Text(_pdfSafe('${ed.degreeName} ${ed.specialization} | ${ed.instituteName}'), style: const pw.TextStyle(fontSize: 9.8)),
                      ),
                      pw.SizedBox(width: 8),
                      pw.Text(_pdfSafe('${ed.passingYear ?? ""} ${ed.gradeValue}'), style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700)),
                    ],
                  ),
                )),
          ],
        ],
      ),
    );
    return doc.save();
  }

  static Future<void> previewOrPrintPdf(Uint8List bytes, String filename) async {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: filename);
  }
}

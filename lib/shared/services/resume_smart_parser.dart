import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

class ParsedExperienceItem {
  const ParsedExperienceItem({
    required this.companyName,
    required this.designation,
    this.employmentType = 'full_time',
    required this.startDate,
    this.endDate,
    this.isCurrent = false,
    this.description = '',
    this.skillsUsed = const [],
  });

  final String companyName;
  final String designation;
  final String employmentType;
  final DateTime startDate;
  final DateTime? endDate;
  final bool isCurrent;
  final String description;
  final List<String> skillsUsed;

  Map<String, dynamic> toMap() => {
        'company_name': companyName,
        'designation': designation,
        'employment_type': employmentType,
        'is_current': isCurrent,
        'start_date': startDate.toIso8601String().split('T').first,
        'end_date': isCurrent ? null : endDate?.toIso8601String().split('T').first,
        'description': description,
        'skills_used': skillsUsed,
      };
}

class ParsedProjectItem {
  const ParsedProjectItem({
    required this.title,
    this.roleName = '',
    this.description = '',
    this.techStack = const [],
    this.projectUrl,
    this.status = 'finished',
  });

  final String title;
  final String roleName;
  final String description;
  final List<String> techStack;
  final String? projectUrl;
  final String status;

  Map<String, dynamic> toMap() => {
        'title': title,
        'role_name': roleName,
        'description': description,
        'tech_stack': techStack,
        'project_url': projectUrl,
        'status': status,
      };
}

class ParsedEducationItem {
  const ParsedEducationItem({
    required this.level,
    required this.degreeName,
    this.specialization = '',
    required this.instituteName,
    this.passingYear,
    this.gradeType = 'cgpa',
    this.gradeValue = '',
  });

  final String level;
  final String degreeName;
  final String specialization;
  final String instituteName;
  final int? passingYear;
  final String gradeType;
  final String gradeValue;

  Map<String, dynamic> toMap() => {
        'level': level,
        'degree_name': degreeName,
        'specialization': specialization,
        'institute_name': instituteName,
        'course_type': 'full_time',
        'passing_year': passingYear,
        'grade_type': gradeType,
        'grade_value': gradeValue,
      };
}

class ParsedCertItem {
  const ParsedCertItem({
    required this.kind,
    required this.title,
    this.issuer = '',
    this.url,
    this.description = '',
  });

  /// One of: 'certification', 'award', 'patent', 'publication', 'online_profile'
  final String kind;
  final String title;
  final String issuer;
  final String? url;
  final String description;

  Map<String, dynamic> toMap() => {
        'kind': kind,
        'title': title,
        'issuer': issuer,
        'url': url,
        'description': description,
      };
}

class ParsedOnlineLink {
  const ParsedOnlineLink({
    required this.platform,
    required this.url,
  });

  final String platform;
  final String url;

  Map<String, dynamic> toMap() => {
        'platform': platform,
        'url': url,
      };
}

class ParsedResumeData {
  const ParsedResumeData({
    required this.rawText,
    required this.wordCount,
    this.fullName,
    this.email,
    this.phone,
    this.city,
    this.headline,
    this.summary,
    this.currentDesignation,
    this.currentCompany,
    this.detectedYears,
    this.skills = const [],
    this.experiences = const [],
    this.projects = const [],
    this.educations = const [],
    this.certifications = const [],
    this.links = const [],
    this.languages = const [],
  });

  final String rawText;
  final int wordCount;
  final String? fullName;
  final String? email;
  final String? phone;
  final String? city;
  final String? headline;
  final String? summary;
  final String? currentDesignation;
  final String? currentCompany;
  final double? detectedYears;
  final List<String> skills;
  final List<ParsedExperienceItem> experiences;
  final List<ParsedProjectItem> projects;
  final List<ParsedEducationItem> educations;
  final List<ParsedCertItem> certifications;
  final List<ParsedOnlineLink> links;
  final List<String> languages;

  int get achievementsCount => certifications.where((c) => c.kind == 'award' || c.kind == 'publication' || c.kind == 'patent').length;
  int get certsOnlyCount => certifications.where((c) => c.kind == 'certification').length;

  int get totalSectionsExtractedCount {
    int count = 0;
    if ((fullName ?? '').isNotEmpty || (phone ?? '').isNotEmpty || (headline ?? '').isNotEmpty) count++;
    if ((summary ?? '').isNotEmpty) count++;
    if (skills.isNotEmpty) count++;
    if (experiences.isNotEmpty) count++;
    if (projects.isNotEmpty) count++;
    if (educations.isNotEmpty) count++;
    if (certifications.isNotEmpty) count++;
    if (links.isNotEmpty) count++;
    return count;
  }

  Map<String, dynamic> toParsedJson() => {
        'detected_name': fullName,
        'detected_email': email,
        'detected_phone': phone,
        'detected_city': city,
        'suggested_headline': headline ?? '',
        'summary': summary ?? '',
        'current_designation': currentDesignation,
        'current_company': currentCompany,
        'detected_years': detectedYears,
        'detected_skills': skills,
        'experiences': experiences.map((e) => e.toMap()).toList(),
        'projects': projects.map((e) => e.toMap()).toList(),
        'educations': educations.map((e) => e.toMap()).toList(),
        'certifications': certifications.map((e) => e.toMap()).toList(),
        'links': links.map((e) => e.toMap()).toList(),
        'languages': languages,
        'extracted_preview': rawText.length > 800 ? rawText.substring(0, 800) : rawText,
        'word_count': wordCount,
      };
}

class ExtractedResumeText {
  const ExtractedResumeText({required this.text, this.links = const []});
  final String text;
  final List<String> links;
}

/// Pure-Dart multi-format resume byte extractor & deep multi-section structured parser.
/// Supports PDF (uncompressed, FlateDecode zlib, ToUnicode CMap, UTF-16BE & clickable /URI links),
/// DOCX (document body, headers/footers, tables, textboxes & hyperlink relationships), RTF & TXT.
class ResumeSmartParser {
  const ResumeSmartParser._();

  static const List<String> _builtInSkills = [
    'Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'Firebase', 'Riverpod', 'Bloc', 'Provider',
    'React', 'React Native', 'Next.js', 'TypeScript', 'JavaScript', 'HTML', 'CSS', 'Tailwind CSS',
    'Angular', 'Vue.js', 'Redux', 'GraphQL', 'REST API', 'Node.js', 'Express.js', 'NestJS',
    'Python', 'Django', 'FastAPI', 'Flask', 'Java', 'Spring Boot', 'Kotlin', 'Swift', 'SwiftUI',
    'Go', 'Golang', 'Rust', 'C++', 'C#', '.NET', 'SQL', 'MySQL', 'MongoDB', 'Redis', 'Elasticsearch',
    'Kafka', 'RabbitMQ', 'Docker', 'Kubernetes', 'AWS', 'GCP', 'Azure', 'Terraform', 'CI/CD',
    'Git', 'GitHub Actions', 'Linux', 'Microservices', 'System Design', 'Distributed Systems',
    'Machine Learning', 'Deep Learning', 'PyTorch', 'TensorFlow', 'LangChain', 'Generative AI',
    'LLM', 'RAG', 'OpenAI', 'NLP', 'Computer Vision', 'Pandas', 'NumPy', 'Scikit-Learn',
    'Power BI', 'Tableau', 'Excel', 'Data Analytics', 'ETL', 'Spark', 'Databricks', 'Snowflake',
    'BigQuery', 'Airflow', 'dbt', 'Figma', 'UI/UX', 'Product Management', 'Agile', 'Scrum',
    'Jira', 'Selenium', 'Cypress', 'Playwright', 'JUnit', 'Unit Testing', 'OAuth', 'JWT',
    'Cybersecurity', 'Android', 'iOS', 'WebSockets', 'gRPC', 'Solidity', 'Prisma',
  ];

  static const List<String> _builtInCities = [
    'Bengaluru', 'Bangalore', 'Hyderabad', 'Pune', 'Mumbai', 'Gurugram', 'Gurgaon', 'Noida',
    'New Delhi', 'Delhi', 'Chennai', 'Kolkata', 'Ahmedabad', 'Kochi', 'Jaipur', 'Chandigarh',
    'Indore', 'Coimbatore', 'Nagpur', 'Bhubaneswar', 'Surat', 'Vadodara', 'Remote',
  ];

  static const int _maxRawFileBytes = 8 * 1024 * 1024;
  static const int _maxZipEntries = 160;
  static const int _maxZipEntryBytes = 4 * 1024 * 1024;
  static const int _maxTotalUncompressedBytes = 16 * 1024 * 1024;
  static const int _maxPdfStreams = 120;
  static const int _maxPdfStreamChars = 2 * 1024 * 1024;

  static Future<ExtractedResumeText> extractFromBytes(Uint8List bytes, {String fileName = ''}) async {
    if (bytes.isEmpty || bytes.length > _maxRawFileBytes) {
      return const ExtractedResumeText(text: '');
    }
    final lower = fileName.toLowerCase();
    final isPdf = lower.endsWith('.pdf') ||
        (bytes.length >= 4 && bytes[0] == 0x25 && bytes[1] == 0x50 && bytes[2] == 0x44 && bytes[3] == 0x46);
    final isZipDocx = lower.endsWith('.docx') ||
        (bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4B && bytes[2] == 0x03 && bytes[3] == 0x04);
    final isRtf = lower.endsWith('.rtf') || (bytes.length >= 5 && latin1.decode(bytes.sublist(0, 5)) == r'{\rtf');

    if (isPdf) {
      return _extractPdfBytes(bytes);
    }
    if (isZipDocx) {
      return _extractDocxBytes(bytes);
    }
    if (isRtf) {
      return _extractRtfBytes(bytes);
    }
    final plain = utf8.decode(bytes, allowMalformed: true).replaceAll('\u0000', '').trim();
    return ExtractedResumeText(text: _cleanExtractedText(plain));
  }

  static ExtractedResumeText _extractRtfBytes(Uint8List bytes) {
    var s = latin1.decode(bytes);
    s = s.replaceAll(RegExp(r'\\par\b|\\line\b'), '\n');
    s = s.replaceAll(RegExp(r'\\tab\b'), '  ');
    s = s.replaceAll(RegExp(r"\\'([0-9a-fA-F]{2})"), ' ');
    s = s.replaceAll(RegExp(r'\\[a-zA-Z]+-?\d* ?'), '');
    s = s.replaceAll('{', '').replaceAll('}', '');
    return ExtractedResumeText(text: _cleanExtractedText(s));
  }

  static ExtractedResumeText _extractDocxBytes(Uint8List bytes) {
    final extractedLinks = <String>{};
    final parts = <String>[];
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final relMap = <String, Map<String, String>>{};
      int entryCount = 0;
      int totalUncompressed = 0;

      for (final f in archive) {
        if (++entryCount > _maxZipEntries) break;
        if (!f.isFile || f.name.contains('..')) continue;
        if (f.size < 0 || f.size > _maxZipEntryBytes) continue;
        final name = f.name;
        if (name.startsWith('word/_rels/') && name.endsWith('.rels')) {
          totalUncompressed += f.size;
          if (totalUncompressed > _maxTotalUncompressedBytes) break;
          try {
            final xmlStr = utf8.decode(f.content, allowMalformed: true);
            final doc = XmlDocument.parse(xmlStr);
            final map = <String, String>{};
            for (final rel in doc.findAllElements('Relationship')) {
              final id = rel.getAttribute('Id') ?? '';
              final target = rel.getAttribute('Target') ?? '';
              if (id.isNotEmpty && target.isNotEmpty && (target.startsWith('http') || target.startsWith('mailto:') || target.contains('.'))) {
                map[id] = target;
                if (target.startsWith('http')) extractedLinks.add(target);
              }
            }
            relMap[name] = map;
          } catch (_) {}
        }
      }

      // Parse headers first (many resumes put Name / Phone / Email / Social Links there), then body, then footers
      final xmlFiles = archive.where((f) {
        if (!f.isFile || !f.name.endsWith('.xml')) return false;
        return f.name == 'word/document.xml' ||
            RegExp(r'^word/header\d*\.xml$').hasMatch(f.name) ||
            RegExp(r'^word/footer\d*\.xml$').hasMatch(f.name);
      }).toList()
        ..sort((a, b) {
          int rank(String n) {
            if (n.contains('header')) return 0;
            if (n == 'word/document.xml') return 1;
            return 2;
          }
          return rank(a.name).compareTo(rank(b.name));
        });

      for (final f in xmlFiles) {
        if (f.name.contains('..') || f.size < 0 || f.size > _maxZipEntryBytes) continue;
        totalUncompressed += f.size;
        if (totalUncompressed > _maxTotalUncompressedBytes) break;
        try {
          final baseName = f.name.split('/').last;
          final rels = relMap['word/_rels/$baseName.rels'] ?? relMap['word/_rels/document.xml.rels'] ?? const <String, String>{};
          final xmlStr = utf8.decode(f.content, allowMalformed: true);
          final doc = XmlDocument.parse(xmlStr);
          final buf = StringBuffer();

          void walkNode(XmlNode node) {
            if (node is XmlElement) {
              final local = node.name.local;
              if (local == 'br' || local == 'cr') {
                buf.write('\n');
                return;
              }
              if (local == 'tab') {
                buf.write('  ');
                return;
              }
              if (local == 't' || local == 'instrText') {
                buf.write(node.innerText);
                return;
              }
              if (local == 'hyperlink') {
                final rid = node.getAttribute('r:id') ?? node.getAttribute('id') ?? '';
                final url = rels[rid];
                if (url != null && url.startsWith('http')) {
                  extractedLinks.add(url);
                }
                for (final child in node.children) {
                  walkNode(child);
                }
                if (url != null && url.startsWith('http')) {
                  buf.write(' ($url) ');
                }
                return;
              }
              for (final child in node.children) {
                walkNode(child);
              }
              if (local == 'tc') {
                buf.write(' | ');
              } else if (local == 'p' || local == 'tr') {
                buf.write('\n');
              }
            }
          }

          walkNode(doc.rootElement);
          final sectionText = _cleanExtractedText(buf.toString());
          if (sectionText.isNotEmpty) parts.add(sectionText);
        } catch (_) {}
      }
    } catch (_) {}

    return ExtractedResumeText(
      text: _cleanExtractedText(parts.join('\n\n')),
      links: extractedLinks.toList(),
    );
  }

  static ExtractedResumeText _extractPdfBytes(Uint8List bytes) {
    final rawLatin = latin1.decode(bytes);
    final links = <String>{};
    final decodedStreams = <String>[];
    final cmap = <String, String>{};

    void scanUris(String s) {
      for (final m in RegExp(r'/URI\s*\(([^)]{4,300})\)').allMatches(s)) {
        final u = _unescapePdfLiteral(m.group(1) ?? '').trim();
        if (u.startsWith('http://') || u.startsWith('https://') || u.startsWith('www.')) {
          links.add(u.startsWith('www.') ? 'https://$u' : u);
        }
      }
      for (final m in RegExp(r'/URI\s*<([0-9A-Fa-f]{8,600})>').allMatches(s)) {
        final decoded = _decodeHexToText(m.group(1) ?? '', const {});
        if (decoded.startsWith('http://') || decoded.startsWith('https://')) {
          links.add(decoded.trim());
        }
      }
    }

    scanUris(rawLatin);

    int searchIdx = 0;
    int streamCount = 0;
    int totalStreamChars = 0;
    while (searchIdx < rawLatin.length && streamCount < _maxPdfStreams && totalStreamChars < _maxPdfStreamChars) {
      streamCount++;
      final sIdx = rawLatin.indexOf('stream', searchIdx);
      if (sIdx == -1) break;
      int dataStart = sIdx + 6;
      if (dataStart < rawLatin.length && rawLatin[dataStart] == '\r' && dataStart + 1 < rawLatin.length && rawLatin[dataStart + 1] == '\n') {
        dataStart += 2;
      } else if (dataStart < rawLatin.length && (rawLatin[dataStart] == '\n' || rawLatin[dataStart] == '\r')) {
        dataStart += 1;
      } else {
        searchIdx = sIdx + 6;
        continue;
      }

      final eIdx = rawLatin.indexOf('endstream', dataStart);
      if (eIdx == -1) break;
      int dataEnd = eIdx;
      while (dataEnd > dataStart && (rawLatin[dataEnd - 1] == '\n' || rawLatin[dataEnd - 1] == '\r')) {
        dataEnd--;
      }

      final rawSlice = bytes.sublist(dataStart, dataEnd);
      Uint8List? inflated;
      try {
        inflated = const ZLibDecoder().decodeBytes(rawSlice, maxOutputSize: 4 * 1024 * 1024);
      } catch (_) {
        try {
          inflated = const ZLibDecoder().decodeBytes(rawSlice, raw: true, maxOutputSize: 4 * 1024 * 1024);
        } catch (_) {}
      }

      final streamStr = inflated != null ? latin1.decode(inflated) : rawLatin.substring(dataStart, dataEnd);
      totalStreamChars += streamStr.length;
      if (totalStreamChars > _maxPdfStreamChars) break;
      scanUris(streamStr);

      if (streamStr.contains('beginbfchar') || streamStr.contains('beginbfrange')) {
        _extractCmapMappings(streamStr, cmap);
      }
      if (streamStr.contains('BT') || streamStr.contains('Tj') || streamStr.contains('TJ')) {
        decodedStreams.add(streamStr);
      }
      searchIdx = eIdx + 9;
    }

    final textParts = <String>[];
    for (final st in decodedStreams) {
      textParts.addAll(_extractTextFromPdfStream(st, cmap));
    }
    var combined = _cleanExtractedText(textParts.join());

    // Fallback when fonts are embedded without clear streams
    if (combined.length < 40) {
      final rawRuns = RegExp(r'[A-Za-z0-9@._+#:/|,-]{3,}(?: [A-Za-z0-9@._+#:/|,-]+)*')
          .allMatches(rawLatin)
          .map((m) => m.group(0)!)
          .where((r) => !RegExp(r'^(obj|endobj|stream|endstream|xref|trailer|startxref|FlateDecode|Type|Page|Font|FontDescriptor|MediaBox|Resources|Contents)$').hasMatch(r))
          .take(500)
          .toList();
      if (rawRuns.isNotEmpty) {
        combined = _cleanExtractedText(rawRuns.join('\n'));
      }
    }

    return ExtractedResumeText(text: combined, links: links.toList());
  }

  static void _extractCmapMappings(String text, Map<String, String> cmap) {
    for (final blk in RegExp(r'beginbfchar([\s\S]*?)endbfchar').allMatches(text)) {
      for (final p in RegExp(r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>').allMatches(blk.group(1) ?? '')) {
        final src = (p.group(1) ?? '').toUpperCase();
        final dstHex = (p.group(2) ?? '').toUpperCase();
        final dst = _hexCodeUnitsToString(dstHex);
        if (src.isNotEmpty && dst.isNotEmpty) cmap[src] = dst;
      }
    }
    for (final blk in RegExp(r'beginbfrange([\s\S]*?)endbfrange').allMatches(text)) {
      final lines = (blk.group(1) ?? '').split(RegExp(r'\r?\n'));
      for (final line in lines) {
        final single = RegExp(r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>').firstMatch(line);
        if (single != null) {
          final start = int.tryParse(single.group(1)!, radix: 16) ?? 0;
          final end = int.tryParse(single.group(2)!, radix: 16) ?? 0;
          var dstCode = int.tryParse(single.group(3)!, radix: 16) ?? 0;
          final padLen = single.group(1)!.length;
          if (end >= start && end - start <= 256) {
            for (int c = start; c <= end; c++, dstCode++) {
              cmap[c.toRadixString(16).toUpperCase().padLeft(padLen, '0')] = String.fromCharCode(dstCode);
            }
          }
          continue;
        }
        final arr = RegExp(r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*\[([^\]]+)\]').firstMatch(line);
        if (arr != null) {
          final start = int.tryParse(arr.group(1)!, radix: 16) ?? 0;
          final padLen = arr.group(1)!.length;
          final items = RegExp(r'<([0-9A-Fa-f]+)>').allMatches(arr.group(3) ?? '').map((m) => m.group(1)!).toList();
          for (int k = 0; k < items.length && k <= 256; k++) {
            final dst = _hexCodeUnitsToString(items[k].toUpperCase());
            if (dst.isNotEmpty) {
              cmap[(start + k).toRadixString(16).toUpperCase().padLeft(padLen, '0')] = dst;
            }
          }
        }
      }
    }
  }

  static String _hexCodeUnitsToString(String hex) {
    final buf = StringBuffer();
    if (hex.length >= 4 && hex.length % 4 == 0) {
      for (int i = 0; i + 3 < hex.length; i += 4) {
        final code = int.tryParse(hex.substring(i, i + 4), radix: 16) ?? 0;
        if (code >= 32) buf.writeCharCode(code);
      }
      return buf.toString();
    }
    if (hex.length == 2) {
      final code = int.tryParse(hex, radix: 16) ?? 0;
      if (code >= 32) return String.fromCharCode(code);
    }
    return '';
  }

  static String _decodeHexToText(String hexRaw, Map<String, String> cmap) {
    final hex = hexRaw.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (hex.isEmpty) return '';
    if (hex.startsWith('FEFF')) {
      final buf = StringBuffer();
      for (int i = 4; i + 3 < hex.length; i += 4) {
        final code = int.tryParse(hex.substring(i, i + 4), radix: 16) ?? 0;
        if (code >= 32) buf.writeCharCode(code);
      }
      return buf.toString();
    }
    if (cmap.isNotEmpty && hex.length >= 4 && hex.length % 4 == 0) {
      final mapped = StringBuffer();
      int hits = 0;
      for (int i = 0; i + 3 < hex.length; i += 4) {
        final key = hex.substring(i, i + 4);
        final v = cmap[key];
        if (v != null) {
          mapped.write(v);
          hits++;
        } else {
          final code = int.tryParse(key, radix: 16) ?? 0;
          if (code >= 32 && code <= 126) mapped.writeCharCode(code);
        }
      }
      if (hits > 0) return mapped.toString();
    }
    final out = StringBuffer();
    for (int i = 0; i + 1 < hex.length; i += 2) {
      final k2 = hex.substring(i, i + 2);
      if (cmap.containsKey(k2)) {
        out.write(cmap[k2]);
      } else {
        final b = int.tryParse(k2, radix: 16) ?? 0;
        if (b >= 32 && b <= 126) out.writeCharCode(b);
      }
    }
    return out.toString();
  }

  static String _unescapePdfLiteral(String raw) {
    final out = StringBuffer();
    for (int i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (ch != r'\') {
        out.write(ch);
        continue;
      }
      i++;
      if (i >= raw.length) break;
      final esc = raw[i];
      if (esc == 'n') {
        out.write('\n');
      } else if (esc == 'r' || esc == 't') {
        out.write(' ');
      } else if (esc == '(' || esc == ')' || esc == r'\') {
        out.write(esc);
      } else if (RegExp(r'[0-7]').hasMatch(esc)) {
        final sliceEnd = math.min(raw.length, i + 3);
        final oct = RegExp(r'^[0-7]{1,3}').stringMatch(raw.substring(i, sliceEnd)) ?? esc;
        final code = int.tryParse(oct, radix: 8) ?? 0;
        if (code >= 32) out.writeCharCode(code);
        i += oct.length - 1;
      } else {
        out.write(esc);
      }
    }
    return out.toString();
  }

  static List<String> _extractTextFromPdfStream(String streamText, Map<String, String> cmap) {
    final chunks = <String>[];
    final btMatches = RegExp(r'\bBT\b([\s\S]*?)\bET\b').allMatches(streamText).map((m) => m.group(1) ?? '').toList();
    final targets = btMatches.isNotEmpty ? btMatches : [streamText];

    for (final blk in targets) {
      double? lastY;
      int i = 0;
      while (i < blk.length) {
        final ch = blk[i];
        if (ch == '(') {
          int depth = 1;
          int j = i + 1;
          while (j < blk.length && depth > 0) {
            if (blk[j] == r'\') {
              j += 2;
              continue;
            }
            if (blk[j] == '(') {
              depth++;
            } else if (blk[j] == ')') {
              depth--;
            }
            j++;
          }
          final rawLit = blk.substring(i + 1, math.max(i + 1, j - 1));
          final decoded = _unescapePdfLiteral(rawLit);
          if (decoded.isNotEmpty) chunks.add(decoded);
          i = j;
        } else if (ch == '<' && i + 1 < blk.length && blk[i + 1] != '<') {
          final end = blk.indexOf('>', i + 1);
          if (end > i) {
            final decoded = _decodeHexToText(blk.substring(i + 1, end), cmap);
            if (decoded.isNotEmpty) chunks.add(decoded);
            i = end + 1;
          } else {
            i++;
          }
        } else {
          // Track Td / TD / T* / Tm line-feeds accurately so section headers remain on clean lines
          if (blk.startsWith('T*', i)) {
            chunks.add('\n');
            i += 2;
            continue;
          }
          if (blk.startsWith('Td', i) || blk.startsWith('TD', i)) {
            final lookback = blk.substring(math.max(0, i - 32), i);
            final nums = RegExp(r'-?\d+(?:\.\d+)?').allMatches(lookback).map((m) => double.tryParse(m.group(0)!) ?? 0).toList();
            final dy = nums.isNotEmpty ? nums.last : 0.0;
            chunks.add(dy.abs() >= 2.0 ? '\n' : ' ');
            i += 2;
            continue;
          }
          if (blk.startsWith('Tm', i)) {
            final lookback = blk.substring(math.max(0, i - 48), i);
            final nums = RegExp(r'-?\d+(?:\.\d+)?').allMatches(lookback).map((m) => double.tryParse(m.group(0)!) ?? 0).toList();
            if (nums.isNotEmpty) {
              final curY = nums.last;
              if (lastY != null && (lastY - curY).abs() >= 2.5) {
                chunks.add('\n');
              } else if (lastY != null) {
                chunks.add(' ');
              }
              lastY = curY;
            }
            i += 2;
            continue;
          }
          if (blk.startsWith('TJ', i) || blk.startsWith('Tj', i)) {
            // Word spacing handled by font kerning/spaces; add subtle break only when followed by newline
            i += 2;
            continue;
          }
          i++;
        }
      }
      chunks.add('\n');
    }
    return chunks;
  }

  static String _cleanExtractedText(String input) {
    final normalized = input
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll('\u00A0', ' ')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r' *\n *'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    return normalized;
  }

  /// Parses raw resume text + extracted links + taxonomy skills into full structured profile data.
  static ParsedResumeData parse(
    String textInput, {
    List<String> extractedLinks = const [],
    List<String> skillCatalog = const [],
    List<String> cityCatalog = const [],
  }) {
    final cleaned = _cleanExtractedText(textInput);
    final lines = cleaned.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

    final emailMatch = RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}').firstMatch(cleaned);
    final email = emailMatch?.group(0);

    final phoneMatch = RegExp(r'(?:\+91[\s-]?|\+\d{1,3}[\s-]?)?[6-9]\d{4}[\s-]?\d{5}\b|(?:\+\d{1,3}[\s-]?)?\(?\d{3}\)?[\s.-]?\d{3}[\s.-]?\d{4}\b').firstMatch(cleaned);
    final phone = phoneMatch?.group(0)?.replaceAll(RegExp(r'\s+'), ' ').trim();

    // Split text into semantic sections
    final sections = _splitIntoSections(lines);
    final headerLines = sections['_header'] ?? lines.take(12).toList();

    // 1. Candidate Name
    final fullName = _detectFullName(headerLines, email: email, phone: phone);

    // 2. City
    final allCities = {..._builtInCities, ...cityCatalog}.toList();
    final city = _detectCity(headerLines.join(' · '), allCities) ?? _detectCity(cleaned.substring(0, math.min(cleaned.length, 600)), allCities);

    // 3. Links / Online Profiles
    final links = _extractLinks(cleaned, extraUrls: extractedLinks);
    final linkCertItems = links
        .map((l) => ParsedCertItem(
              kind: 'online_profile',
              title: l.platform,
              issuer: l.platform,
              url: l.url,
              description: 'Imported from resume',
            ))
        .toList();

    // 4. Skills (from taxonomy + built-in + explicit Skills section tokens)
    final skillsSet = <String>{};
    final combinedSkillBank = <String>{..._builtInSkills, ...skillCatalog};
    for (final term in combinedSkillBank) {
      if (_matchSkillTerm(cleaned, term)) {
        skillsSet.add(term.trim());
      }
    }
    for (final rawLine in sections['skills'] ?? const <String>[]) {
      var line = rawLine.replaceFirst(RegExp(r'^[-•●▪▸*]+\s*'), '');
      final colonIdx = line.indexOf(':');
      if (colonIdx > 0 && colonIdx < 32) {
        line = line.substring(colonIdx + 1);
      }
      for (final token in line.split(RegExp(r'[,|•;/]+'))) {
        final t = token.trim();
        if (t.length >= 2 && t.length <= 32 && !RegExp(r'\d{4}').hasMatch(t) && t.split(' ').length <= 3) {
          if (!t.toLowerCase().contains('skill') && !t.toLowerCase().contains('proficiency')) {
            skillsSet.add(t);
          }
        }
      }
    }
    final skills = skillsSet.toList();

    // 5. Work Experiences
    final experiences = _parseExperiences(sections['experience'] ?? const [], skills);

    // 6. Projects
    final projects = _parseProjects(sections['projects'] ?? const [], skills);

    // 7. Education / Studies
    final educations = _parseEducations(sections['education'] ?? const []);

    // 8. Certifications, Achievements, Awards, Publications
    final certsAndAwards = <ParsedCertItem>[
      ..._parseCertItems(sections['certifications'] ?? const [], defaultKind: 'certification'),
      ..._parseCertItems(sections['achievements'] ?? const [], defaultKind: 'award'),
      ...linkCertItems,
    ];

    // 9. Summary / Objective
    final summary = _parseSummary(sections['summary'] ?? const [], headerLines, fullName: fullName);

    // 10. Languages
    final languages = _parseLanguages(sections['languages'] ?? const []);

    // 11. Experience Years & Current Designation/Company
    double? detectedYears = _computeExperienceYears(cleaned, experiences);
    final latestExp = experiences.isNotEmpty ? experiences.first : null;
    final currentDesignation = latestExp?.designation;
    final currentCompany = latestExp?.companyName;

    // 12. Headline
    final headline = _detectOrSynthesizeHeadline(
      headerLines: headerLines,
      fullName: fullName,
      email: email,
      phone: phone,
      designation: currentDesignation,
      detectedYears: detectedYears,
      skills: skills,
    );

    final words = cleaned.isEmpty ? 0 : cleaned.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

    return ParsedResumeData(
      rawText: cleaned,
      wordCount: words,
      fullName: fullName,
      email: email,
      phone: phone,
      city: city,
      headline: headline,
      summary: summary,
      currentDesignation: currentDesignation,
      currentCompany: currentCompany,
      detectedYears: detectedYears,
      skills: skills,
      experiences: experiences,
      projects: projects,
      educations: educations,
      certifications: certsAndAwards,
      links: links,
      languages: languages,
    );
  }

  static bool _matchSkillTerm(String corpus, String term) {
    final cleaned = term.trim().toLowerCase();
    if (cleaned.isEmpty) return false;
    final escaped = RegExp.escape(cleaned);
    final rx = RegExp('(?<![a-z0-9_+#.])$escaped(?![a-z0-9_+#.])', caseSensitive: false);
    return rx.hasMatch(corpus);
  }

  static Map<String, List<String>> _splitIntoSections(List<String> lines) {
    final map = <String, List<String>>{'_header': []};
    String current = '_header';

    for (final raw in lines) {
      final detected = _classifyHeading(raw);
      if (detected != null) {
        current = detected.key;
        map.putIfAbsent(current, () => []);
        if (detected.inlineRest != null && detected.inlineRest!.isNotEmpty) {
          map[current]!.add(detected.inlineRest!);
        }
      } else {
        map.putIfAbsent(current, () => []).add(raw);
      }
    }
    return map;
  }

  static ({String key, String? inlineRest})? _classifyHeading(String rawLine) {
    final trimmed = rawLine.replaceAll(RegExp(r'^[#*\-_=•\d.)\s]+'), '').replaceAll(RegExp(r'[\s_=—-]+$'), '').trim();
    if (trimmed.isEmpty || trimmed.length > 52) return null;

    // Split optional "HEADING: inline content"
    String candidate = trimmed;
    String? inlineRest;
    final colonIdx = trimmed.indexOf(':');
    if (colonIdx > 2 && colonIdx < 32) {
      candidate = trimmed.substring(0, colonIdx).trim();
      final after = trimmed.substring(colonIdx + 1).trim();
      if (after.isNotEmpty) inlineRest = after;
    }

    final lower = candidate.toLowerCase();
    if (RegExp(r'^(professional\s+summary|executive\s+summary|profile\s+summary|career\s+summary|summary|about\s*me|profile|career\s+objective|objective|overview)$').hasMatch(lower)) {
      return (key: 'summary', inlineRest: inlineRest);
    }
    if (RegExp(r'^(technical\s+skills|core\s+skills|key\s+skills|skills|skills\s*&\s*tools|core\s+competencies|technologies|tech\s+stack|programming\s+languages|tools\s*&\s*technologies)$').hasMatch(lower)) {
      return (key: 'skills', inlineRest: inlineRest);
    }
    if (RegExp(r'^(work\s+experience|professional\s+experience|experience|employment\s+history|career\s+history|work\s+history|internships?|experience\s*&\s*internships)$').hasMatch(lower)) {
      return (key: 'experience', inlineRest: inlineRest);
    }
    if (RegExp(r'^(projects|key\s+projects|personal\s+projects|academic\s+projects|featured\s+projects|notable\s+projects|project\s+work|software\s+projects)$').hasMatch(lower)) {
      return (key: 'projects', inlineRest: inlineRest);
    }
    if (RegExp(r'^(education|educational\s+qualifications?|academic\s+background|academics|studies|qualifications?|scholastic\s+record)$').hasMatch(lower)) {
      return (key: 'education', inlineRest: inlineRest);
    }
    if (RegExp(r'^(certifications?|certificates?|licenses?\s*&\s*certifications?|courses?\s*&\s*certifications?|trainings?\s*&\s*certifications?)$').hasMatch(lower)) {
      return (key: 'certifications', inlineRest: inlineRest);
    }
    if (RegExp(r'^(achievements?|awards?|honors?\s*&\s*awards?|accomplishments?|recognitions?|hackathons?|publications?|patents?|awards?\s*&\s*achievements?)$').hasMatch(lower)) {
      return (key: 'achievements', inlineRest: inlineRest);
    }
    if (RegExp(r'^(languages|spoken\s+languages|known\s+languages)$').hasMatch(lower)) {
      return (key: 'languages', inlineRest: inlineRest);
    }
    return null;
  }

  static String? _detectFullName(List<String> headerLines, {String? email, String? phone}) {
    for (final raw in headerLines.take(6)) {
      var line = raw.split(RegExp(r'\s*[|•]\s*')).first.trim();
      line = line.replaceAll(RegExp(r'^\W+|\W+$'), '').trim();
      if (line.length < 3 || line.length > 48) continue;
      final lower = line.toLowerCase();
      if (lower.contains('resume') || lower.contains('curriculum vitae') || lower == 'cv') continue;
      if (email != null && line.contains(email)) continue;
      if (phone != null && line.contains(phone)) continue;
      if (line.contains('@') || line.contains('http') || RegExp(r'\d').hasMatch(line)) continue;
      final words = line.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      if (words.length >= 2 && words.length <= 4 && words.every((w) => RegExp(r"^[A-Za-z][A-Za-z.'-]*$").hasMatch(w))) {
        // Normalize ALL CAPS names cleanly
        if (line == line.toUpperCase()) {
          return words.map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase()).join(' ');
        }
        return words.join(' ');
      }
    }
    return null;
  }

  static String? _detectCity(String text, List<String> cities) {
    for (final c in cities) {
      if (_matchSkillTerm(text, c)) {
        return c == 'Bangalore' ? 'Bengaluru' : (c == 'Gurgaon' ? 'Gurugram' : c);
      }
    }
    return null;
  }

  static List<ParsedOnlineLink> _extractLinks(String text, {List<String> extraUrls = const []}) {
    final urls = <String>{...extraUrls};
    for (final m in RegExp(r'https?://[^\s<>")\]\}]+', caseSensitive: false).allMatches(text)) {
      urls.add(m.group(0)!.replaceAll(RegExp(r'[.,;)\]]+$'), ''));
    }
    for (final m in RegExp(
      r'\b((?:linkedin\.com/in|github\.com|leetcode\.com|kaggle\.com|hackerrank\.com|behance\.net|dribbble\.com|medium\.com|gitlab\.com)/[A-Za-z0-9_.\-/]+)',
      caseSensitive: false,
    ).allMatches(text)) {
      urls.add('https://${m.group(1)!.replaceAll(RegExp(r'[.,;)\]]+$'), '')}');
    }

    final seen = <String>{};
    final result = <ParsedOnlineLink>[];
    for (final raw in urls) {
      final normalized = raw.trim().replaceAll(RegExp(r'/+$'), '');
      if (normalized.length < 10) continue;
      final key = normalized.toLowerCase();
      if (seen.contains(key)) continue;
      seen.add(key);
      final platform = _classifyLinkPlatform(key);
      result.add(ParsedOnlineLink(platform: platform, url: normalized));
    }
    return result;
  }

  static String _classifyLinkPlatform(String urlLower) {
    if (urlLower.contains('linkedin.com')) return 'LinkedIn Profile';
    if (urlLower.contains('github.com')) return 'GitHub Profile';
    if (urlLower.contains('gitlab.com')) return 'GitLab Profile';
    if (urlLower.contains('leetcode.com')) return 'LeetCode Profile';
    if (urlLower.contains('hackerrank.com')) return 'HackerRank Profile';
    if (urlLower.contains('kaggle.com')) return 'Kaggle Profile';
    if (urlLower.contains('behance.net') || urlLower.contains('dribbble.com')) return 'Design Portfolio';
    if (urlLower.contains('medium.com')) return 'Medium Blog';
    if (urlLower.contains('coursera.org') || urlLower.contains('udemy.com') || urlLower.contains('credly.com')) {
      return 'Credential Link';
    }
    return 'Portfolio / Website';
  }

  static final RegExp _dateRangeRx = RegExp(
    r'((?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)[.,\s\x27]*\d{2,4}|\d{1,2}/\d{4}|\b(?:19\d{2}|20\d{2})\b)\s*(?:-|–|—|to)\s*(present|current|now|till\s*date|ongoing|(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)[.,\s\x27]*\d{2,4}|\d{1,2}/\d{4}|\b(?:19\d{2}|20\d{2})\b)',
    caseSensitive: false,
  );

  static DateTime? _parseMonthYearToken(String token, {bool isEnd = false}) {
    final t = token.trim().toLowerCase();
    if (t.contains('present') || t.contains('current') || t == 'now' || t.contains('till date') || t.contains('ongoing')) {
      return null;
    }
    const months = {
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
      'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
    };
    final mySlash = RegExp(r'^(\d{1,2})/(\d{4})$').firstMatch(t);
    if (mySlash != null) {
      final m = int.parse(mySlash.group(1)!).clamp(1, 12);
      final y = int.parse(mySlash.group(2)!);
      return DateTime(y, m, 1);
    }
    final yrOnly = RegExp(r'^(19\d{2}|20\d{2})$').firstMatch(t);
    if (yrOnly != null) {
      final y = int.parse(yrOnly.group(1)!);
      return DateTime(y, isEnd ? 12 : 1, 1);
    }
    final yrMatch = RegExp(r'\b(19\d{2}|20\d{2})\b').firstMatch(t);
    final shortYr = RegExp(r"'(\d{2})\b").firstMatch(t);
    final year = yrMatch != null
        ? int.parse(yrMatch.group(1)!)
        : (shortYr != null ? 2000 + int.parse(shortYr.group(1)!) : null);
    if (year == null) return null;
    int month = 1;
    for (final entry in months.entries) {
      if (t.contains(entry.key)) {
        month = entry.value;
        break;
      }
    }
    return DateTime(year, month, 1);
  }

  static List<ParsedExperienceItem> _parseExperiences(List<String> lines, List<String> allSkills) {
    if (lines.isEmpty) return const [];
    final blocks = <List<String>>[];
    List<String> current = [];

    for (final line in lines) {
      final isBullet = RegExp(r'^[-•●▪▸*]\s+').hasMatch(line);
      final hasDateRange = _dateRangeRx.hasMatch(line);
      if (!isBullet && hasDateRange && current.isNotEmpty) {
        final prevIsNonBulletNoDate = !RegExp(r'^[-•●▪▸*]\s+').hasMatch(current.last) && !_dateRangeRx.hasMatch(current.last);
        if (current.length == 1 && prevIsNonBulletNoDate) {
          // Date belongs to the first job title line already in current
          current.add(line);
        } else if (current.length >= 2 && prevIsNonBulletNoDate) {
          // Carry over previous non-bullet header line onto the next experience block
          final carried = current.removeLast();
          if (current.isNotEmpty) blocks.add(current);
          current = [carried, line];
        } else {
          blocks.add(current);
          current = [line];
        }
      } else {
        current.add(line);
      }
    }
    if (current.isNotEmpty) blocks.add(current);

    final out = <ParsedExperienceItem>[];
    for (final blk in blocks) {
      if (blk.isEmpty) continue;
      final fullBlkText = blk.join('\n');
      final dateMatch = _dateRangeRx.firstMatch(fullBlkText);
      DateTime startDt = DateTime(DateTime.now().year - 1, 1, 1);
      DateTime? endDt;
      bool isCurrent = false;

      if (dateMatch != null) {
        final sParsed = _parseMonthYearToken(dateMatch.group(1)!);
        if (sParsed != null) startDt = sParsed;
        final endRaw = (dateMatch.group(2) ?? '').toLowerCase();
        if (endRaw.contains('present') || endRaw.contains('current') || endRaw == 'now' || endRaw.contains('ongoing') || endRaw.contains('till')) {
          isCurrent = true;
        } else {
          endDt = _parseMonthYearToken(endRaw, isEnd: true);
        }
      }

      final nonBullets = blk
          .where((l) => !RegExp(r'^[-•●▪▸*]\s+').hasMatch(l))
          .map((l) => l.replaceAll(_dateRangeRx, '').replaceAll(RegExp(r'[|()]+$'), '').trim())
          .where((l) => l.isNotEmpty)
          .toList();

      String designation = '';
      String company = '';
      if (nonBullets.isNotEmpty) {
        final first = nonBullets.first;
        final splitMatch = RegExp(r'\s*(?:@|\bat\b|\||—|–| - )\s*', caseSensitive: false).firstMatch(first);
        if (splitMatch != null) {
          final p1 = first.substring(0, splitMatch.start).trim();
          final p2 = first.substring(splitMatch.end).trim();
          if (p1.isNotEmpty && p2.isNotEmpty) {
            final p2LooksRole = RegExp(r'(engineer|developer|architect|manager|lead|intern|analyst|designer|consultant|director|specialist)', caseSensitive: false).hasMatch(p2) &&
                !RegExp(r'(engineer|developer|architect|manager|lead|intern|analyst|designer|consultant|director|specialist)', caseSensitive: false).hasMatch(p1);
            if (p2LooksRole) {
              company = p1;
              designation = p2;
            } else {
              designation = p1;
              company = p2;
            }
          }
        } else if (nonBullets.length >= 2) {
          final l1 = nonBullets[0];
          final l2 = nonBullets[1];
          final l2LooksRole = RegExp(r'(engineer|developer|architect|manager|lead|intern|analyst|designer|consultant|director)', caseSensitive: false).hasMatch(l2) &&
              !RegExp(r'(engineer|developer|architect|manager|lead|intern|analyst|designer|consultant|director)', caseSensitive: false).hasMatch(l1);
          if (l2LooksRole) {
            company = l1;
            designation = l2;
          } else {
            designation = l1;
            company = l2;
          }
        } else {
          designation = first;
          company = 'Employer';
        }
      }

      if (designation.isEmpty && company.isEmpty) continue;
      if (company.isEmpty) company = 'Employer';
      if (designation.isEmpty) designation = 'Software Engineer';

      final bullets = blk
          .where((l) => RegExp(r'^[-•●▪▸*]\s+').hasMatch(l) || (!nonBullets.contains(l) && !_dateRangeRx.hasMatch(l)))
          .map((l) => l.replaceFirst(RegExp(r'^[-•●▪▸*]\s+'), '').trim())
          .where((l) => l.isNotEmpty)
          .join(' • ');

      final empType = RegExp(r'\bintern(ship)?\b|trainee', caseSensitive: false).hasMatch('$designation $fullBlkText')
          ? 'internship'
          : (RegExp(r'\bfreelance\b', caseSensitive: false).hasMatch(fullBlkText) ? 'freelance' : 'full_time');

      final matchedSkills = allSkills.where((s) => _matchSkillTerm(fullBlkText, s)).take(10).toList();

      out.add(ParsedExperienceItem(
        companyName: company.length > 90 ? company.substring(0, 90) : company,
        designation: designation.length > 90 ? designation.substring(0, 90) : designation,
        employmentType: empType,
        startDate: startDt,
        endDate: endDt,
        isCurrent: isCurrent,
        description: bullets.length > 700 ? bullets.substring(0, 700) : bullets,
        skillsUsed: matchedSkills,
      ));
    }
    return out;
  }

  static List<ParsedProjectItem> _parseProjects(List<String> lines, List<String> allSkills) {
    if (lines.isEmpty) return const [];
    final blocks = <List<String>>[];
    List<String> current = [];

    for (final line in lines) {
      final isBullet = RegExp(r'^[-•●▪▸*]\s+').hasMatch(line);
      final isPureUrl = RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(line);
      final looksTitle = !isBullet &&
          !isPureUrl &&
          (line.contains('|') ||
              line.contains('—') ||
              line.contains(' - ') ||
              (line.length <= 75 && current.any((l) => RegExp(r'^[-•●▪▸*]\s+').hasMatch(l))));
      if (looksTitle && current.isNotEmpty) {
        blocks.add(current);
        current = [line];
      } else {
        current.add(line);
      }
    }
    if (current.isNotEmpty) blocks.add(current);

    final out = <ParsedProjectItem>[];
    for (final blk in blocks) {
      if (blk.isEmpty) continue;
      final header = blk.first.replaceFirst(RegExp(r'^[-•●▪▸*]\s+'), '').trim();
      final blkText = blk.join('\n');
      final urlMatch = RegExp(r'https?://[^\s<>")\]\}]+').firstMatch(blkText);

      var title = header
          .replaceAll(RegExp(r'https?://[^\s<>")\]\}]+'), '')
          .replaceAll(_dateRangeRx, '')
          .trim();
      final stackHint = <String>[];
      final pipeIdx = title.indexOf('|');
      if (pipeIdx > 2) {
        final right = title.substring(pipeIdx + 1).trim();
        title = title.substring(0, pipeIdx).trim();
        for (final t in right.split(RegExp(r'[,/•]+'))) {
          final clean = t.trim();
          if (clean.length >= 2 && clean.length <= 28 && !clean.toLowerCase().contains('link')) {
            stackHint.add(clean);
          }
        }
      }
      title = title.replaceAll(RegExp(r'[-—:|()\s]+$'), '').trim();
      if (title.length < 3) continue;

      final matchedStack = <String>{
        ...stackHint,
        ...allSkills.where((s) => _matchSkillTerm(blkText, s)),
      }.take(10).toList();

      final desc = blk
          .skip(1)
          .map((l) => l.replaceFirst(RegExp(r'^[-•●▪▸*]\s+'), '').trim())
          .where((l) => l.isNotEmpty)
          .join(' • ');

      out.add(ParsedProjectItem(
        title: title.length > 90 ? title.substring(0, 90) : title,
        roleName: 'Developer / Builder',
        description: desc.length > 600 ? desc.substring(0, 600) : desc,
        techStack: matchedStack,
        projectUrl: urlMatch?.group(0),
      ));
    }
    return out;
  }

  static List<ParsedEducationItem> _parseEducations(List<String> lines) {
    if (lines.isEmpty) return const [];
    final degreeRx = RegExp(
      r'\b(B\.?\s?Tech|B\.?\s?E\.?|M\.?\s?Tech|M\.?\s?E\.?|MCA|BCA|MBA|PGDM|B\.?\s?Sc|M\.?\s?Sc|B\.?\s?Com|Ph\.?\s?D|Doctorate|Diploma|Bachelor(?:\s+of\s+[A-Za-z]+)?|Master(?:\s+of\s+[A-Za-z]+)?|Class\s*(?:XII|12th|X|10th)|12th|10th|HSC|SSC|CBSE|ICSE|Intermediate)\b',
      caseSensitive: false,
    );
    final instRx = RegExp(
      r'\b(University|Institute|IIT|NIT|IIIT|BITS|College|School|Academy|Polytechnic|Vidyalaya)\b',
      caseSensitive: false,
    );

    final blocks = <List<String>>[];
    List<String> current = [];
    for (final line in lines) {
      final hasDeg = degreeRx.hasMatch(line);
      final hasInst = instRx.hasMatch(line);
      if ((hasDeg || hasInst) && current.isNotEmpty && (current.any(degreeRx.hasMatch) && (hasDeg || !current.any(instRx.hasMatch)))) {
        // If current already has degree + inst and new line starts a fresh entry
        if (current.any(instRx.hasMatch) || hasDeg) {
          blocks.add(current);
          current = [line];
          continue;
        }
      }
      current.add(line);
    }
    if (current.isNotEmpty) blocks.add(current);

    final out = <ParsedEducationItem>[];
    for (final blk in blocks) {
      final joined = blk.join(' · ');
      final degMatch = degreeRx.firstMatch(joined);
      final degree = degMatch?.group(0)?.trim() ?? '';
      if (degree.isEmpty && !instRx.hasMatch(joined)) continue;

      final yrMatches = RegExp(r'\b(199\d|20[0-3]\d)\b').allMatches(joined).map((m) => int.parse(m.group(1)!)).toList();
      final passingYear = yrMatches.isNotEmpty ? yrMatches.reduce(math.max) : null;

      String gradeType = 'cgpa';
      String gradeValue = '';
      final cgpaM = RegExp(r'(?:CGPA|GPA|CPI)\s*[:\-]?\s*(\d(?:\.\d{1,2})?(?:\s*/\s*\d{1,2})?)', caseSensitive: false).firstMatch(joined);
      final pctM = RegExp(r'(\d{2}(?:\.\d{1,2})?\s*%)').firstMatch(joined);
      if (cgpaM != null) {
        gradeType = 'cgpa';
        gradeValue = cgpaM.group(1)!.replaceAll(' ', '');
      } else if (pctM != null) {
        gradeType = 'percentage';
        gradeValue = pctM.group(1)!.replaceAll(' ', '');
      }

      String inst = blk.where((l) => instRx.hasMatch(l)).firstOrNull ?? '';
      if (inst.contains('|')) {
        inst = inst.split('|').firstWhere((p) => instRx.hasMatch(p), orElse: () => inst).trim();
      } else if (inst.contains(',')) {
        final parts = inst.split(',');
        inst = parts.firstWhere((p) => instRx.hasMatch(p), orElse: () => parts.first).trim();
      }
      inst = inst.replaceAll(_dateRangeRx, '').replaceAll(RegExp(r'\b(199\d|20[0-3]\d)\b'), '').trim();
      if (inst.isEmpty) inst = 'University / Institute';

      final degLower = degree.toLowerCase();
      String level = 'graduation';
      if (degLower.contains('ph') || degLower.contains('doctor')) {
        level = 'doctorate';
      } else if (degLower.startsWith('m') || degLower.contains('master')) {
        level = 'post_graduation';
      } else if (degLower.contains('diploma')) {
        level = 'diploma';
      } else if (degLower.contains('12') || degLower.contains('xii') || degLower.contains('hsc') || degLower.contains('intermediate')) {
        level = '12th';
      } else if (degLower.contains('10') || degLower.contains('ssc')) {
        level = '10th';
      }

      var spec = '';
      final specM = RegExp(r'\bin\s+([A-Za-z &/]{3,45})', caseSensitive: false).firstMatch(joined);
      if (specM != null) spec = specM.group(1)!.trim();

      out.add(ParsedEducationItem(
        level: level,
        degreeName: degree.isNotEmpty ? degree : 'Degree',
        specialization: spec,
        instituteName: inst.length > 90 ? inst.substring(0, 90) : inst,
        passingYear: passingYear,
        gradeType: gradeType,
        gradeValue: gradeValue,
      ));
    }
    return out;
  }

  static List<ParsedCertItem> _parseCertItems(List<String> lines, {required String defaultKind}) {
    if (lines.isEmpty) return const [];
    final out = <ParsedCertItem>[];
    for (final raw in lines) {
      final line = raw.replaceFirst(RegExp(r'^[-•●▪▸*]\s+'), '').trim();
      if (line.length < 4) continue;
      final urlMatch = RegExp(r'https?://[^\s<>")\]\}]+').firstMatch(line);
      var title = line.replaceAll(RegExp(r'https?://[^\s<>")\]\}]+'), '').trim();
      title = title.replaceAll(RegExp(r'[\s|()—-]+$'), '').trim();
      if (title.length < 4) continue;

      String issuer = '';
      final sep = RegExp(r'\s*(?:—|–| - |\||by\s+)\s*', caseSensitive: false).firstMatch(title);
      if (sep != null) {
        final left = title.substring(0, sep.start).trim();
        final right = title.substring(sep.end).trim();
        if (left.length >= 4 && right.isNotEmpty && right.length <= 45) {
          title = left;
          issuer = right;
        }
      }

      var kind = defaultKind;
      final lower = title.toLowerCase();
      if (lower.contains('patent')) {
        kind = 'patent';
      } else if (lower.contains('publish') || lower.contains('paper') || lower.contains('ieee') || lower.contains('journal')) {
        kind = 'publication';
      }

      out.add(ParsedCertItem(
        kind: kind,
        title: title.length > 100 ? title.substring(0, 100) : title,
        issuer: issuer,
        url: urlMatch?.group(0),
        description: line.length > 260 ? line.substring(0, 260) : line,
      ));
    }
    return out.take(15).toList();
  }

  static String? _parseSummary(List<String> summaryLines, List<String> headerLines, {String? fullName}) {
    if (summaryLines.isNotEmpty) {
      final joined = summaryLines.map((l) => l.replaceFirst(RegExp(r'^[-•●▪▸*]\s+'), '')).join(' ').trim();
      if (joined.length >= 25) {
        return joined.length > 900 ? joined.substring(0, 900) : joined;
      }
    }
    // Fallback: look for longer descriptive prose lines in top header block
    final prose = headerLines.where((l) {
      if (fullName != null && l.toLowerCase().contains(fullName.toLowerCase())) return false;
      if (l.contains('@') || l.contains('http') || l.contains('|')) return false;
      return l.split(' ').length >= 10;
    }).join(' ');
    if (prose.length >= 40) {
      return prose.length > 900 ? prose.substring(0, 900) : prose;
    }
    return null;
  }

  static List<String> _parseLanguages(List<String> lines) {
    final out = <String>{};
    for (final l in lines) {
      for (final tok in l.split(RegExp(r'[,|•;/]+'))) {
        final cleaned = tok.replaceFirst(RegExp(r'\(.*?\)'), '').trim();
        if (cleaned.length >= 3 && cleaned.length <= 24 && !cleaned.toLowerCase().contains('language')) {
          out.add(cleaned);
        }
      }
    }
    return out.toList();
  }

  static double? _computeExperienceYears(String text, List<ParsedExperienceItem> exps) {
    final phrase = RegExp(r'(\d+(?:\.\d+)?)\s*\+?\s*(?:years?|yrs?)(?:\s+of\s+experience)?', caseSensitive: false).firstMatch(text);
    if (phrase != null) {
      final v = double.tryParse(phrase.group(1)!) ?? 0;
      if (v > 0 && v <= 40) return v;
    }
    if (exps.isNotEmpty) {
      int monthsTotal = 0;
      final now = DateTime.now();
      for (final e in exps) {
        final end = e.isCurrent ? now : (e.endDate ?? now);
        final diff = ((end.year - e.startDate.year) * 12) + (end.month - e.startDate.month) + 1;
        if (diff > 0 && diff <= 240) monthsTotal += diff;
      }
      if (monthsTotal > 0) {
        return (monthsTotal / 12.0 * 10).roundToDouble() / 10.0;
      }
    }
    return null;
  }

  static String? _detectOrSynthesizeHeadline({
    required List<String> headerLines,
    String? fullName,
    String? email,
    String? phone,
    String? designation,
    double? detectedYears,
    required List<String> skills,
  }) {
    for (final raw in headerLines.take(5)) {
      final line = raw.trim();
      if (fullName != null && line.toLowerCase() == fullName.toLowerCase()) continue;
      if (email != null && line.contains(email)) continue;
      if (phone != null && line.contains(phone)) continue;
      if (line.contains('http') || line.length < 6 || line.length > 90) continue;
      if (RegExp(r'(engineer|developer|architect|manager|designer|analyst|specialist|lead|consultant)', caseSensitive: false).hasMatch(line)) {
        return line;
      }
    }
    final top = skills.take(4).toList();
    if (designation != null && top.isNotEmpty) {
      final yrStr = detectedYears != null && detectedYears > 0 ? '${detectedYears.toStringAsFixed(detectedYears == detectedYears.roundToDouble() ? 0 : 1)} Yrs · ' : '';
      return '$designation | $yrStr${top.join(' · ')}';
    }
    if (top.isNotEmpty) {
      final yrStr = detectedYears != null && detectedYears > 0 ? '${detectedYears.toStringAsFixed(1)} Yrs · ' : '';
      return '$yrStr${top.join(' | ')}';
    }
    return null;
  }
}

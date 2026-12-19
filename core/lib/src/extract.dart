import 'models.dart';

/// Formats a normalised identifier for people.
String displayIdentifier(IdType type, String value) {
  if (type == IdType.phone && value.length == 10) {
    return '+91 ${value.substring(0, 5)} ${value.substring(5)}';
  }
  return value;
}

/// Finds identifiers (phones, UPI IDs, accounts, domains, wallets, IPs) in
/// complaint evidence. Pure rules, no language model.
class Extractor {
  static const Map<String, String> _devanagari = {
    '०': '0',
    '१': '1',
    '२': '2',
    '३': '3',
    '४': '4',
    '५': '5',
    '६': '6',
    '७': '7',
    '८': '8',
    '९': '9',
  };

  /// Numbers that only route victims to help and must never link complaints.
  static const Set<String> helplineNumbers = {
    '1930',
    '100',
    '112',
    '181',
    '1091',
    '1098',
    '1909',
    '155260',
    '14416',
  };

  static const Set<String> _victimOwnPhrases = {
    'my number',
    'my mobile',
    'my registered',
    'my phone',
    'my contact',
    'my own number',
    'registered mobile',
    'registered number',
    "victim's number",
    'victim number',
    'own number',
    'mera number',
    'मेरा नंबर',
  };

  static const List<String> _officialDomainSuffixes = [
    '.gov.in',
    '.nic.in',
    '.gov',
  ];

  static final RegExp _phoneRe = RegExp(
    r'(?<![0-9])(?:\+?91[\s\-]?|0)?([6-9][0-9]{4})[\s\-]?([0-9]{5})(?![0-9])',
  );
  static final RegExp _accountRe = RegExp(
    r'(?:a\s*/\s*c|account|acct|khata|खाता)\s*(?:no\.?|number|नंबर)?\s*[:\-]?\s*([0-9]{9,18})(?![0-9])',
    caseSensitive: false,
  );
  static final RegExp _upiRe = RegExp(
    r'(?<![A-Za-z0-9._\-])([A-Za-z0-9][A-Za-z0-9._\-]{1,})@(okaxis|okhdfcbank|okicici|oksbi|ybl|paytm|ibl|axl|upi|apl|jio|airtel|fbl|indus|yapl|kotak|barodampay|hdfcbank|icici|sbi)(?![A-Za-z])',
    caseSensitive: false,
  );
  static final RegExp _urlRe = RegExp(
    r'(?:https?://[^\s,;)\]]+)|(?:\bwww\.[^\s,;)\]]+)|(?:\b(?:[a-z0-9][a-z0-9\-]*\.)+(?:co\.in|gov\.in|nic\.in|org\.in|ac\.in|net\.in|res\.in|com|in|net|org|xyz|top|live|club|online|site|shop|icu|vip|cc|win|bid|loan|store|tech|info|biz|pro|app|link)\b)',
    caseSensitive: false,
  );
  static final RegExp _btcRe =
      RegExp(r'\b(?:bc1[a-z0-9]{25,62}|[13][a-km-zA-HJ-NP-Z1-9]{25,34})\b');
  static final RegExp _ethRe = RegExp(r'\b0x[a-fA-F0-9]{40}\b');
  static final RegExp _tronRe = RegExp(r'\bT[1-9A-HJ-NP-Za-km-z]{33}\b');
  static final RegExp _ipRe = RegExp(
    r'(?<![0-9.])(?:(?:25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])\.){3}(?:25[0-5]|2[0-4][0-9]|1?[0-9]?[0-9])(?![0-9]|\.[0-9])',
  );

  /// Converts Devanagari digits to ASCII digits.
  static String normalizeDigits(String input) {
    return input.replaceAllMapped(
      RegExp('[०-९]'),
      (m) => _devanagari[m[0]] ?? m[0]!,
    );
  }

  static String normalizeDomain(String raw) {
    var d = raw.trim().toLowerCase();
    d = d.replaceFirst(RegExp(r'^https?://'), '');
    d = d.replaceFirst(RegExp(r'^www\.'), '');
    final cut = d.indexOf(RegExp(r'[/?#]'));
    if (cut >= 0) d = d.substring(0, cut);
    return d;
  }

  /// Extracts every identifier occurrence from one complaint's files.
  static List<Occurrence> extractComplaint(Complaint complaint) {
    final out = <Occurrence>[];
    final seen = <String>{};

    void add({
      required IdType type,
      required String value,
      required String raw,
      required EvidenceFile file,
      required int line,
      required String lineText,
      bool ignored = false,
      String? reason,
    }) {
      final key = '${file.id}|$line|${type.name}|$value';
      if (!seen.add(key)) return;
      out.add(Occurrence(
        complaintId: complaint.id,
        type: type,
        value: value,
        raw: raw,
        fileId: file.id,
        fileName: file.name,
        line: line,
        lineText: lineText.trim(),
        ignored: ignored,
        ignoreReason: reason,
      ));
    }

    for (final file in complaint.files) {
      final rawLines = file.lines;
      for (var i = 0; i < rawLines.length; i++) {
        final rawLine = rawLines[i];
        final line = normalizeDigits(rawLine);
        final lower = line.toLowerCase();
        final lineNumber = i + 1;

        final mentionsHelpline = lower.contains('helpline') ||
            lower.contains('toll free') ||
            lower.contains('toll-free') ||
            lower.contains('tollfree') ||
            lower.contains('customer care') && lower.contains('refund');
        final isVictimOwn =
            _victimOwnPhrases.any((phrase) => lower.contains(phrase));

        // Phones (an optional space or dash may split the 5 + 5 digits)
        for (final m in _phoneRe.allMatches(line)) {
          final value = '${m.group(1)!}${m.group(2)!}';
          String? reason;
          if (helplineNumbers.contains(value) || mentionsHelpline) {
            reason = 'Helpline number';
          } else if (isVictimOwn) {
            reason = "Victim's own number";
          }
          add(
            type: IdType.phone,
            value: value,
            raw: m.group(0)!.trim(),
            file: file,
            line: lineNumber,
            lineText: rawLine,
            ignored: reason != null,
            reason: reason,
          );
        }

        // Account numbers (need a context word such as "account" or "a/c")
        for (final m in _accountRe.allMatches(line)) {
          add(
            type: IdType.account,
            value: m.group(1)!,
            raw: m.group(1)!,
            file: file,
            line: lineNumber,
            lineText: rawLine,
          );
        }

        // UPI IDs
        for (final m in _upiRe.allMatches(line)) {
          final value = m.group(0)!.toLowerCase();
          add(
            type: IdType.upi,
            value: value,
            raw: m.group(0)!,
            file: file,
            line: lineNumber,
            lineText: rawLine,
          );
        }

        // Domains and URLs
        for (final m in _urlRe.allMatches(line)) {
          final raw = m.group(0)!;
          if (raw.contains('@')) continue;
          final value = normalizeDomain(raw);
          if (!value.contains('.')) continue;
          // A domain must not be grabbed from inside an email or UPI ID
          // (for example "update.help" inside "kyc.update.help@oksbi").
          final start = m.start;
          if (start > 0 &&
              RegExp(r'[A-Za-z0-9@._\-]').hasMatch(line[start - 1])) {
            continue;
          }
          // Nor should it run into the domain part of a UPI ID or email.
          final end = m.end;
          if (end < line.length) {
            final next = line[end];
            if (next == '@' || RegExp(r'[A-Za-z0-9_\-]').hasMatch(next)) {
              continue;
            }
            if (next == '.' &&
                end + 1 < line.length &&
                RegExp(r'[A-Za-z0-9]').hasMatch(line[end + 1])) {
              continue;
            }
          }
          String? reason;
          if (_officialDomainSuffixes.any(value.endsWith) ||
              lower.contains('official portal') ||
              lower.contains('government website')) {
            reason = 'Official portal';
          }
          add(
            type: IdType.domain,
            value: value,
            raw: raw,
            file: file,
            line: lineNumber,
            lineText: rawLine,
            ignored: reason != null,
            reason: reason,
          );
        }

        // Wallets (case sensitive)
        for (final m in _ethRe.allMatches(line)) {
          add(
            type: IdType.wallet,
            value: m.group(0)!.toLowerCase(),
            raw: m.group(0)!,
            file: file,
            line: lineNumber,
            lineText: rawLine,
          );
        }
        for (final m in _btcRe.allMatches(line)) {
          final v = m.group(0)!;
          if (_tronRe.hasMatch(v) && v.startsWith('T')) continue;
          add(
            type: IdType.wallet,
            value: v,
            raw: v,
            file: file,
            line: lineNumber,
            lineText: rawLine,
          );
        }
        for (final m in _tronRe.allMatches(line)) {
          final v = m.group(0)!;
          if (v.startsWith('T') && v.length == 34) {
            add(
              type: IdType.wallet,
              value: v,
              raw: v,
              file: file,
              line: lineNumber,
              lineText: rawLine,
            );
          }
        }

        // IP addresses
        for (final m in _ipRe.allMatches(line)) {
          add(
            type: IdType.ip,
            value: m.group(0)!,
            raw: m.group(0)!,
            file: file,
            line: lineNumber,
            lineText: rawLine,
          );
        }
      }
    }
    return out;
  }

  /// Extracts identifiers from every complaint.
  static List<Occurrence> extractAll(List<Complaint> complaints) {
    final all = <Occurrence>[];
    for (final c in complaints) {
      all.addAll(extractComplaint(c));
    }
    return all;
  }
}

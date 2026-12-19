import 'models.dart';

class VerifyResult {
  final bool ok;
  final List<String> issues;

  VerifyResult({required this.ok, required this.issues});
}

/// Checks that a claim is supported by its cited source lines.
/// The verifier is a set of rules, not a language model.
class Verifier {
  /// True when [must] appears on [line]. Comparison ignores case, spacing
  /// and punctuation, so "+91 98123 45670" matches "9812345670".
  static bool lineSupports(String line, String must) {
    final l = line.toLowerCase();
    final m = must.toLowerCase().trim();
    if (m.isEmpty) return true;
    if (l.contains(m)) return true;
    String squash(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final ls = squash(l);
    final ms = squash(m);
    if (ms.isEmpty) return true;
    return ls.contains(ms);
  }

  /// Verifies one citation against the file registry: the file must exist,
  /// the line must be in range and the quote must match that line.
  static List<String> checkCitation(
    Map<String, EvidenceFile> registry, {
    required String fileId,
    required int line,
    required String quote,
  }) {
    final issues = <String>[];
    final file = registry[fileId];
    if (file == null) {
      issues.add('Source file $fileId is not in the manifest.');
      return issues;
    }
    final lines = file.lines;
    if (line < 1 || line > lines.length) {
      issues.add('Cited line $line is outside $fileId (${lines.length} lines).');
      return issues;
    }
    final actual = lines[line - 1];
    final q = quote.trim();
    if (q.isNotEmpty && !lineSupports(actual, q)) {
      issues.add('Quote does not match line $line of $fileId.');
    }
    return issues;
  }

  /// Verifies every citation of a claim, then checks that each required value
  /// appears on at least one of the cited lines together.
  static VerifyResult verifyClaim(Claim claim, Map<String, EvidenceFile> registry) {
    final issues = <String>[];
    final citedLines = <String>[];
    if (claim.citations.isEmpty) {
      issues.add('Claim ${claim.id} has no citations.');
    }
    for (final c in claim.citations) {
      final citationIssues = checkCitation(
        registry,
        fileId: c.fileId,
        line: c.line,
        quote: c.quote,
      );
      for (final issue in citationIssues) {
        issues.add('${claim.id}: $issue');
      }
      final file = registry[c.fileId];
      if (file != null && c.line >= 1 && c.line <= file.lines.length) {
        citedLines.add(file.lines[c.line - 1]);
      }
    }
    for (final must in claim.mustContain) {
      if (!citedLines.any((line) => lineSupports(line, must))) {
        issues.add('${claim.id}: none of the cited lines contains "$must".');
      }
    }
    return VerifyResult(ok: issues.isEmpty, issues: issues);
  }
}

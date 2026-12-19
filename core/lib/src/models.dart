import 'hash.dart';

/// The kind of identifier the extractor can find in evidence text.
enum IdType { phone, upi, account, domain, wallet, ip }

extension IdTypeInfo on IdType {
  String get label => switch (this) {
        IdType.phone => 'Phone',
        IdType.upi => 'UPI ID',
        IdType.account => 'Account',
        IdType.domain => 'Domain',
        IdType.wallet => 'Wallet',
        IdType.ip => 'IP address',
      };

  /// Hard identifiers can merge complaints on their own when enough
  /// complaints share them. Domains and IPs need more support.
  bool get isHardLink =>
      this == IdType.phone ||
      this == IdType.upi ||
      this == IdType.account ||
      this == IdType.wallet;

  static IdType parse(String name) =>
      IdType.values.firstWhere((t) => t.name == name, orElse: () => IdType.phone);
}

/// One evidence file. The hash is fixed when the file is registered.
class EvidenceFile {
  final String id;
  final String name;
  final String content;
  final String sha256;

  EvidenceFile({
    required this.id,
    required this.name,
    required this.content,
    required this.sha256,
  });

  factory EvidenceFile.fromContent({
    required String id,
    required String name,
    required String content,
  }) {
    return EvidenceFile(
      id: id,
      name: name,
      content: content,
      sha256: sha256Hex(content),
    );
  }

  /// 1-based lines of the file.
  List<String> get lines => content.split('\n');

  int get byteLength => content.length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'bytes': byteLength,
        'sha256': sha256,
        'lines': lines.length,
      };
}

/// One victim complaint with its evidence files (plain complaint text and,
/// for some complaints, OCR text of a payment screenshot).
class Complaint {
  final String id;
  final String victimName;
  final String district;
  final String state;
  final String filedAt; // ISO date, yyyy-mm-dd
  final int amountLost; // rupees
  final List<EvidenceFile> files;

  /// Display hint for the synthetic dataset only. Grouping never uses this.
  final String? scamLabel;

  Complaint({
    required this.id,
    required this.victimName,
    required this.district,
    required this.state,
    required this.filedAt,
    required this.amountLost,
    required this.files,
    this.scamLabel,
  });

  EvidenceFile get primaryFile => files.firstWhere(
        (f) => f.name == 'complaint.txt',
        orElse: () => files.first,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'victim': victimName,
        'district': district,
        'state': state,
        'filedAt': filedAt,
        'amountLost': amountLost,
        'files': files.map((f) => f.toJson()).toList(),
      };
}

/// One identifier found on one line of one evidence file.
class Occurrence {
  final String complaintId;
  final IdType type;
  final String value; // normalised value used as link key
  final String raw; // as written on the line
  final String fileId;
  final String fileName;
  final int line; // 1-based
  final String lineText;
  final bool ignored;
  final String? ignoreReason;

  Occurrence({
    required this.complaintId,
    required this.type,
    required this.value,
    required this.raw,
    required this.fileId,
    required this.fileName,
    required this.line,
    required this.lineText,
    this.ignored = false,
    this.ignoreReason,
  });

  Map<String, dynamic> toJson() => {
        'complaintId': complaintId,
        'type': type.name,
        'value': value,
        'raw': raw,
        'fileId': fileId,
        'line': line,
        'ignored': ignored,
        if (ignoreReason != null) 'ignoreReason': ignoreReason,
      };
}

/// One line of a bank ledger (CSV) used to follow money between accounts.
class LedgerRow {
  final int line; // 1-based line in ledger.csv
  final String txnId;
  final String date;
  final String from;
  final String to;
  final int amount;
  final String mode;
  final String note;

  LedgerRow({
    required this.line,
    required this.txnId,
    required this.date,
    required this.from,
    required this.to,
    required this.amount,
    required this.mode,
    required this.note,
  });
}

/// The full synthetic dataset: complaints, evidence files and a ledger.
class Dataset {
  final List<Complaint> complaints;
  final EvidenceFile ledgerFile;
  final String today; // ISO date used for recency scoring
  final String title;

  Dataset({
    required this.complaints,
    required this.ledgerFile,
    required this.today,
    this.title = 'Synthetic complaints (50)',
  });

  List<EvidenceFile> get allFiles => [
        for (final c in complaints) ...c.files,
        ledgerFile,
      ];

  Map<String, EvidenceFile> get registry => {
        for (final f in allFiles) f.id: f,
      };

  List<LedgerRow> get ledgerRows {
    final rows = <LedgerRow>[];
    final lines = ledgerFile.lines;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty || i == 0) continue; // skip header
      final p = line.split(',');
      if (p.length < 6) continue;
      rows.add(LedgerRow(
        line: i + 1,
        txnId: p[0],
        date: p[1],
        from: p[2],
        to: p[3],
        amount: int.tryParse(p[4]) ?? 0,
        mode: p[5],
        note: p.length > 6 ? p.sublist(6).join(',') : '',
      ));
    }
    return rows;
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'today': today,
        'complaints': complaints.length,
        'files': allFiles.length,
        'ledgerRows': ledgerRows.length,
      };
}

/// A shared identifier inside one network, with its source lines.
class SharedIdentifier {
  final IdType type;
  final String value;
  final String display;
  final List<String> complaintIds;
  final List<Occurrence> occurrences;

  SharedIdentifier({
    required this.type,
    required this.value,
    required this.display,
    required this.complaintIds,
    required this.occurrences,
  });

  int get support => complaintIds.length;

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'typeLabel': type.label,
        'value': value,
        'display': display,
        'support': support,
        'complaintIds': complaintIds,
        'occurrences': occurrences.length,
      };
}

/// A scored account, either cited by victims or reached by following money.
class ScorePart {
  final String label;
  final double points;
  final double maxPoints;
  final String detail;

  ScorePart({
    required this.label,
    required this.points,
    required this.maxPoints,
    required this.detail,
  });

  Map<String, dynamic> toJson() => {
        'label': label,
        'points': points,
        'maxPoints': maxPoints,
        'detail': detail,
      };
}

class AccountScore {
  final String account;
  final String networkId;
  final double score;
  final int rank;
  final List<ScorePart> parts;
  final int victims;
  final int credits;
  final int debits;
  final int inflow;
  final int outflow;
  final int balanceLeft;
  final String lastActivity;
  final int daysSinceLast;
  final int hop; // 0 = named in complaints, 1+ = reached by following money
  final List<String> reachedFrom;
  final bool citedByVictims;

  AccountScore({
    required this.account,
    required this.networkId,
    required this.score,
    required this.rank,
    required this.parts,
    required this.victims,
    required this.credits,
    required this.debits,
    required this.inflow,
    required this.outflow,
    required this.balanceLeft,
    required this.lastActivity,
    required this.daysSinceLast,
    required this.hop,
    required this.reachedFrom,
    required this.citedByVictims,
  });

  Map<String, dynamic> toJson() => {
        'account': account,
        'networkId': networkId,
        'score': score,
        'rank': rank,
        'parts': parts.map((p) => p.toJson()).toList(),
        'victims': victims,
        'credits': credits,
        'debits': debits,
        'inflow': inflow,
        'outflow': outflow,
        'balanceLeft': balanceLeft,
        'lastActivity': lastActivity,
        'daysSinceLast': daysSinceLast,
        'hop': hop,
        'reachedFrom': reachedFrom,
        'citedByVictims': citedByVictims,
      };
}

/// A connected group of complaints that share identifiers.
class Network {
  final String id; // NET-A, NET-B, NET-C
  final String name;
  final List<String> complaintIds;
  final List<SharedIdentifier> shared;
  final List<AccountScore> accounts;

  Network({
    required this.id,
    required this.name,
    required this.complaintIds,
    required this.shared,
    required this.accounts,
  });

  int get size => complaintIds.length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'size': size,
        'complaintIds': complaintIds,
        'shared': shared.map((s) => s.toJson()).toList(),
        'accounts': accounts.map((a) => a.toJson()).toList(),
      };
}

/// A dashed lead: a possible link that the system does not merge on its own.
class Lead {
  final String id;
  final String kind; // weak_bridge | script_similarity
  final List<String> complaintIds;
  final String title;
  final String explanation;
  final double score; // 0..1 for similarity, 0 for weak bridge
  final List<SharedIdentifier> shared;
  final List<Citation> evidence;

  Lead({
    required this.id,
    required this.kind,
    required this.complaintIds,
    required this.title,
    required this.explanation,
    this.score = 0,
    this.shared = const [],
    this.evidence = const [],
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'complaintIds': complaintIds,
        'title': title,
        'explanation': explanation,
        'score': score,
        'shared': shared
            .map((s) => {
                  'type': s.type.name,
                  'typeLabel': s.type.label,
                  'value': s.value,
                  'display': s.display,
                  'support': s.support,
                })
            .toList(),
        'evidence': evidence.map((e) => e.toJson()).toList(),
      };
}

/// Points to one line of one evidence file.
class Citation {
  final String fileId;
  final String fileLabel;
  final int line; // 1-based
  final String quote;
  final String fileSha256;
  final String complaintId;

  Citation({
    required this.fileId,
    required this.fileLabel,
    required this.line,
    required this.quote,
    required this.fileSha256,
    required this.complaintId,
  });

  Map<String, dynamic> toJson() => {
        'fileId': fileId,
        'fileLabel': fileLabel,
        'line': line,
        'quote': quote,
        'fileSha256': fileSha256,
        'complaintId': complaintId,
      };
}

class Claim {
  final String id;
  final String networkId;
  final String kind;
  final String text;
  final List<Citation> citations;
  final List<String> mustContain;
  final bool verified;

  Claim({
    required this.id,
    required this.networkId,
    required this.kind,
    required this.text,
    required this.citations,
    required this.mustContain,
    required this.verified,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'networkId': networkId,
        'kind': kind,
        'text': text,
        'citations': citations.map((c) => c.toJson()).toList(),
        'verified': verified,
      };
}

class TimelineEvent {
  final String date;
  final String title;
  final String detail;
  final List<Citation> citations;

  TimelineEvent({
    required this.date,
    required this.title,
    required this.detail,
    required this.citations,
  });

  Map<String, dynamic> toJson() => {
        'date': date,
        'title': title,
        'detail': detail,
        'citations': citations.map((c) => c.toJson()).toList(),
      };
}

/// A rejected draft and the fix the scripted agent made.
class Correction {
  final String claimId;
  final String rejectedBecause;
  final String fix;

  Correction({
    required this.claimId,
    required this.rejectedBecause,
    required this.fix,
  });

  Map<String, dynamic> toJson() => {
        'claimId': claimId,
        'rejectedBecause': rejectedBecause,
        'fix': fix,
      };
}

/// One step of the orchestrator loop.
class StepLog {
  final String key;
  final String title;
  final String detail;
  final int milliseconds;

  StepLog({
    required this.key,
    required this.title,
    required this.detail,
    required this.milliseconds,
  });

  Map<String, dynamic> toJson() => {
        'key': key,
        'title': title,
        'detail': detail,
        'ms': milliseconds,
      };
}

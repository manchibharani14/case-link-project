import 'hash.dart';
import 'models.dart';

const String genesisHash = '0000000000000000000000000000000000000000000000000000000000000000';

/// One append-only entry in the custody log.
class CustodyEntry {
  final int seq;
  final String at; // ISO timestamp
  final String actor;
  final String action;
  final String detail;
  final String prevHash;
  final String hash;

  CustodyEntry({
    required this.seq,
    required this.at,
    required this.actor,
    required this.action,
    required this.detail,
    required this.prevHash,
    required this.hash,
  });

  String get payload => '$seq|$at|$actor|$action|$detail';

  Map<String, dynamic> toJson() => {
        'seq': seq,
        'at': at,
        'actor': actor,
        'action': action,
        'detail': detail,
        'prevHash': prevHash,
        'hash': hash,
      };
}

class CustodyLog {
  final List<CustodyEntry> entries = [];

  String get lastHash => entries.isEmpty ? genesisHash : entries.last.hash;

  CustodyEntry add({
    required String actor,
    required String action,
    required String detail,
    DateTime? at,
  }) {
    final time = (at ?? DateTime.now()).toIso8601String();
    final seq = entries.length + 1;
    final prev = lastHash;
    final payload = '$seq|$time|$actor|$action|$detail';
    final hash = sha256Hex('$prev|$payload');
    final entry = CustodyEntry(
      seq: seq,
      at: time,
      actor: actor,
      action: action,
      detail: detail,
      prevHash: prev,
      hash: hash,
    );
    entries.add(entry);
    return entry;
  }
}

class CustodyReport {
  final bool ok;
  final int filesChecked;
  final int entriesChecked;
  final List<String> issues;
  final String checkedAt;

  CustodyReport({
    required this.ok,
    required this.filesChecked,
    required this.entriesChecked,
    required this.issues,
    required this.checkedAt,
  });

  Map<String, dynamic> toJson() => {
        'ok': ok,
        'filesChecked': filesChecked,
        'entriesChecked': entriesChecked,
        'issues': issues,
        'checkedAt': checkedAt,
      };
}

/// Recomputes file hashes and the hash chain of the custody log.
class CustodyVerifier {
  static CustodyReport verify({
    required Dataset dataset,
    required CustodyLog log,
    DateTime? now,
  }) {
    final issues = <String>[];
    var filesChecked = 0;

    for (final file in dataset.allFiles) {
      filesChecked++;
      final recomputed = sha256Hex(file.content);
      if (recomputed != file.sha256) {
        issues.add('File ${file.id}: hash mismatch (manifest ${shortHash(file.sha256)}, content ${shortHash(recomputed)}).');
      } else if (recomputed.length != 64) {
        issues.add('File ${file.id}: hash is not a full SHA-256 value.');
      }
    }

    var entriesChecked = 0;
    var prev = genesisHash;
    for (final entry in log.entries) {
      entriesChecked++;
      if (entry.prevHash != prev) {
        issues.add('Custody entry ${entry.seq}: previous hash does not match entry ${entry.seq - 1}.');
      }
      final recomputed = sha256Hex('${entry.prevHash}|${entry.payload}');
      if (recomputed != entry.hash) {
        issues.add('Custody entry ${entry.seq}: hash does not match its content (log was changed).');
      }
      prev = entry.hash;
    }

    return CustodyReport(
      ok: issues.isEmpty,
      filesChecked: filesChecked,
      entriesChecked: entriesChecked,
      issues: issues,
      checkedAt: (now ?? DateTime.now()).toIso8601String(),
    );
  }
}

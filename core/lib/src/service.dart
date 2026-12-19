import 'custody.dart';
import 'extract.dart';
import 'hash.dart';
import 'link.dart';
import 'models.dart';
import 'synthetic.dart';
import 'verify.dart';
import 'weave.dart';

class ClaimDecision {
  final String status; // approved | rejected
  final String approver;
  final String at;

  ClaimDecision({required this.status, required this.approver, required this.at});

  Map<String, dynamic> toJson() => {
        'status': status,
        'approver': approver,
        'at': at,
      };
}

/// Orchestrates the loop: observe, extract, link, weave, verify, flag,
/// then stops at the human gate. It holds all state for one investigation.
class InvestigationService {
  final Dataset dataset;
  final CustodyLog custody = CustodyLog();

  List<Occurrence> occurrences = [];
  LinkResult? links;
  final Map<String, WeaveResult> weaves = {};
  final Map<String, ClaimDecision> decisions = {};
  List<StepLog> steps = [];
  CustodyReport? lastCustody;
  String status = 'idle'; // idle | linked
  String? linkedAt;

  InvestigationService({Dataset? dataset})
      : dataset = dataset ?? SyntheticData.build() {
    custody.add(
      actor: 'system',
      action: 'dataset.loaded',
      detail:
          'Registered ${this.dataset.allFiles.length} evidence files and recorded manifest SHA-256 hashes.',
    );
  }

  Map<String, EvidenceFile> get registry => dataset.registry;

  // ------------------------------------------------------------------ loop
  Map<String, dynamic> runLink() {
    final started = DateTime.now();
    steps = [];
    decisions.clear();
    weaves.clear();
    lastCustody = null;
    linkedAt = null;

    // 1. observe
    final sw = Stopwatch()..start();
    final fileCount = dataset.allFiles.length;
    steps.add(StepLog(
      key: 'observe',
      title: 'Observe',
      detail:
          'Read ${dataset.complaints.length} complaints and $fileCount evidence files. Evidence is treated as data only.',
      milliseconds: sw.elapsedMilliseconds,
    ));

    // 2. extract
    sw.reset();
    occurrences = Extractor.extractAll(dataset.complaints);
    final ignored = occurrences.where((o) => o.ignored).toList();
    steps.add(StepLog(
      key: 'extract',
      title: 'Extract',
      detail:
          'Found ${occurrences.length} identifier mentions (${occurrences.length - ignored.length} usable). Ignored ${ignored.length} helpline, official-portal and victim-own mentions.',
      milliseconds: sw.elapsedMilliseconds,
    ));

    // 3. link
    sw.reset();
    links = LinkAnalyzer.analyze(
      dataset: dataset,
      occurrences: occurrences,
      labelFor: (members) => _labelFor(members),
    );
    final l = links!;
    final sizes = l.networks.map((n) => n.size).join(', ');
    steps.add(StepLog(
      key: 'link',
      title: 'Link',
      detail:
          'Graph analysis found ${l.networks.length} networks (${sizes}) and left ${l.unlinked.length} complaints unlinked.',
      milliseconds: sw.elapsedMilliseconds,
    ));

    // 4. weave
    sw.reset();
    var claimCount = 0;
    for (final net in l.networks) {
      final result = CaseWeaver.weave(
        network: net,
        dataset: dataset,
        occurrences: occurrences,
        registry: registry,
      );
      weaves[net.id] = result;
      claimCount += result.claims.length;
    }
    steps.add(StepLog(
      key: 'weave',
      title: 'Weave',
      detail:
          'Built ${weaves.length} case files with $claimCount claims. Every claim lists the source line it rests on.',
      milliseconds: sw.elapsedMilliseconds,
    ));

    // 5. verify
    sw.reset();
    var verified = 0;
    var rejected = 0;
    var corrections = 0;
    for (final entry in weaves.entries) {
      for (final c in entry.value.claims) {
        final r = Verifier.verifyClaim(c, registry);
        if (r.ok) {
          verified++;
        } else {
          rejected++;
        }
      }
      corrections += entry.value.corrections.length;
    }
    steps.add(StepLog(
      key: 'verify',
      title: 'Verify',
      detail:
          'Verifier passed $verified claims and rejected $rejected. The scripted agent fixed $corrections unsupported draft citations and passed on retry.',
      milliseconds: sw.elapsedMilliseconds,
    ));

    // 6. flag
    sw.reset();
    final weak = l.leads.where((x) => x.kind == 'weak_bridge').length;
    final script = l.leads.where((x) => x.kind == 'script_similarity').length;
    steps.add(StepLog(
      key: 'flag',
      title: 'Flag',
      detail:
          'Flagged ${l.leads.length} dashed leads ($weak weak bridges, $script script matches) for a person to review. None were merged automatically.',
      milliseconds: sw.elapsedMilliseconds,
    ));

    // 7. human gate
    sw.reset();
    status = 'linked';
    linkedAt = started.toIso8601String();
    steps.add(StepLog(
      key: 'human',
      title: 'Human gate',
      detail:
          'Stopped for an investigator. Review the claims, approve them with your name, and export the case file.',
      milliseconds: sw.elapsedMilliseconds,
    ));

    custody.add(
      actor: 'orchestrator',
      action: 'analysis.linked',
      detail:
          'Linked ${dataset.complaints.length} complaints into ${l.networks.length} networks, left ${l.unlinked.length} unlinked, ${l.leads.length} dashed leads not merged.',
    );

    return snapshot();
  }

  String _labelFor(List<Complaint> members) {
    final counts = <String, int>{};
    for (final c in members) {
      if (c.scamLabel != null) {
        counts[c.scamLabel!] = (counts[c.scamLabel!] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return 'Linked complaints';
    final best = counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    // Display name only; grouping never reads this hint.
    return switch (best) {
      'Fake investment app' => 'Fake investment app',
      'Digital arrest call' => 'Digital arrest call',
      'Task-job scam' => 'Task-job scam',
      _ => 'Linked complaints',
    };
  }

  // ------------------------------------------------------------ human gate
  Map<String, dynamic> decideClaim({
    required String claimId,
    required String status,
    required String approver,
  }) {
    if (status != 'approved' && status != 'rejected') {
      throw ArgumentError('Status must be approved or rejected.');
    }
    final name = approver.trim();
    if (name.isEmpty) {
      throw ArgumentError('Enter the investigator name before approving a claim.');
    }
    Claim? claim;
    WeaveResult? weave;
    for (final entry in weaves.entries) {
      for (final c in entry.value.claims) {
        if (c.id == claimId) {
          claim = c;
          weave = entry.value;
        }
      }
    }
    if (claim == null || weave == null) {
      throw ArgumentError('Unknown claim $claimId. Run the link step first.');
    }
    final result = Verifier.verifyClaim(claim, registry);
    if (status == 'approved' && !result.ok) {
      throw ArgumentError(
        'Claim $claimId cannot be approved: ${result.issues.first}',
      );
    }
    final at = DateTime.now().toIso8601String();
    decisions[claimId] = ClaimDecision(status: status, approver: name, at: at);
    custody.add(
      actor: name,
      action: 'claim.$status',
      detail: '$claimId in ${claim.networkId}: ${claim.text}',
    );
    return snapshot();
  }

  Map<String, dynamic> verifyCustody() {
    final files = dataset.allFiles.length;
    custody.add(
      actor: 'investigator',
      action: 'custody.verify',
      detail: 'Requested hash check of $files evidence files and the custody log.',
    );
    lastCustody = CustodyVerifier.verify(dataset: dataset, log: custody);
    return snapshot();
  }

  /// Builds the reviewable case file export for one network.
  Map<String, dynamic> exportCase(String networkId, {String exportedBy = ''}) {
    if (links == null) {
      throw StateError('Run the link step before exporting a case file.');
    }
    Network? network;
    for (final n in links!.networks) {
      if (n.id == networkId) {
        network = n;
        break;
      }
    }
    if (network == null) {
      throw ArgumentError('Unknown network $networkId.');
    }
    final weave = weaves[networkId];
    if (weave == null) {
      throw StateError('No case file exists for $networkId.');
    }
    final approvedCount = weave.claims
        .where((c) => decisions[c.id]?.status == 'approved')
        .length;
    final by = exportedBy.trim();
    custody.add(
      actor: by.isEmpty ? 'investigator' : by,
      action: 'case.exported',
      detail:
          'Exported case file for $networkId (${weave.claims.length} claims, $approvedCount approved).',
    );

    final lines = <String>[];
    lines.add('CASE FILE ${network.id} — ${network.name}');
    lines.add('Complaints: ${network.complaintIds.join(', ')}');
    lines.add('');
    lines.add('TIMELINE');
    for (final e in weave.timeline) {
      lines.add('${e.date}  ${e.title}: ${e.detail}');
      for (final c in e.citations) {
        lines.add('    [${c.fileId} line ${c.line}] ${c.quote}');
      }
    }
    lines.add('');
    lines.add('CLAIMS');
    for (final c in weave.claims) {
      final d = decisions[c.id];
      lines.add('${c.id} [${d?.status ?? 'proposed'}] ${c.text}');
      for (final cit in c.citations) {
        lines.add('    -> ${cit.fileId} line ${cit.line}: ${cit.quote}');
      }
      if (d != null) {
        lines.add('    reviewed by ${d.approver} at ${d.at}');
      }
    }
    lines.add('');
    lines.add('NOTICE');
    lines.add(
        'This export lists file hashes to help prepare a certificate. It is not a certificate. A shared identifier is a lead, not proof of guilt. Synthetic data only.');

    return {
      'exportedAt': DateTime.now().toIso8601String(),
      'exportedBy': by,
      'syntheticData': true,
      'dataset': {
        'title': dataset.title,
        'complaints': dataset.complaints.length,
        'network': network.toJson(),
      },
      'case': _caseJson(network, weave),
      'timeline': weave.timeline.map((e) => e.toJson()).toList(),
      'claims': _claimsJson(weave),
      'corrections': weave.corrections.map((c) => c.toJson()).toList(),
      'manifest': dataset.allFiles
          .map((f) => {
                'id': f.id,
                'name': f.name,
                'bytes': f.byteLength,
                'sha256': f.sha256,
              })
          .toList(),
      'custody': {
        'entries': custody.entries.map((e) => e.toJson()).toList(),
        'lastHash': custody.lastHash,
      },
      'caseText': lines.join('\n'),
      'notice':
          'The export lists file hashes to help prepare a certificate. It is not one. Under section 63(4) of the Bharatiya Sakshya Adhiniyam, a certificate needs a hash and an expert certification. A shared identifier is a lead, not proof of guilt.',
    };
  }

  // ---------------------------------------------------------------- public
  List<Map<String, dynamic>> _claimsJson(WeaveResult weave) {
    return weave.claims.map((c) {
      final d = decisions[c.id];
      return {
        ...c.toJson(),
        'status': d?.status ?? 'proposed',
        'approvedBy': d?.approver,
        'approvedAt': d?.at,
      };
    }).toList();
  }

  Map<String, dynamic> _caseJson(Network network, WeaveResult weave) {
    return {
      'networkId': network.id,
      'name': network.name,
      'claims': _claimsJson(weave),
      'timeline': weave.timeline.map((e) => e.toJson()).toList(),
      'corrections': weave.corrections.map((c) => c.toJson()).toList(),
      'rejectedDrafts': weave.rejectedDrafts,
      'verifiedClaims': weave.claims.where((c) => c.verified).length,
      'totalClaims': weave.claims.length,
    };
  }

  /// The complete state the user interface (or API) reads.
  Map<String, dynamic> snapshot() {
    final nested = links;
    final ignored = occurrences.where((o) => o.ignored).toList();
    final usable = occurrences.where((o) => !o.ignored).toList();

    int ignoredBy(String reason) =>
        ignored.where((o) => o.ignoreReason == reason).length;

    var totalClaims = 0;
    var totalApproved = 0;
    if (nested != null) {
      for (final w in weaves.values) {
        totalClaims += w.claims.length;
        for (final c in w.claims) {
          if (decisions[c.id]?.status == 'approved') totalApproved++;
        }
      }
    }

    final linkedCount = nested == null
        ? 0
        : nested.networks.fold<int>(0, (s, n) => s + n.size);

    final cases = <String, dynamic>{};
    if (nested != null) {
      for (final net in nested.networks) {
        final w = weaves[net.id];
        if (w == null) continue;
        cases[net.id] = _caseJson(net, w);
      }
    }

    return {
      'status': status,
      'linkedAt': linkedAt,
      'dataset': dataset.toJson(),
      'summary': {
        'complaints': dataset.complaints.length,
        'files': dataset.allFiles.length,
        'networks': nested?.networks.length ?? 0,
        'linked': linkedCount,
        'unlinked': nested == null
            ? dataset.complaints.length
            : nested.unlinked.length,
        'leads': nested?.leads.length ?? 0,
        'weakBridges': nested == null
            ? 0
            : nested.leads.where((l) => l.kind == 'weak_bridge').length,
        'scriptLeads': nested == null
            ? 0
            : nested.leads.where((l) => l.kind == 'script_similarity').length,
        'identifierMentions': occurrences.length,
        'usableIdentifiers': usable.length,
        'ignoredIdentifiers': ignored.length,
        'ignoredHelpline': ignoredBy('Helpline number'),
        'ignoredOfficial': ignoredBy('Official portal'),
        'ignoredVictimOwn': ignoredBy("Victim's own number"),
        'claims': totalClaims,
        'approvedClaims': totalApproved,
        'selfCorrections': weaves.values
            .fold<int>(0, (s, w) => s + w.corrections.length),
      },
      'complaints': dataset.complaints.map((c) {
        Network? net;
        if (nested != null) {
          for (final n in nested.networks) {
            if (n.complaintIds.contains(c.id)) {
              net = n;
              break;
            }
          }
        }
        return {
          ...c.toJson(),
          'networkId': net?.id,
        };
      }).toList(),
      'steps': steps.map((s) => s.toJson()).toList(),
      'networks': nested?.networks.map((n) {
        final totalLoss = dataset.complaints
            .where((c) => n.complaintIds.contains(c.id))
            .fold<int>(0, (s, c) => s + c.amountLost);
        return {
          ...n.toJson(),
          'totalLoss': totalLoss,
        };
      }).toList() ??
          const [],
      'unlinked': nested?.unlinked ?? dataset.complaints.map((c) => c.id).toList(),
      'leads': nested?.leads.map((l) => l.toJson()).toList() ?? const [],
      'cases': cases,
      'guards': {
        'helplineExamples': ignored
            .where((o) => o.ignoreReason == 'Helpline number')
            .map((o) => {
                  'complaintId': o.complaintId,
                  'value': o.raw,
                  'line': o.line,
                  'fileId': o.fileId,
                  'reason': o.ignoreReason,
                })
            .toList(),
        'victimOwnExamples': ignored
            .where((o) => o.ignoreReason == "Victim's own number")
            .map((o) => {
                  'complaintId': o.complaintId,
                  'value': o.raw,
                  'line': o.line,
                  'fileId': o.fileId,
                  'reason': o.ignoreReason,
                })
            .toList(),
        'officialExamples': ignored
            .where((o) => o.ignoreReason == 'Official portal')
            .map((o) => {
                  'complaintId': o.complaintId,
                  'value': o.value,
                  'line': o.line,
                  'fileId': o.fileId,
                  'reason': o.ignoreReason,
                })
            .toList(),
      },
      'custody': {
        'report': lastCustody?.toJson(),
        'entries': custody.entries.map((e) => e.toJson()).toList(),
        'lastHash': custody.lastHash,
        'files': dataset.allFiles
            .map((f) => {
                  'id': f.id,
                  'name': f.name,
                  'bytes': f.byteLength,
                  'lines': f.lines.length,
                  'sha256': f.sha256,
                })
            .toList(),
      },
      'evidence': <String, dynamic>{
        for (final entry in registry.entries)
          entry.key: {
            'id': entry.value.id,
            'name': entry.value.name,
            'sha256': entry.value.sha256,
            'lines': entry.value.lines,
          },
      },
    };
  }

  /// Resets everything to the first-run state.
  Map<String, dynamic> reset() {
    occurrenceReset();
    return snapshot();
  }

  void occurrenceReset() {
    occurrences = [];
    links = null;
    weaves.clear();
    decisions.clear();
    steps = [];
    lastCustody = null;
    status = 'idle';
    linkedAt = null;
    custody.add(
      actor: 'system',
      action: 'investigation.reset',
      detail: 'Cleared link results, claims and decisions. Evidence manifest is unchanged.',
    );
  }

  String get shortManifestHash => shortHash(custody.lastHash);
}

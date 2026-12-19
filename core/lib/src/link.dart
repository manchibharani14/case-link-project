import 'extract.dart';
import 'models.dart';
import 'rank.dart';

class LinkResult {
  final List<Network> networks;
  final List<Lead> leads;
  final List<String> unlinked;
  final List<SharedIdentifier> allShared;
  final int identifierCount;
  final int ignoredCount;
  final List<Occurrence> ignoredOccurrences;

  LinkResult({
    required this.networks,
    required this.leads,
    required this.unlinked,
    required this.allShared,
    required this.identifierCount,
    required this.ignoredCount,
    required this.ignoredOccurrences,
  });
}

class _UnionFind {
  final Map<String, String> _parent = {};

  void add(String x) => _parent.putIfAbsent(x, () => x);

  String find(String x) {
    var root = x;
    while (_parent[root] != root) {
      root = _parent[root]!;
    }
    var cur = x;
    while (_parent[cur] != cur) {
      final next = _parent[cur]!;
      _parent[cur] = root;
      cur = next;
    }
    return root;
  }

  void union(String a, String b) {
    final ra = find(a);
    final rb = find(b);
    if (ra != rb) _parent[rb] = ra;
  }
}

/// Groups complaints that share identifiers. Rule based and explainable:
/// - A shared hard identifier (phone, UPI, account, wallet) in 3+ complaints
///   merges them.
/// - A shared domain or IP in 3+ complaints merges them.
/// - An identifier shared by only 2 complaints is a weak bridge. It merges
///   only when the same pair shares a second hard identifier. Otherwise it
///   stays a dashed lead for a person to review.
/// - Identical wording (script similarity) only ever gives a dashed lead.
class LinkAnalyzer {
  static LinkResult analyze({
    required Dataset dataset,
    required List<Occurrence> occurrences,
    String? Function(List<Complaint> members)? labelFor,
  }) {
    final complaints = dataset.complaints;
    final byId = {for (final c in complaints) c.id: c};
    final registry = dataset.registry;
    final order = {for (var i = 0; i < complaints.length; i++) complaints[i].id: i};

    final ignored = occurrences.where((o) => o.ignored).toList();
    final active = occurrences.where((o) => !o.ignored).toList();

    // Group active occurrences by (type, value).
    final grouped = <String, List<Occurrence>>{};
    for (final o in active) {
      grouped.putIfAbsent('${o.type.name}|${o.value}', () => []).add(o);
    }

    final sharedGroups = <SharedIdentifier>[];
    for (final entry in grouped.entries) {
      final occ = entry.value;
      final ids = occ.map((o) => o.complaintId).toSet().toList()
        ..sort((a, b) => (order[a] ?? 0).compareTo(order[b] ?? 0));
      if (ids.length < 2) continue;
      occ.sort((a, b) {
        final c = (order[a.complaintId] ?? 0).compareTo(order[b.complaintId] ?? 0);
        if (c != 0) return c;
        return a.line.compareTo(b.line);
      });
      final type = occ.first.type;
      final value = occ.first.value;
      sharedGroups.add(SharedIdentifier(
        type: type,
        value: value,
        display: displayIdentifier(type, value),
        complaintIds: ids,
        occurrences: occ,
      ));
    }
    sharedGroups.sort((a, b) {
      final bySupport = b.support.compareTo(a.support);
      if (bySupport != 0) return bySupport;
      return a.type.index.compareTo(b.type.index);
    });

    // Pair -> shared identifiers between the pair.
    final pairGroups = <String, List<SharedIdentifier>>{};
    for (final g in sharedGroups) {
      final ids = g.complaintIds;
      for (var i = 0; i < ids.length; i++) {
        for (var j = i + 1; j < ids.length; j++) {
          pairGroups.putIfAbsent('${ids[i]}|${ids[j]}', () => []).add(g);
        }
      }
    }

    final uf = _UnionFind();
    for (final c in complaints) {
      uf.add(c.id);
    }

    final weakPairs = <String>{};
    for (final entry in pairGroups.entries) {
      final parts = entry.key.split('|');
      final a = parts[0];
      final b = parts[1];
      final groups = entry.value;

      // Strong identifiers: support 3+ for any type.
      final strong = groups.where((g) => g.support >= 3).toList();
      if (strong.isNotEmpty) {
        uf.union(a, b);
        continue;
      }
      // All groups here have support exactly 2.
      final hard = groups.where((g) => g.type.isHardLink).toList();
      if (hard.length >= 2) {
        // Two independent hard identifiers shared by the same pair.
        uf.union(a, b);
        continue;
      }
      weakPairs.add(entry.key);
    }

    // Build components.
    final components = <String, List<String>>{};
    for (final c in complaints) {
      components.putIfAbsent(uf.find(c.id), () => []).add(c.id);
    }
    final merged = components.values.where((m) => m.length >= 2).toList()
      ..sort((a, b) {
        final bySize = b.length.compareTo(a.length);
        if (bySize != 0) return bySize;
        return (order[a.first] ?? 0).compareTo(order[b.first] ?? 0);
      });

    final today = DateTime.tryParse(dataset.today) ?? DateTime(2026, 12, 14);
    final networks = <Network>[];
    final linked = <String>{};
    const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';

    for (var i = 0; i < merged.length; i++) {
      final members = merged[i]..sort(
          (a, b) => (order[a] ?? 0).compareTo(order[b] ?? 0));
      linked.addAll(members);
      final memberSet = members.toSet();
      final netId = 'NET-${letters[i % letters.length]}';

      final shared = sharedGroups
          .where((g) =>
              g.complaintIds.where(memberSet.contains).length >= 2 &&
              g.complaintIds.every(memberSet.contains))
          .toList();

      final citedAccounts = shared
          .where((g) => g.type == IdType.account)
          .map((g) => g.value)
          .toSet();
      final memberOccurrences =
          occurrences.where((o) => memberSet.contains(o.complaintId)).toList();

      final accounts = Ranker.rank(
        networkId: netId,
        citedAccounts: citedAccounts,
        occurrences: memberOccurrences,
        dataset: dataset,
        today: today,
      );

      final memberComplaints = members.map((id) => byId[id]!).toList();
      final name = labelFor != null
          ? (labelFor(memberComplaints) ?? 'Linked complaints')
          : 'Linked complaints';

      networks.add(Network(
        id: netId,
        name: name,
        complaintIds: members,
        shared: shared,
        accounts: accounts,
      ));
    }

    final unlinked = complaints
        .map((c) => c.id)
        .where((id) => !linked.contains(id))
        .toList();

    // Dashed leads from weak bridges. Skip pairs already merged together.
    final leads = <Lead>[];
    var leadSeq = 1;
    final weakEntries = weakPairs.toList()..sort();
    for (final key in weakEntries) {
      final parts = key.split('|');
      final a = parts[0];
      final b = parts[1];
      if (uf.find(a) == uf.find(b)) continue;
      final groups = pairGroups[key]!;
      final g = groups.first;
      final citations = <Citation>[];
      for (final other in [a, b]) {
        final occ = g.occurrences.where((o) => o.complaintId == other);
        if (occ.isEmpty) continue;
        final o = occ.first;
        citations.add(_citation(registry, o));
      }
      leads.add(Lead(
        id: 'LEAD-${leadSeq++}',
        kind: 'weak_bridge',
        complaintIds: [a, b],
        title: 'Weak bridge: ${g.type.label} ${g.display}',
        explanation:
            '${g.type.label} ${g.display} appears in only 2 complaints (${a}${linked.contains(a) ? '' : ' (unlinked)'} and $b${linked.contains(b) ? '' : ' (unlinked)'}). '
            'Two complaints are not enough to merge them automatically. A person must confirm this lead.',
        shared: groups,
        evidence: citations,
      ));
    }

    // Dashed leads from script similarity (unmerged pairs, at least one side
    // already in a network, no weak bridge between them already).
    final leadPairs = weakPairs;
    final textTokens = {
      for (final c in complaints) c.id: _scriptTokens(c.primaryFile.content),
    };
    final byComplaint = {for (final c in complaints) c.id: c};
    final candidates = <({String a, String b, double score, List<String> common})>[];
    for (var i = 0; i < complaints.length; i++) {
      for (var j = i + 1; j < complaints.length; j++) {
        final a = complaints[i].id;
        final b = complaints[j].id;
        if (uf.find(a) == uf.find(b)) continue;
        if (leadPairs.contains('$a|$b') || leadPairs.contains('$b|$a')) continue;
        final aLinked = linked.contains(a);
        final bLinked = linked.contains(b);
        if (!aLinked && !bLinked) continue;
        final ta = textTokens[a]!;
        final tb = textTokens[b]!;
        if (ta.isEmpty || tb.isEmpty) continue;
        final common = ta.intersection(tb);
        final union = ta.union(tb).length;
        if (union == 0) continue;
        final score = common.length / union;
        if (score >= 0.45) {
          candidates.add((a: a, b: b, score: score, common: common.toList()..sort()));
        }
      }
    }
    candidates.sort((x, y) => y.score.compareTo(x.score));
    final usedUnlinked = <String>{};
    for (final cand in candidates) {
      // One script lead per unlinked complaint keeps the list clean.
      final unlinkedSide = !linked.contains(cand.a) ? cand.a : cand.b;
      if (!usedUnlinked.add(unlinkedSide)) continue;
      final listed = !linked.contains(cand.a) ? cand.a : cand.b;
      final caseSide = !linked.contains(cand.a) ? cand.b : cand.a;
      final pct = (cand.score * 100).round();
      final sample = cand.common.take(5).join(', ');
      leads.add(Lead(
        id: 'LEAD-${leadSeq++}',
        kind: 'script_similarity',
        complaintIds: [listed, caseSide],
        title: 'Similar script: $listed and $caseSide',
        explanation:
            'Wording matches $pct%. Shared phrases: $sample. '
            'Script similarity is a lead only. It does not merge complaints; a person must confirm.',
        score: cand.score,
        evidence: [
          _firstDescriptiveCitation(registry, byComplaint[listed]!),
          _firstDescriptiveCitation(registry, byComplaint[caseSide]!),
        ],
      ));
    }

    return LinkResult(
      networks: networks,
      leads: leads,
      unlinked: unlinked,
      allShared: sharedGroups,
      identifierCount: occurrences.length,
      ignoredCount: ignored.length,
      ignoredOccurrences: ignored,
    );
  }

  static Citation _citation(Map<String, EvidenceFile> registry, Occurrence o) {
    final file = registry[o.fileId]!;
    return Citation(
      fileId: o.fileId,
      fileLabel: o.fileName,
      line: o.line,
      quote: o.lineText,
      fileSha256: file.sha256,
      complaintId: o.complaintId,
    );
  }

  static Citation _firstDescriptiveCitation(
    Map<String, EvidenceFile> registry,
    Complaint c,
  ) {
    final file = c.primaryFile;
    final lines = file.lines;
    var best = 0;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].trim().split(RegExp(r'\s+')).length >= 8) {
        best = i;
        break;
      }
    }
    return Citation(
      fileId: file.id,
      fileLabel: file.name,
      line: best + 1,
      quote: lines[best].trim(),
      fileSha256: file.sha256,
      complaintId: c.id,
    );
  }

  static const Set<String> _stopWords = {
    'the', 'a', 'an', 'to', 'of', 'and', 'in', 'on', 'was', 'were', 'is', 'are',
    'my', 'i', 'me', 'for', 'with', 'that', 'this', 'it', 'at', 'by', 'from',
    'as', 'be', 'has', 'have', 'had', 'they', 'them', 'their', 'not', 'after',
    'but', 'or', 'so', 'we', 'he', 'she', 'his', 'her', 'you', 'your', 'our',
    'all', 'also', 'then', 'than', 'when', 'who', 'which', 'what', 'into',
    'about', 'asked', 'told', 'said', 'very', 'more', 'one', 'two', 'there',
    'complaint', 'complaints', 'cyber', 'crime', 'portal', 'complainant',
    'incident', 'reported', 'report', 'matter', 'helpline', 'rs', 'rupees',
    'money', 'paid', 'pay', 'payment', 'payments', 'sent', 'send', 'transferred',
    'transfer', 'account', 'upi', 'number', 'phone', 'call', 'called',
    'received', 'realised', 'realized', 'fraud', 'fraudster',
  };

  /// Words used for script similarity. Digits and identifier-like tokens are
  /// dropped so that shared identifiers do not inflate the text score.
  static Set<String> _scriptTokens(String text) {
    final tokens = <String>{};
    final words = Extractor.normalizeDigits(text.toLowerCase())
        .split(RegExp(r'[^a-z]+'));
    for (final w in words) {
      if (w.length < 4) continue;
      if (_stopWords.contains(w)) continue;
      tokens.add(w);
    }
    return tokens;
  }
}

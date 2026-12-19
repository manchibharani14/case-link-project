import 'models.dart';

/// Ranks accounts by recency, money possibly left, victims and volume.
/// Every point has a reason an officer can check.
class Ranker {
  static const int _maxRecency = 30;
  static const int _maxLeft = 25;
  static const int _maxVictims = 30;
  static const int _maxVolume = 15;

  /// Ranks every account linked to [networkId]. [citedAccounts] are the
  /// accounts named in the network's complaints. Further accounts are found
  /// by following ledger transfers (the money trail).
  static List<AccountScore> rank({
    required String networkId,
    required Set<String> citedAccounts,
    required List<Occurrence> occurrences,
    required Dataset dataset,
    required DateTime today,
  }) {
    final rows = dataset.ledgerRows;
    final accounts = <String, List<LedgerRow>>{};

    // Index ledger rows by account.
    for (final row in rows) {
      if (row.from.length >= 9 && row.from.length <= 18) {
        accounts.putIfAbsent(row.from, () => []).add(row);
      }
      if (row.to.length >= 9 && row.to.length <= 18) {
        accounts.putIfAbsent(row.to, () => []).add(row);
      }
    }

    // Victims per account from complaint occurrences in this network.
    final victimsByAccount = <String, Set<String>>{};
    for (final o in occurrences) {
      if (o.ignored || o.type != IdType.account) continue;
      victimsByAccount.putIfAbsent(o.value, () => <String>{}).add(o.complaintId);
    }

    // Follow money: BFS from cited accounts through outgoing transfers.
    final hop = <String, int>{};
    final reachedFrom = <String, List<String>>{};
    final queue = <String>[];
    for (final a in citedAccounts) {
      hop[a] = 0;
      queue.add(a);
    }
    var qi = 0;
    while (qi < queue.length) {
      final current = queue[qi++];
      final currentHop = hop[current]!;
      if (currentHop >= 3) continue;
      for (final row in rows) {
        if (row.from != current) continue;
        final to = row.to;
        if (to.length < 9 || to.length > 18) continue;
        if (hop.containsKey(to)) {
          if (hop[to] == currentHop + 1 &&
              !(reachedFrom[to] ?? const []).contains(current)) {
            reachedFrom.putIfAbsent(to, () => []).add(current);
          }
          continue;
        }
        hop[to] = currentHop + 1;
        reachedFrom[to] = [current];
        queue.add(to);
      }
    }

    final scores = <AccountScore>[];
    for (final entry in hop.entries) {
      final account = entry.key;
      final txs = accounts[account] ?? const <LedgerRow>[];
      final creditRows = txs.where((t) => t.to == account).toList();
      final debitRows = txs.where((t) => t.from == account).toList();
      final inflow = creditRows.fold<int>(0, (s, t) => s + t.amount);
      final outflow = debitRows.fold<int>(0, (s, t) => s + t.amount);
      final balanceLeft = inflow - outflow;
      final victims = victimsByAccount[account] ?? const <String>{};

      String lastActivity = '';
      for (final t in txs) {
        if (lastActivity.isEmpty || t.date.compareTo(lastActivity) > 0) {
          lastActivity = t.date;
        }
      }
      var daysSince = 999;
      if (lastActivity.isNotEmpty) {
        final parsed = DateTime.tryParse(lastActivity);
        if (parsed != null) {
          daysSince = today.difference(parsed).inDays;
          if (daysSince < 0) daysSince = 0;
        }
      }

      // 1. Recency
      final double recencyPoints;
      final String recencyDetail;
      if (lastActivity.isEmpty) {
        recencyPoints = 0;
        recencyDetail = 'No ledger activity found';
      } else if (daysSince <= 3) {
        recencyPoints = 30;
        recencyDetail = 'Last activity $lastActivity ($daysSince days ago)';
      } else if (daysSince <= 7) {
        recencyPoints = 26;
        recencyDetail = 'Last activity $lastActivity ($daysSince days ago)';
      } else if (daysSince <= 14) {
        recencyPoints = 20;
        recencyDetail = 'Last activity $lastActivity ($daysSince days ago)';
      } else if (daysSince <= 30) {
        recencyPoints = 13;
        recencyDetail = 'Last activity $lastActivity ($daysSince days ago)';
      } else if (daysSince <= 60) {
        recencyPoints = 6;
        recencyDetail = 'Last activity $lastActivity ($daysSince days ago)';
      } else {
        recencyPoints = 0;
        recencyDetail = 'Last activity $lastActivity ($daysSince days ago)';
      }

      // 2. Money possibly left (inflow minus outflow, capped at Rs 5,00,000)
      final leftClamped = balanceLeft <= 0 ? 0 : balanceLeft;
      final leftPoints =
          (leftClamped.clamp(0, 500000) / 500000) * _maxLeft;
      final leftDetail =
          'Rs ${_inr(balanceLeft)} may be left (inflow Rs ${_inr(inflow)} minus outflow Rs ${_inr(outflow)})';

      // 3. Victims (capped at 15 victims)
      final victimPoints =
          (victims.length.clamp(0, 15) / 15) * _maxVictims;
      final victimDetail = victims.isEmpty
          ? 'No complaint names this account directly'
          : '${victims.length} complaints name this account';

      // 4. Volume (total credits, capped at Rs 10,00,000)
      final volumePoints =
          (inflow.clamp(0, 1000000) / 1000000) * _maxVolume;
      final volumeDetail =
          'Rs ${_inr(inflow)} credited in ${creditRows.length} transfers';

      final parts = [
        ScorePart(
          label: 'Recency',
          points: recencyPoints,
          maxPoints: _maxRecency.toDouble(),
          detail: recencyDetail,
        ),
        ScorePart(
          label: 'Money possibly left',
          points: leftPoints,
          maxPoints: _maxLeft.toDouble(),
          detail: leftDetail,
        ),
        ScorePart(
          label: 'Victims',
          points: victimPoints,
          maxPoints: _maxVictims.toDouble(),
          detail: victimDetail,
        ),
        ScorePart(
          label: 'Volume',
          points: volumePoints,
          maxPoints: _maxVolume.toDouble(),
          detail: volumeDetail,
        ),
      ];

      final rawScore = parts.fold<double>(0, (s, p) => s + p.points);
      final score = (rawScore * 10).round() / 10;

      scores.add(AccountScore(
        account: account,
        networkId: networkId,
        score: score,
        rank: 0,
        parts: parts,
        victims: victims.length,
        credits: creditRows.length,
        debits: debitRows.length,
        inflow: inflow,
        outflow: outflow,
        balanceLeft: balanceLeft,
        lastActivity: lastActivity,
        daysSinceLast: daysSince,
        hop: entry.value,
        reachedFrom: reachedFrom[account] ?? const [],
        citedByVictims: citedAccounts.contains(account),
      ));
    }

    scores.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return a.account.compareTo(b.account);
    });
    final ranked = <AccountScore>[];
    for (var i = 0; i < scores.length; i++) {
      final s = scores[i];
      ranked.add(AccountScore(
        account: s.account,
        networkId: s.networkId,
        score: s.score,
        rank: i + 1,
        parts: s.parts,
        victims: s.victims,
        credits: s.credits,
        debits: s.debits,
        inflow: s.inflow,
        outflow: s.outflow,
        balanceLeft: s.balanceLeft,
        lastActivity: s.lastActivity,
        daysSinceLast: s.daysSinceLast,
        hop: s.hop,
        reachedFrom: s.reachedFrom,
        citedByVictims: s.citedByVictims,
      ));
    }
    return ranked;
  }
}

String _inr(int value) {
  final s = value.abs().toString();
  final negative = value < 0;
  String out;
  if (s.length <= 3) {
    out = s;
  } else {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    out = '${groups.join(',')},$last3';
  }
  return negative ? '-$out' : out;
}

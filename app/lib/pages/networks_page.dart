import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../ui.dart';

class NetworksPage extends StatelessWidget {
  final AppState state;
  const NetworksPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    if (!state.linked) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: EmptyState(
              icon: Icons.hub_rounded,
              title: 'No networks yet',
              body: 'Press "Link the cases" to group complaints that share phones, UPI IDs, accounts, wallets, sites or IPs.',
              action: FilledButton.icon(
                onPressed: () => state.link(),
                icon: const Icon(Icons.link_rounded, size: 18),
                label: Text(state.linking ? 'Linking…' : 'Link the cases'),
              ),
            ),
          ),
        ),
      );
    }

    final nets = listMaps(state.snapshot!['networks']);
    final selected = nets.firstWhere(
      (n) => n['id'] == state.selectedNetworkId,
      orElse: () => nets.isEmpty ? <String, dynamic>{} : nets.first,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 1000;
              final list = Column(
                children: [
                  for (var i = 0; i < nets.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _NetworkCard(
                        state: state,
                        network: nets[i],
                        index: i,
                        selected: nets[i]['id'] == selected['id'],
                      ),
                    ),
                  if (!wide) const SizedBox(height: 4),
                ],
              );
              final detail = _NetworkDetail(
                state: state,
                network: selected,
                index: nets.indexWhere((n) => n['id'] == selected['id']),
              );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 312, child: list),
                    const SizedBox(width: 16),
                    Expanded(child: detail),
                  ],
                );
              }
              return Column(children: [list, detail]);
            },
          ),
        ),
      ),
    );
  }
}

String _shortValue(String value) {
  if (value.length <= 18) return value;
  return '${value.substring(0, 8)}…${value.substring(value.length - 4)}';
}

IconData _typeIcon(String? type) {
  switch (type) {
    case 'phone':
      return Icons.call_outlined;
    case 'upi':
      return Icons.alternate_email_rounded;
    case 'account':
      return Icons.account_balance_outlined;
    case 'wallet':
      return Icons.currency_bitcoin_rounded;
    case 'domain':
      return Icons.language_rounded;
    case 'ip':
      return Icons.dns_outlined;
    default:
      return Icons.tag_rounded;
  }
}

class _NetworkCard extends StatelessWidget {
  final AppState state;
  final Map<String, dynamic> network;
  final int index;
  final bool selected;

  const _NetworkCard({
    required this.state,
    required this.network,
    required this.index,
    required this.selected,
  });

  @override
  Widget build(BuildContext context) {
    final color = kNetworkColors[index % kNetworkColors.length];
    final letter = String.fromCharCode(65 + index);
    final shared = listMaps(network['shared']);
    final accounts = listMaps(network['accounts']);
    final top = accounts.isEmpty ? null : accounts.first;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.zero,
        onTap: () => state.selectNetwork(network['id'] as String),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? AppColors.panelHi : AppColors.panel,
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: selected ? color.withValues(alpha: 0.65) : AppColors.border,
              width: selected ? 1.4 : 1,
            ),

          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                  ),
                  const SizedBox(width: 8),
                  Text('Network $letter',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color)),
                  const Spacer(),
                  Text('${network['size']} complaints',
                      style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                ],
              ),
              const SizedBox(height: 8),
              Text('${network['name']}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.2)),
              const SizedBox(height: 4),
              Text('Reported loss ${fmtInr((network['totalLoss'] as num?) ?? 0)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  for (final s in shared.take(3))
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.bgSoft,
                        borderRadius: BorderRadius.zero,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text('${typeShortLabel(s['type'] as String?)}: ${_shortValue('${s['value']}')}',
                          style: mono(size: 10.3, color: AppColors.muted)),
                    ),
                  if (shared.length > 3)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text('+${shared.length - 3} more',
                          style: const TextStyle(fontSize: 10.5, color: AppColors.faint)),
                    ),
                ],
              ),
              if (top != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.leaderboard_outlined, size: 13, color: AppColors.faint),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('Top account ${_shortValue('${top['account']}')}',
                          style: mono(size: 10.8, color: AppColors.muted),
                          overflow: TextOverflow.ellipsis),
                    ),
                    Text('${top['score']}',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NetworkDetail extends StatelessWidget {
  final AppState state;
  final Map<String, dynamic> network;
  final int index;

  const _NetworkDetail({required this.state, required this.network, required this.index});

  @override
  Widget build(BuildContext context) {
    final color = kNetworkColors[index % kNetworkColors.length];
    final letter = String.fromCharCode(65 + index);
    final shared = listMaps(network['shared']);
    final accounts = listMaps(network['accounts']);
    final complaintIds = ((network['complaintIds'] as List?) ?? const []).cast<String>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.14),
                  border: Border.all(color: color.withValues(alpha: 0.6), width: 1.4),
                ),
                alignment: Alignment.center,
                child: Text(letter,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Network $letter · ${network['name']}',
                        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.2)),
                    const SizedBox(height: 4),
                    Text(
                      '${network['size']} complaints joined by ${shared.length} shared identifiers · complaints ${complaintIds.first}–${complaintIds.last}',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(fmtInr((network['totalLoss'] as num?) ?? 0),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const Text('total reported loss',
                      style: TextStyle(fontSize: 11, color: AppColors.faint)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Panel(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle(
                'Shared identifiers',
                subtitle: 'An identifier in 3 or more complaints merges them. Support is the number of complaints that name it. Hover a chip to see which complaints.',
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in shared)
                    Tooltip(
                      message:
                          '${s['typeLabel']} ${s['display']}\nNamed in ${s['support']} complaints: ${((s['complaintIds'] as List?) ?? const []).cast<String>().take(14).join(', ')}${((s['complaintIds'] as List?) ?? const []).length > 14 ? ' …' : ''}',
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: typeColor(s['type'] as String?).withValues(alpha: 0.07),
                          borderRadius: BorderRadius.zero,
                          border: Border.all(color: typeColor(s['type'] as String?).withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_typeIcon(s['type'] as String?),
                                size: 15, color: typeColor(s['type'] as String?)),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('${(s['typeLabel'] as String? ?? '').toUpperCase()}',
                                    style: TextStyle(
                                        fontSize: 9.2,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.5,
                                        color: typeColor(s['type'] as String?).withValues(alpha: 0.9))),
                                Text('${s['display']}', style: mono(size: 12.5, weight: FontWeight.w600)),
                              ],
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.bgSoft,
                                borderRadius: BorderRadius.zero,
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Text('×${s['support']}',
                                  style: mono(size: 11, color: AppColors.muted, weight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Panel(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle(
                'Link map',
                subtitle: 'Inner nodes are shared identifiers. Outer nodes are complaints. A line means the complaint names that identifier.',
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 360,
                child: CustomPaint(
                  painter: _NetworkGraphPainter(
                    networkId: '${network['id']}',
                    complaintIds: complaintIds,
                    shared: shared.take(7).toList(),
                    color: color,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Panel(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle(
                'Account ranking',
                subtitle: 'Rule-based score, not a language model: recency (30) + money possibly left (25) + victims (30) + volume (15). Hover or click a row to see each point.',
              ),
              const SizedBox(height: 10),
              if (accounts.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text('No accounts found for this network.',
                      style: TextStyle(color: AppColors.muted, fontSize: 13)),
                )
              else
                for (var i = 0; i < accounts.length; i++)
                  _AccountRow(
                    key: ValueKey('${network['id']}-${accounts[i]['account']}'),
                    account: accounts[i],
                    color: color,
                    index: i,
                  ),
              const SizedBox(height: 8),
              const Text(
                'Rank 1 = review first. Rank is a priority for a person to check, not a finding of guilt. Accounts with hop 1 or more were reached by following ledger transfers and are not named in complaints.',
                style: TextStyle(fontSize: 11.8, color: AppColors.faint, height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AccountRow extends StatefulWidget {
  final Map<String, dynamic> account;
  final Color color;
  final int index;

  const _AccountRow({
    super.key,
    required this.account,
    required this.color,
    required this.index,
  });

  @override
  State<_AccountRow> createState() => _AccountRowState();
}

class _AccountRowState extends State<_AccountRow> {
  bool _expanded = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.account;
    final score = (a['score'] as num?)?.toDouble() ?? 0;
    final scoreColor = score >= 80
        ? AppColors.red
        : score >= 60
            ? AppColors.amber
            : AppColors.cyan;
    final cited = a['citedByVictims'] == true;
    final hop = a['hop'] as int? ?? 0;
    final reachedFrom = ((a['reachedFrom'] as List?) ?? const []).cast<String>();
    final parts = listMaps(a['parts']);
    final tooltip = StringBuffer('Score ${score.toStringAsFixed(1)} / 100\n');
    for (final p in parts) {
      tooltip.writeln(
          '${p['label']}: ${(p['points'] as num).toStringAsFixed(1)}/${(p['maxPoints'] as num).round()} — ${p['detail']}');
    }

    return Tooltip(
      message: tooltip.toString().trim(),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: InkWell(
          borderRadius: BorderRadius.zero,
          onTap: () => setState(() => _expanded = !_expanded),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: _expanded || _hover ? AppColors.panelHi : Colors.transparent,
              borderRadius: BorderRadius.zero,
              border: Border.all(
                color: _expanded ? AppColors.border : Colors.transparent,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scoreColor.withValues(alpha: 0.12),
                        border: Border.all(color: scoreColor.withValues(alpha: 0.45)),
                      ),
                      child: Text('${a['rank']}',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: scoreColor)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${a['account']}', style: mono(size: 14, weight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (cited)
                                Pill(text: 'Named in complaints', color: widget.color, fontSize: 10)
                              else
                                Pill(
                                  text: 'Reached via money trail · hop $hop',
                                  color: AppColors.violet,
                                  icon: Icons.route_rounded,
                                  fontSize: 10,
                                ),
                              if (!cited && reachedFrom.isNotEmpty)
                                Text('from ${reachedFrom.join(', ')}',
                                    style: mono(size: 10.5, color: AppColors.faint)),
                              if (a['balanceLeft'] != null && (a['balanceLeft'] as num) < 0)
                                const Pill(text: 'Outflow above recorded inflow', color: AppColors.slate, fontSize: 10),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${a['victims']} victims cite · ${fmtInr((a['inflow'] as num?) ?? 0)} in · ${fmtInr((a['balanceLeft'] as num?) ?? 0)} possibly left · ${a['credits']} credits, ${a['debits']} debits · last ${a['lastActivity']}',
                            style: const TextStyle(fontSize: 11.5, color: AppColors.muted, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 96,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(score.toStringAsFixed(1),
                                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: scoreColor)),
                              const SizedBox(width: 3),
                              const Text('/100', style: TextStyle(fontSize: 10, color: AppColors.faint)),
                            ],
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.zero,
                            child: LinearProgressIndicator(
                              value: (score / 100).clamp(0.0, 1.0),
                              minHeight: 5,
                              backgroundColor: AppColors.border,
                              color: scoreColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(_expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        size: 18, color: AppColors.faint),
                  ],
                ),
                if (_expanded) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    decoration: BoxDecoration(
                      color: AppColors.bgSoft,
                      borderRadius: BorderRadius.zero,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        for (final p in parts)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 150,
                                  child: Text('${p['label']}',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('${p['detail']}',
                                          style: const TextStyle(
                                              fontSize: 11.5, color: AppColors.muted, height: 1.35)),
                                      const SizedBox(height: 5),
                                      ClipRRect(
                                        borderRadius: BorderRadius.zero,
                                        child: LinearProgressIndicator(
                                          value: ((p['points'] as num) / ((p['maxPoints'] as num) == 0 ? 1 : (p['maxPoints'] as num)))
                                              .clamp(0.0, 1.0)
                                              .toDouble(),
                                          minHeight: 4,
                                          backgroundColor: AppColors.border,
                                          color: scoreColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                SizedBox(
                                  width: 58,
                                  child: Text(
                                    '${(p['points'] as num).toStringAsFixed(1)} / ${(p['maxPoints'] as num).round()}',
                                    textAlign: TextAlign.right,
                                    style: mono(size: 11.2, color: AppColors.text),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NetworkGraphPainter extends CustomPainter {
  final String networkId;
  final List<String> complaintIds;
  final List<Map<String, dynamic>> shared;
  final Color color;

  _NetworkGraphPainter({
    required this.networkId,
    required this.complaintIds,
    required this.shared,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (complaintIds.isEmpty) return;
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = math.min(size.width, size.height) * 0.5 - 36;
    final innerR = outerR * 0.42;

    final positions = <String, Offset>{};
    final n = complaintIds.length;
    for (var i = 0; i < n; i++) {
      final angle = -math.pi / 2 + (2 * math.pi * i / n);
      positions[complaintIds[i]] = center + Offset(math.cos(angle) * outerR, math.sin(angle) * outerR);
    }

    final hubPos = <Offset>[];
    final hubColors = <Color>[];
    final hubLabels = <String>[];
    for (var i = 0; i < shared.length; i++) {
      final s = shared[i];
      final angle = -math.pi / 2 + (2 * math.pi * i / shared.length) + (shared.length > 1 ? 0.35 : 0);
      hubPos.add(center + Offset(math.cos(angle) * innerR, math.sin(angle) * innerR));
      hubColors.add(typeColor(s['type'] as String?));
      hubLabels.add('${typeShortLabel(s['type'] as String?)} ×${s['support']}');
    }

    // Edges from each hub to the complaints that name it.
    for (var i = 0; i < shared.length; i++) {
      final ids = ((shared[i]['complaintIds'] as List?) ?? const []).cast<String>();
      final p = Paint()
        ..color = hubColors[i].withValues(alpha: 0.2)
        ..strokeWidth = 1.1
        ..style = PaintingStyle.stroke;
      for (final id in ids) {
        final target = positions[id];
        if (target == null) continue;
        canvas.drawLine(hubPos[i], target, p);
      }
    }

    // Complaint nodes on the outer ring.
    for (var i = 0; i < n; i++) {
      final id = complaintIds[i];
      final pos = positions[id]!;
      canvas.drawCircle(pos, 13, Paint()..color = color.withValues(alpha: 0.22));
      canvas.drawCircle(pos, 9.5, Paint()..color = color);
      canvas.drawCircle(
        pos,
        9.5,
        Paint()
          ..color = AppColors.panel
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final dir = pos - center;
      final labelPos = pos + dir / dir.distance * 20;
      final tp = TextPainter(
        text: TextSpan(
          text: id,
          style: TextStyle(fontFamily: 'monospace', fontSize: 10.5, color: AppColors.muted, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, labelPos - Offset(tp.width / 2, tp.height / 2));
    }

    // Central label shadow.
    canvas.drawCircle(center, 26, Paint()..color = AppColors.bg.withValues(alpha: 0.55));

    // Hub chips on the inner ring.
    for (var i = 0; i < hubPos.length; i++) {
      final tp = TextPainter(
        text: TextSpan(
          text: hubLabels[i],
          style: TextStyle(fontFamily: 'monospace', fontSize: 10.5, color: hubColors[i], fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final w = tp.width + 18;
      const h = 22.0;
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: hubPos[i], width: w, height: h),
        Radius.zero,
      );
      canvas.drawRRect(rect, Paint()..color = AppColors.panelHi);
      canvas.drawRRect(
        rect,
        Paint()
          ..color = hubColors[i].withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      tp.paint(canvas, hubPos[i] - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _NetworkGraphPainter oldDelegate) {
    return oldDelegate.networkId != networkId ||
        oldDelegate.complaintIds.length != complaintIds.length ||
        oldDelegate.shared.length != shared.length ||
        oldDelegate.color != color;
  }
}

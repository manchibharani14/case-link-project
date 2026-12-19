import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../ui.dart';

class OverviewPage extends StatelessWidget {
  final AppState state;
  const OverviewPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final snap = state.snapshot!;
    final summary = state.summary;
    final linked = state.linked;
    final complaints = listMaps(snap['complaints']);
    final nets = listMaps(snap['networks']);
    final leads = listMaps(snap['leads']);
    final steps = listMaps(snap['steps']);
    final guards = mapOf(snap['guards']);
    final leadComplaintIds = <String>{
      for (final l in leads) ...((l['complaintIds'] as List?) ?? const []).cast<String>(),
    };
    final netLabels = <String, String>{
      for (var i = 0; i < nets.length; i++)
        nets[i]['id'] as String: 'Network ${String.fromCharCode(65 + i)}',
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.loadError != null) ...[
                _ErrorBanner(message: state.loadError!),
                const SizedBox(height: 14),
              ],
              _Hero(state: state, linked: linked, nets: nets, summary: summary),
              const SizedBox(height: 14),
              _Stats(summary: summary, linked: linked),
              const SizedBox(height: 14),
              _DotsPanel(
                state: state,
                complaints: complaints,
                nets: nets,
                linked: linked,
                leadComplaintIds: leadComplaintIds,
                netLabels: netLabels,
              ),
              if (linked) ...[
                const SizedBox(height: 14),
                _GuardsPanel(summary: summary, guards: guards),
                const SizedBox(height: 14),
                _StepsPanel(steps: steps),
              ],
              const SizedBox(height: 14),
              const _SdgPanel(),
              const SizedBox(height: 14),
              const _LimitsPanel(),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      borderColor: AppColors.red.withValues(alpha: 0.5),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.red, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message,
                style: const TextStyle(color: AppColors.red, fontSize: 13, height: 1.4)),
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final AppState state;
  final bool linked;
  final List<Map<String, dynamic>> nets;
  final Map<String, dynamic> summary;

  const _Hero({required this.state, required this.linked, required this.nets, required this.summary});

  @override
  Widget build(BuildContext context) {
    final netCount = summary['networks'] as int? ?? 0;
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.bg,
        border: Border.all(color: AppColors.border, width: 2),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 880;
          final left = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (linked)
                const Pill(text: 'LINKED · READY FOR HUMAN REVIEW', color: AppColors.green, icon: Icons.check_circle_outline_rounded, fontSize: 10.5)
              else
                const Pill(text: 'OBSERVE · LINK · WEAVE · VERIFY · FLAG · HUMAN GATE', color: AppColors.cyan, icon: Icons.auto_awesome_outlined, fontSize: 10.5),
              const SizedBox(height: 16),
              Text.rich(
                TextSpan(
                  children: linked
                      ? [
                          const TextSpan(text: '50 complaints.\n'),
                          TextSpan(
                            text: '$netCount networks found.',
                            style: const TextStyle(color: AppColors.muted, fontStyle: FontStyle.italic),
                          ),
                        ]
                      : const [
                          TextSpan(text: '50 separate complaints.\n'),
                          TextSpan(
                            text: 'One fraud gang.',
                            style: TextStyle(color: AppColors.muted, fontStyle: FontStyle.italic),
                          ),
                        ],
                ),
                style: display(size: 38, height: 1.08, weight: FontWeight.w700, spacing: -0.8),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 660),
                child: Text(
                  linked
                      ? 'Graph analysis merged complaints that share phones, UPI IDs, accounts, wallets, sites or IPs. ${summary['unlinked']} complaints stay unlinked. Own numbers, helplines and official portals were ignored. Each network now has a case file with cited claims, waiting for your approval.'
                      : 'Each victim files alone. This system reads the complaint text, extracts phones, UPI IDs, accounts, wallets, sites and IPs, and links complaints that share them. Then it weaves one case file where every finding points to a source line.',
                  style: const TextStyle(fontSize: 14, color: AppColors.muted, height: 1.55),
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: state.linking ? null : () => state.link(),
                    icon: state.linking
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.bg),
                          )
                        : const Icon(Icons.link_rounded, size: 19),
                    label: Text(state.linking
                        ? 'Linking the cases…'
                        : linked
                            ? 'Re-run linking'
                            : 'Link the cases'),
                  ),
                  if (linked) ...[
                    TextButton.icon(
                      onPressed: () => state.goTab(2),
                      icon: const Icon(Icons.description_outlined, size: 17),
                      label: const Text('Open case file'),
                    ),
                    TextButton.icon(
                      onPressed: () => state.goTab(1),
                      icon: const Icon(Icons.hub_rounded, size: 17),
                      label: const Text('See networks'),
                    ),
                  ],
                ],
              ),
            ],
          );

          if (!wide) return left;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: left),
              const SizedBox(width: 28),
              SizedBox(width: 250, child: _visual(linked, nets)),
            ],
          );
        },
      ),
    );
  }

  Widget _visual(bool linked, List<Map<String, dynamic>> nets) {
    if (!linked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: List.generate(
              50,
              (_) => Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.slate.withValues(alpha: 0.7),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text('50 dots, one per complaint',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < nets.length; i++) ...[
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: kNetworkColors[i % kNetworkColors.length],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Network ${String.fromCharCode(65 + i)}',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              ),
              Text('${nets[i]['size']}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(width: 4),
              const Text('complaints',
                  style: TextStyle(fontSize: 10.5, color: AppColors.faint)),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Divider(color: AppColors.border.withValues(alpha: 0.7), height: 16),
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.slate),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('Unlinked', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
            Text('${summary['unlinked']}',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.muted.withValues(alpha: 0.9))),
          ],
        ),
      ],
    );
  }
}

class _Stats extends StatelessWidget {
  final Map<String, dynamic> summary;
  final bool linked;
  const _Stats({required this.summary, required this.linked});

  @override
  Widget build(BuildContext context) {
    final items = <({IconData icon, Color color, String value, String label, String caption})>[
      (
        icon: Icons.inventory_2_outlined,
        color: AppColors.cyan,
        value: '${summary['complaints'] ?? 0}',
        label: 'Complaints',
        caption: 'Each victim filed alone',
      ),
      (
        icon: Icons.hub_rounded,
        color: AppColors.amber,
        value: '${summary['networks'] ?? 0}',
        label: 'Networks',
        caption: linked ? 'Joined by shared identifiers' : 'Run the link step',
      ),
      (
        icon: Icons.link_rounded,
        color: AppColors.green,
        value: '${summary['linked'] ?? 0}',
        label: 'In a network',
        caption: linked ? 'Share a strong identifier' : 'Nothing joined yet',
      ),
      (
        icon: Icons.scatter_plot_rounded,
        color: AppColors.slate,
        value: '${summary['unlinked'] ?? 0}',
        label: 'Unlinked',
        caption: linked ? 'Stay separate for now' : 'All complaints separate',
      ),
      (
        icon: Icons.timeline_rounded,
        color: AppColors.violet,
        value: '${summary['leads'] ?? 0}',
        label: 'Dashed leads',
        caption: linked ? 'Flagged, not merged' : 'Appear after linking',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final w = constraints.maxWidth;
        final cols = w >= 1060 ? 5 : w >= 640 ? 3 : 2;
        final cardW = (w - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final it in items)
              SizedBox(
                width: cardW,
                child: Panel(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.bg,
                          border: Border.all(color: AppColors.borderLight),
                        ),
                        child: Icon(it.icon, size: 19, color: AppColors.text),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(it.value,
                                style: display(size: 32, height: 1, weight: FontWeight.w700, spacing: -0.5)),
                            const SizedBox(height: 5),
                            Text(it.label.toUpperCase(),
                                style: mono(
                                    size: 9.6, weight: FontWeight.w700, color: AppColors.text)),
                            const SizedBox(height: 3),
                            Text(it.caption,
                                style: mono(size: 9.2, color: AppColors.faint),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DotsPanel extends StatelessWidget {
  final AppState state;
  final List<Map<String, dynamic>> complaints;
  final List<Map<String, dynamic>> nets;
  final bool linked;
  final Set<String> leadComplaintIds;
  final Map<String, String> netLabels;

  const _DotsPanel({
    required this.state,
    required this.complaints,
    required this.nets,
    required this.linked,
    required this.leadComplaintIds,
    required this.netLabels,
  });

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            'Complaints map',
            subtitle: linked
                ? 'Colored dots are complaints joined into one network. Grey dots stay separate. A dashed ring means a dashed lead is flagged for human review.'
                : 'Every complaint starts as its own dot. Press "Link the cases" to find shared identifiers and draw the networks.',
            trailing: Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                for (var i = 0; i < nets.length; i++)
                  _legend(kNetworkColors[i % kNetworkColors.length], netLabels[nets[i]['id']] ?? ''),
                _legend(AppColors.slate, 'Unlinked'),
                _legendRing('Dashed lead'),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 4,
            runSpacing: 10,
            children: [
              for (var i = 0; i < complaints.length; i++)
                _ComplaintDot(
                  complaint: complaints[i],
                  index: i,
                  linked: linked,
                  animKey: state.linkAnim,
                  dashed: linked &&
                      complaints[i]['networkId'] == null &&
                      leadComplaintIds.contains(complaints[i]['id']),
                  netLabel: netLabels[complaints[i]['networkId']],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
      ],
    );
  }

  Widget _legendRing(String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 13,
          height: 13,
          child: CustomPaint(painter: _DashedRingPainter(color: AppColors.amber, radius: 5.5)),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
      ],
    );
  }
}

class _ComplaintDot extends StatelessWidget {
  final Map<String, dynamic> complaint;
  final int index;
  final bool linked;
  final int animKey;
  final bool dashed;
  final String? netLabel;

  const _ComplaintDot({
    required this.complaint,
    required this.index,
    required this.linked,
    required this.animKey,
    required this.dashed,
    required this.netLabel,
  });

  @override
  Widget build(BuildContext context) {
    final id = complaint['id'] as String;
    final networkId = complaint['networkId'] as String?;
    // The label carries the network letter, so the dot picks its colour from it.
    final color = _colorFor(networkId, linked);
    final tooltip =
        '$id · ${complaint['victim']}\n${complaint['district']}, ${complaint['state']}\nLoss ${fmtInr((complaint['amountLost'] as num?) ?? 0)} · ${linked ? (netLabel ?? 'Unlinked') : 'Not linked yet'}'
        '${dashed ? '\nDashed lead only — not merged' : ''}';

    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 62,
        child: TweenAnimationBuilder<double>(
          key: ValueKey('dot-$animKey-$id'),
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: 320 + (index % 14) * 28),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) {
            return Transform.scale(scale: 0.72 + 0.28 * t, child: child);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 34,
                height: 34,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: linked && networkId != null ? 26 : 20,
                      height: linked && networkId != null ? 26 : 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: linked ? color.withValues(alpha: networkId != null ? 0.95 : 0.45) : AppColors.slate.withValues(alpha: 0.55),
                      ),
                    ),
                    if (dashed)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _DashedRingPainter(color: AppColors.amber, radius: 15),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                id,
                style: mono(
                  size: 10.5,
                  color: linked && networkId != null ? AppColors.text : AppColors.faint,
                  weight: linked && networkId != null ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _colorFor(String? networkId, bool linked) {
    if (!linked || networkId == null) return AppColors.slate;
    final fallback = networkColor(networkId, {'networks': []});
    // index derived from the id suffix is not reliable; the label carries the letter.
    final label = netLabel ?? '';
    if (label.startsWith('Network ')) {
      final letter = label.substring(8);
      if (letter.isNotEmpty) {
        final i = letter.codeUnitAt(0) - 65;
        if (i >= 0 && i < kNetworkColors.length) return kNetworkColors[i];
      }
    }
    return fallback;
  }
}

class _DashedRingPainter extends CustomPainter {
  final Color color;
  final double radius;
  _DashedRingPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final center = Offset(size.width / 2, size.height / 2);
    const segments = 12;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < segments; i++) {
      final start = (i * 2 * math.pi / segments);
      canvas.drawArc(rect, start, (2 * math.pi / segments) * 0.58, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRingPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _GuardsPanel extends StatelessWidget {
  final Map<String, dynamic> summary;
  final Map<String, dynamic> guards;

  const _GuardsPanel({required this.summary, required this.guards});

  @override
  Widget build(BuildContext context) {
    final helpline = listMaps(guards['helplineExamples']);
    final own = listMaps(guards['victimOwnExamples']);
    final official = listMaps(guards['officialExamples']);
    String examples(List<Map<String, dynamic>> rows, String key) {
      final seen = <String>[];
      for (final r in rows) {
        final v = '${r[key] ?? ''}';
        if (v.isNotEmpty && !seen.contains(v)) seen.add(v);
      }
      return seen.take(3).join(', ');
    }

    final tiles = <({IconData icon, Color color, String count, String title, String detail})>[
      (
        icon: Icons.support_agent_rounded,
        color: AppColors.amber,
        count: '${summary['ignoredHelpline'] ?? 0}',
        title: 'Helpline mentions ignored',
        detail: 'e.g. ${examples(helpline, 'value')}. A refund "helpline" shared by ${summary['ignoredHelpline'] ?? 0} complaints across all 3 networks would have merged them into one false network.',
      ),
      (
        icon: Icons.person_outline_rounded,
        color: AppColors.cyan,
        count: '${summary['ignoredVictimOwn'] ?? 0}',
        title: "Victims' own numbers ignored",
        detail: 'e.g. ${examples(own, 'value')}. Two complaints write the same victim number; it is not a link between them.',
      ),
      (
        icon: Icons.account_balance_outlined,
        color: AppColors.green,
        count: '${summary['ignoredOfficial'] ?? 0}',
        title: 'Official portals ignored',
        detail: 'e.g. ${examples(official, 'value')}. Many complaints mention the reporting portal; that is not a shared fraud identifier.',
      ),
    ];

    return Panel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle(
            'False-link protection',
            subtitle: 'Some shared numbers look like links but are innocent. These mentions were ignored, so they did not merge cases.',
          ),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, constraints) {
            const gap = 12.0;
            final w = constraints.maxWidth;
            final cols = w >= 900 ? 3 : w >= 560 ? 2 : 1;
            final tileW = (w - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final t in tiles)
                  SizedBox(
                    width: tileW,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.panelHi,
                        borderRadius: BorderRadius.zero,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(t.icon, size: 17, color: t.color),
                              const SizedBox(width: 8),
                              Text(t.count,
                                  style: TextStyle(
                                      fontSize: 22, fontWeight: FontWeight.w800, color: t.color)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(t.title,
                                    style: const TextStyle(
                                        fontSize: 12.5, fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(t.detail,
                              style: const TextStyle(
                                  fontSize: 11.8, color: AppColors.muted, height: 1.45)),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _StepsPanel extends StatelessWidget {
  final List<Map<String, dynamic>> steps;
  const _StepsPanel({required this.steps});

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle(
            'Orchestrator loop',
            subtitle: 'Observe, extract, link, weave, verify, flag, then it stops at the human gate. The agent has no send or approve tool.',
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (steps[i]['key'] == 'human' ? AppColors.amber : AppColors.green)
                          .withValues(alpha: 0.15),
                    ),
                    child: Icon(
                      steps[i]['key'] == 'human'
                          ? Icons.pan_tool_alt_outlined
                          : Icons.check_rounded,
                      size: 13,
                      color: steps[i]['key'] == 'human' ? AppColors.amber : AppColors.green,
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 78,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text('${steps[i]['title']}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text('${steps[i]['detail']}',
                          style: const TextStyle(
                              fontSize: 12.6, color: AppColors.muted, height: 1.45)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('${steps[i]['ms']} ms',
                        style: mono(size: 11, color: AppColors.faint)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SdgPanel extends StatelessWidget {
  const _SdgPanel();

  static const _targets = [
    (
      target: '16.3',
      color: AppColors.cyan,
      title: 'Rule of law and equal access to justice',
      how: "A small victim's complaint counts as part of a larger case.",
      measure: 'Share of complaints joined to a case',
    ),
    (
      target: '16.4',
      color: AppColors.amber,
      title: 'Reduce illicit flows, recover stolen assets, combat organised crime',
      how: 'Traces money to further accounts and ranks them for review.',
      measure: 'Value held; time from complaint to freeze request',
    ),
    (
      target: '16.6',
      color: AppColors.green,
      title: 'Effective, accountable and transparent institutions',
      how: 'Cited claims, named approvals and a custody log.',
      measure: 'Officer hours per case file; claims rejected',
    ),
    (
      target: '16.a',
      color: AppColors.violet,
      title: 'Stronger national institutions against crime',
      how: 'Gives investigators a shared view across districts.',
      measure: 'Cross-district networks found',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle(
            'SDG 16 impact',
            subtitle: 'Peace, justice and strong institutions. The last line of each card says what a pilot should measure. Impact is not yet measured.',
          ),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, constraints) {
            const gap = 12.0;
            final w = constraints.maxWidth;
            final cols = w >= 1040 ? 4 : w >= 620 ? 2 : 1;
            final tileW = (w - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final t in _targets)
                  SizedBox(
                    width: tileW,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.panelHi,
                        borderRadius: BorderRadius.zero,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Pill(text: 'SDG ${t.target}', color: t.color, fontSize: 10.5),
                          const SizedBox(height: 10),
                          Text(t.title,
                              style: const TextStyle(
                                  fontSize: 13.2, fontWeight: FontWeight.w700, height: 1.35)),
                          const SizedBox(height: 6),
                          Text(t.how,
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.muted, height: 1.45)),
                          const SizedBox(height: 10),
                          Container(height: 1, color: AppColors.border),
                          const SizedBox(height: 8),
                          Text('Measure: ${t.measure}',
                              style: const TextStyle(
                                  fontSize: 11.2, color: AppColors.faint, height: 1.4)),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _LimitsPanel extends StatelessWidget {
  const _LimitsPanel();

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.info_outline_rounded, size: 18, color: AppColors.amber),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Limits and safeguards · Synthetic data is clean: the 3-network result shows the pipeline works, not its accuracy on real complaints. '
              'A shared identifier is a lead, not proof of guilt; mule account holders may themselves be victims. '
              'The export lists file hashes to help prepare a certificate. It is not a certificate: under section 63(4) of the Bharatiya Sakshya Adhiniyam, a certificate needs a hash and an expert certification. '
              'No login, roles or encryption in this local build: run it locally and never load real victim data. '
              'Complements the I4C Suspect Registry and Samanvaya platform; it does not replace them.',
              style: TextStyle(fontSize: 12.2, color: AppColors.muted, height: 1.55),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'pages/case_page.dart';
import 'pages/custody_page.dart';
import 'pages/leads_page.dart';
import 'pages/networks_page.dart';
import 'pages/overview_page.dart';
import 'theme.dart';
import 'ui.dart';

void main() {
  preloadFonts();
  runApp(const CaseLinkApp());
}

class CaseLinkApp extends StatefulWidget {
  const CaseLinkApp({super.key});

  @override
  State<CaseLinkApp> createState() => _CaseLinkAppState();
}

class _CaseLinkAppState extends State<CaseLinkApp> {
  final AppState state = AppState();

  @override
  void initState() {
    super.initState();
    state.init();
  }

  @override
  void dispose() {
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Case Link',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: ListenableBuilder(
        listenable: state,
        builder: (context, _) => _Shell(state: state),
      ),
    );
  }
}

class _Shell extends StatelessWidget {
  final AppState state;
  const _Shell({required this.state});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _HairlineField()))),
          SafeArea(
            child: Column(
              children: [
                _TopBar(state: state),
                _TabRow(state: state),
                const Divider(height: 1, thickness: 1, color: AppColors.border),
                const SizedBox(height: 4),
                Expanded(child: _page()),
                _Footer(transport: state.transport),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _page() {
    if (state.loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.text),
            ),
            const SizedBox(height: 16),
            Text('Loading case files…',
                style: mono(size: 11.5, color: AppColors.muted)),
          ],
        ),
      );
    }
    if (state.snapshot == null) {
      return Center(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Cannot reach the investigation data',
          body: '${state.loadError ?? 'Unknown error.'}\nStart the backend with: dart run server/bin/server.dart, then reload.',
          action: FilledButton.icon(
            onPressed: () => state.init(),
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('Try again'),
          ),
        ),
      );
    }
    switch (state.tab) {
      case 1:
        return NetworksPage(state: state);
      case 2:
        return CasePage(state: state);
      case 3:
        return LeadsPage(state: state);
      case 4:
        return CustodyPage(state: state);
      case 0:
      default:
        return OverviewPage(state: state);
    }
  }
}

class _TopBar extends StatelessWidget {
  final AppState state;
  const _TopBar({required this.state});

  @override
  Widget build(BuildContext context) {
    final online = state.transport == 'backend';
    final logo = Container(
      width: 44,
      height: 44,
      color: AppColors.text,
      alignment: Alignment.center,
      child: Text('CL', style: display(size: 21, color: AppColors.bg, weight: FontWeight.w700, spacing: 0)),
    );
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Case Link', style: display(size: 27, weight: FontWeight.w700, height: 1)),
        const SizedBox(height: 4),
        const Text(
          'Link complaints by shared identifiers. One case file where every finding points to a source line.',
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    final statusPill = Tooltip(
      message: online
          ? 'Connected to the Dart backend at ${state.api.baseUrl}. Links, claims, the custody log and exports are served by the backend.'
          : 'The backend did not answer. The same Dart rules run inside the browser (offline mode).',
      child: Pill(
        text: online ? 'BACKEND LIVE' : 'OFFLINE RULES',
        color: AppColors.text,
        filled: online,
        icon: Icons.circle,
        fontSize: 10,
      ),
    );
    final syntheticPill = Tooltip(
      message: 'All 50 complaints and ledger rows are synthetic. Never load real victim data in this local build.',
      child: const Pill(
        text: 'SYNTHETIC DATA',
        color: AppColors.text,
        filled: false,
        icon: Icons.science_outlined,
        fontSize: 10,
      ),
    );
    final resetButton = OutlinedButton.icon(
      onPressed: state.linking ? null : () => state.reset(),
      icon: const Icon(Icons.restart_alt_rounded, size: 15),
      label: const Text('RESET'),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 900;
        if (narrow) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    logo,
                    const SizedBox(width: 12),
                    Expanded(child: title),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [statusPill, syntheticPill, resetButton],
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
          child: Row(
            children: [
              logo,
              const SizedBox(width: 14),
              Expanded(child: title),
              const SizedBox(width: 12),
              statusPill,
              const SizedBox(width: 8),
              syntheticPill,
              const SizedBox(width: 8),
              resetButton,
            ],
          ),
        );
      },
    );
  }
}

class _TabRow extends StatelessWidget {
  final AppState state;
  const _TabRow({required this.state});

  @override
  Widget build(BuildContext context) {
    final leads = state.linked ? (state.summary['leads'] as int? ?? 0) : 0;
    final icons = <IconData>[
      Icons.grid_view_rounded,
      Icons.hub_rounded,
      Icons.description_outlined,
      Icons.link_off_rounded,
      Icons.verified_user_outlined,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < AppState.tabLabels.length; i++)
              _tabButton(i, AppState.tabLabels[i], icons[i], badge: i == 3 && leads > 0 ? leads : null),
          ],
        ),
      ),
    );
  }

  Widget _tabButton(int index, String label, IconData icon, {int? badge}) {
    final selected = state.tab == index;
    final fg = selected ? AppColors.bg : AppColors.text;
    return InkWell(
      onTap: () => state.goTab(index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.text : Colors.transparent,
          border: Border.all(color: selected ? AppColors.text : AppColors.borderLight),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: selected ? fg : AppColors.muted),
            const SizedBox(width: 8),
            Text(
              label.toUpperCase(),
              style: mono(
                size: 10.8,
                color: selected ? fg : AppColors.muted,
                weight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                color: selected ? AppColors.bg : AppColors.text,
                child: Text('$badge',
                    style: mono(
                        size: 9.5,
                        color: selected ? AppColors.text : AppColors.bg,
                        weight: FontWeight.w700)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  final String transport;
  const _Footer({required this.transport});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.borderLight)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 10),
      child: Row(
        children: [
          const Icon(Icons.lock_outline_rounded, size: 12, color: AppColors.faint),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Local demo · synthetic data only · no login, roles or encryption · complements I4C Suspect Registry and Samanvaya, not a replacement · a shared identifier is a lead, not proof of guilt',
              style: mono(size: 10, color: AppColors.faint),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'TRANSPORT: ${transport == 'backend' ? 'DART BACKEND' : 'IN-BROWSER RULES'}',
            style: mono(size: 9.5, color: AppColors.faint),
          ),
        ],
      ),
    );
  }
}

/// Hairline field: a near-invisible paper texture of horizontal rules.
class _HairlineField extends CustomPainter {
  const _HairlineField();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.text.withValues(alpha: 0.018)
      ..strokeWidth = 1;
    for (var y = 0.0; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

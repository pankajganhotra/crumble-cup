import 'package:material_ui/material_ui.dart';

import 'catalog.dart';
import 'main.dart';
import 'streak.dart';
import 'theme.dart';

/// Home-screen streak: days in a row, the last 7 days, the longest. No guilt text at 0.
class StreakStrip extends StatelessWidget {
  const StreakStrip(this.streak, {super.key, this.now});
  final Streak streak;
  final DateTime? now;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme, at = now ?? DateTime.now(), s = streak.state, n = s.shownCurrent(at), week = s.lastSeven(at);
    final head = n == 0 ? 'Finish a run to start a streak' : (n == 1 ? '1 day streak' : '$n day streak');
    return Semantics(
      label: '$head. ${s.longest > 0 ? 'Longest ${s.longest} days.' : ''}',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(head, style: t.titleMedium!.copyWith(color: n == 0 ? milkDim : gilt, shadows: textShade)),
          const SizedBox(height: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 7; i++)
                Container(
                  width: 24,
                  height: 24,
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: week[i] ? gilt : const Color(0x660D1A14),
                    border: Border.all(color: week[i] ? gilt : milkDim, width: 2),
                  ),
                  child: week[i] ? const Icon(Icons.check_rounded, size: 17, color: green) : null,
                ),
            ],
          ),
          if (s.longest > 0) ...[
            const SizedBox(height: 8),
            Text('Longest ${s.longest} ${s.longest == 1 ? 'day' : 'days'}', style: t.bodyMedium!.copyWith(color: milk, shadows: textShade)),
          ],
        ],
      ),
    );
  }
}

Future<void> showPremiumSheet(BuildContext context, Services app) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: green,
  showDragHandle: true,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
  builder: (_) => PremiumSheet(app),
);

/// One purchase, price straight from Google Play, and an honest list of what it does and does not do.
class PremiumSheet extends StatefulWidget {
  const PremiumSheet(this.app, {super.key});
  final Services app;
  @override
  State<PremiumSheet> createState() => _PremiumSheetState();
}

class _PremiumSheetState extends State<PremiumSheet> {
  Services get app => widget.app;
  @override
  void initState() {
    super.initState();
    app.shop.clearMessage();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.save, app.shop]),
    builder: (context, _) {
      final t = Theme.of(context).textTheme, on = app.save.adsRemoved, price = app.shop.prices[removeAds], waiting = app.shop.pending.contains(removeAds);
      Widget line(IconData i, String s) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(i, color: gilt, size: 24),
            const SizedBox(width: 14),
            Expanded(child: Text(s, style: t.bodyLarge)),
          ],
        ),
      );
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(on ? 'Premium is on' : 'Premium', style: t.headlineMedium),
              const SizedBox(height: 6),
              Text(on ? 'Thank you. This is yours on every phone with your Google account.' : 'Pay once. Yours for good.', style: t.bodyMedium!.copyWith(color: milkDim)),
              const SizedBox(height: 14),
              line(Icons.check_rounded, 'No ads between runs, ever.'),
              line(Icons.check_rounded, 'One payment, no subscription.'),
              line(Icons.info_outline_rounded, 'Ads you choose to watch for coins or an extra life stay, and are still your choice.'),
              line(Icons.info_outline_rounded, 'Cups, sweets and rooms are sold separately. Premium does not unlock them.'),
              const SizedBox(height: 16),
              if (!on)
                GlazeButton(
                  waiting
                      ? 'Waiting for payment'
                      : price == null
                      ? 'Not available right now'
                      : 'Get Premium for $price',
                  onTap: waiting || price == null || app.shop.busy != null ? null : () => app.shop.buy(removeAds),
                ),
              const SizedBox(height: 6),
              PlainButton('Restore purchase', onTap: () => app.shop.restore()),
              if (app.shop.message case final m?) Semantics(liveRegion: true, child: Text(m, style: t.bodyMedium!.copyWith(color: gilt))),
            ],
          ),
        ),
      );
    },
  );
}

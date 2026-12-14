import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'pro_gate.dart';

/// Same list as src/lib/pro-plan.ts.
const proFeatures = [
  ('🧭', 'Coach and life score', 'A weekly plan, one score for your week, and how mood, sleep, money and habits move together'),
  ('✨', 'AI help everywhere', 'Unlimited quick log and voice (free has $freeAiPerDay a day), food photo estimates, and a written weekly review'),
  ('📷', 'Barcode scanner', 'Scan a packet and its calories and macros fill in'),
  ('🧊', 'Streak protection', '5 freezes a month per habit, and a missed day saved for you automatically'),
  ('💡', 'Patterns and experiments', 'What really moves your mood, sleep and spending, and tests to prove it'),
  ('🗓️', 'Monthly report and full Year Wrapped', 'Your month, and every card of your year without the SelfStacker mark'),
  ('📈', 'One-year charts', 'A whole year of mood, sleep, steps and spending (free goes back $freeChartDays days)'),
  ('📊', 'Up to 20 trackers', 'The free plan has $freeTrackers'),
  ('🏡', 'Family', 'Start a household with shared lists; people you invite join free'),
  ('⌚', 'Connected apps', 'Strava and Fitbit, synced automatically'),
];

/// Whether this build can sell Pro through Google Play.
bool get playBilling => !kIsWeb && defaultTargetPlatform == TargetPlatform.android && !Config.demo;

/// Pro: what it includes, your status, and buying it through Google Play.
/// The purchase is checked on the server (/api/play/verify), which records
/// Pro on the account, so it works on the website too.
class ProScreen extends StatefulWidget {
  const ProScreen({super.key});

  @override
  State<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends State<ProScreen> {
  Map<String, dynamic>? _sub;
  bool _loading = true;
  bool _busy = false;
  String? _storeProblem;
  List<GooglePlayProductDetails> _plans = [];
  StreamSubscription<List<PurchaseDetails>>? _purchases;

  bool get _pro {
    final until = _sub?['pro_until'] as String?;
    return until != null && DateTime.parse(until).isAfter(DateTime.now());
  }

  @override
  void initState() {
    super.initState();
    if (playBilling) _purchases = InAppPurchase.instance.purchaseStream.listen(_onPurchases, onError: (_) {});
    _load();
  }

  @override
  void dispose() {
    _purchases?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Rows.instance.list('subscriptions');
      _sub = r.isEmpty ? null : r.first;
    } catch (_) {
      _sub = null;
    }
    if (playBilling && !_pro) await _loadPlans();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadPlans() async {
    final iap = InAppPurchase.instance;
    if (!await iap.isAvailable()) {
      _storeProblem = "Google Play isn't available on this phone.";
      return;
    }
    final res = await iap.queryProductDetails({Config.playProduct});
    final offers = res.productDetails.whereType<GooglePlayProductDetails>().toList();
    if (offers.isEmpty) {
      _storeProblem = "Pro isn't on sale in the app yet.";
      return;
    }
    // One offer per base plan: a trial offer when Play says you're eligible, else the base plan.
    final byPlan = <String, GooglePlayProductDetails>{};
    for (final o in offers) {
      final d = o.productDetails.subscriptionOfferDetails![o.subscriptionIndex!];
      final have = byPlan[d.basePlanId];
      if (have == null || (d.offerId != null && _offer(have).offerId == null)) byPlan[d.basePlanId] = o;
    }
    _plans = byPlan.values.toList()..sort((a, b) => _yearly(a) ? 1 : (_yearly(b) ? -1 : 0));
  }

  SubscriptionOfferDetailsWrapper _offer(GooglePlayProductDetails p) => p.productDetails.subscriptionOfferDetails![p.subscriptionIndex!];
  bool _yearly(GooglePlayProductDetails p) => _offer(p).pricingPhases.last.billingPeriod == 'P1Y';

  Future<void> _buy(GooglePlayProductDetails plan) async {
    setState(() => _busy = true);
    try {
      await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: GooglePlayPurchaseParam(productDetails: plan, offerToken: plan.offerToken, applicationUserName: Rows.instance.uid),
      );
    } catch (e) {
      if (mounted) toast(context, "Couldn't start the purchase. Try again.");
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (p.status == PurchaseStatus.pending) continue;
      if (p.status == PurchaseStatus.error || p.status == PurchaseStatus.canceled) {
        if (mounted) setState(() => _busy = false);
        if (p.status == PurchaseStatus.error && mounted) toast(context, 'The purchase didn’t go through.');
        continue;
      }
      // purchased or restored: the server checks it with Google and records Pro.
      final ok = await _verify(p.verificationData.serverVerificationData);
      if (ok && p.pendingCompletePurchase) await InAppPurchase.instance.completePurchase(p);
    }
    if (mounted) {
      setState(() => _busy = false);
      await _load();
    }
  }

  Future<bool> _verify(String token) async {
    try {
      final jwt = Supabase.instance.client.auth.currentSession?.accessToken;
      final res = await http.post(
        Uri.parse('${Config.siteUrl}/api/play/verify'),
        headers: {'content-type': 'application/json', if (jwt != null) 'authorization': 'Bearer $jwt'},
        body: jsonEncode({'purchaseToken': token}),
      );
      if (res.statusCode == 200) {
        if (mounted) toast(context, 'Welcome to Pro 🎉');
        return true;
      }
      final msg = (jsonDecode(res.body) as Map?)?['error'] as String?;
      if (mounted) toast(context, msg ?? 'Couldn’t confirm the purchase. Tap Restore in a minute.');
    } catch (_) {
      if (mounted) toast(context, 'Couldn’t confirm the purchase. Check your connection and tap Restore.');
    }
    return false;
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    await InAppPurchase.instance.restorePurchases(applicationUserName: Rows.instance.uid);
    Future.delayed(const Duration(seconds: 6), () => mounted ? setState(() => _busy = false) : null);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AreaPage(
      title: 'SelfStacker Pro',
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 48), children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(colors: [Color(0xFF3B5BDB), Color(0xFF7048E8), Color(0xFFAE3EC9)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  boxShadow: [BoxShadow(color: p.accent2.withValues(alpha: 0.3), blurRadius: 28, offset: const Offset(0, 12))],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('✦ Pro', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, letterSpacing: 1)),
                  const SizedBox(height: 6),
                  Text(
                    _pro ? 'You have Pro' : 'Get more from what you log',
                    style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.15),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _pro ? _statusLine() : 'No ads, ever. Everything you use today stays free.',
                    style: const TextStyle(color: Colors.white),
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              if (!_pro) ..._buySection(p),
              if (_pro && _sub?['provider'] == 'play')
                OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse('https://play.google.com/store/account/subscriptions?sku=${Config.playProduct}&package=com.selfstacker.app'), mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.manage_accounts_outlined),
                  label: const Text('Manage in Google Play'),
                ),
              const SizedBox(height: 14),
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const CardTitle('What Pro adds'),
                  for (final (emoji, title, body) in proFeatures)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(emoji, style: const TextStyle(fontSize: 20)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(title, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                            Text(body, style: TextStyle(color: p.muted, fontSize: 13)),
                          ]),
                        ),
                      ]),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              Text('Pro belongs to your account, so it works on the website and every phone you sign in on.', textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
    );
  }

  String _statusLine() {
    final until = longDate(isoDate(DateTime.parse(_sub!['pro_until'] as String).toLocal()));
    return switch (_sub?['provider']) {
      'trial' => 'Free trial until $until.',
      _ when _sub?['cancel_at_period_end'] == true => 'Until $until. It won’t renew.',
      _ => 'Renews on $until. Thank you for supporting SelfStacker.',
    };
  }

  List<Widget> _buySection(Palette p) {
    if (!playBilling) {
      return [
        GlassCard(
          child: Text(
            Config.demo ? 'In the Play Store app, you can subscribe here with Google Play.' : 'Pro can be bought in the Android app.',
            style: TextStyle(color: p.muted),
          ),
        ),
      ];
    }
    if (_storeProblem != null) return [GlassCard(child: Text(_storeProblem!, style: TextStyle(color: p.muted)))];
    return [
      for (final plan in _plans) ...[
        _PlanCard(
          yearly: _yearly(plan),
          price: _offer(plan).pricingPhases.last.formattedPrice,
          trial: _offer(plan).pricingPhases.first.priceAmountMicros == 0 ? _offer(plan).pricingPhases.first.billingPeriod : null,
          busy: _busy,
          onBuy: () => _buy(plan),
        ),
        const SizedBox(height: 10),
      ],
      Center(child: TextButton(onPressed: _busy ? null : _restore, child: const Text('Restore a purchase'))),
      Text(
        'Billed through Google Play. Cancel any time in Play Store → Subscriptions; Pro stays until the end of the paid period.',
        textAlign: TextAlign.center,
        style: TextStyle(color: p.muted, fontSize: 11),
      ),
    ];
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.yearly, required this.price, required this.trial, required this.busy, required this.onBuy});
  final bool yearly;
  final String price;
  final String? trial; // ISO period of a free trial, e.g. P7D
  final bool busy;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final days = trial == null ? null : int.tryParse(RegExp(r'P(\d+)D').firstMatch(trial!)?.group(1) ?? '');
    return GlassCard(
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(yearly ? 'Yearly' : 'Monthly', style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 16)),
              if (yearly) ...[const SizedBox(width: 8), Pill('Best value', color: p.good)],
            ]),
            Text('$price / ${yearly ? 'year' : 'month'}', style: TextStyle(color: p.muted)),
            if (days != null) Text('$days days free, then $price', style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ),
        FilledButton(onPressed: busy ? null : onBuy, child: Text(days != null ? 'Try free' : 'Subscribe')),
      ]),
    );
  }
}

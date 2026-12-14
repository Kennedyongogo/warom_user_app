import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/warom_api.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/person_widgets.dart';

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  late Future<_WalletBundle> _future;
  bool _buying = false;
  String? _pendingReference;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_WalletBundle> _load() async {
    final wallet = await WaromApi.instance.wallet();
    final catalogue = await WaromApi.instance.catalogue();
    final history = await WaromApi.instance.walletHistory();
    return _WalletBundle(wallet: wallet, catalogue: catalogue, history: history);
  }

  void _reload() => setState(() => _future = _load());

  List _packages(Map<String, dynamic> catalogue) {
    if (catalogue['coinPackages'] is List) return catalogue['coinPackages'] as List;
    if (catalogue['coin_packages'] is List) return catalogue['coin_packages'] as List;
    if (catalogue['packages'] is List) return catalogue['packages'] as List;
    return const [];
  }

  Future<void> _buy(String packageId, {required bool paystackConfigured}) async {
    if (_buying) return;
    setState(() => _buying = true);
    try {
      final result = await WaromApi.instance.buyCoins(
        packageId,
        simulate: !paystackConfigured,
      );

      if (result['simulated'] == true) {
        if (mounted) {
          showSuccessSnack(context, 'Coins added to your wallet');
          _reload();
        }
        return;
      }

      final url = '${result['authorization_url'] ?? ''}';
      final reference = '${result['reference'] ?? ''}';
      if (url.isEmpty || reference.isEmpty) {
        throw Exception('Payment gateway did not return a checkout URL');
      }

      final uri = Uri.parse(url);
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) throw Exception('Could not open Paystack checkout');

      if (!mounted) return;
      setState(() => _pendingReference = reference);
      final confirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Complete payment'),
          content: const Text(
            'Finish paying in the browser, then tap “I’ve paid” so we can credit your coins.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: MtaaniColors.coralDeep),
              child: const Text("I've paid"),
            ),
          ],
        ),
      );

      if (confirmed == true) {
        await WaromApi.instance.verifyCoinPurchase(reference);
        if (mounted) {
          showSuccessSnack(context, 'Coins added to your wallet');
          setState(() => _pendingReference = null);
          _reload();
        }
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _buying = false);
    }
  }

  Future<void> _verifyPending() async {
    final ref = _pendingReference;
    if (ref == null || ref.isEmpty || _buying) return;
    setState(() => _buying = true);
    try {
      await WaromApi.instance.verifyCoinPurchase(ref);
      if (mounted) {
        showSuccessSnack(context, 'Coins added to your wallet');
        setState(() => _pendingReference = null);
        _reload();
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _buying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Wallet')),
      body: FutureBuilder<_WalletBundle>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingBody();
          if (snap.hasError) return ErrorBody(error: snap.error!, onRetry: _reload);
          final wallet = snap.data!.wallet;
          final catalogue = snap.data!.catalogue;
          final balance = (wallet['coin_balance'] as num?)?.toInt() ??
              (wallet['balance'] as num?)?.toInt() ??
              0;
          final packages = _packages(catalogue);
          final paystackConfigured = catalogue['paystack_configured'] == true;

          return RefreshIndicator(
            color: MtaaniColors.coralDeep,
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
              children: [
                SoftCard(
                  child: Column(
                    children: [
                      const Text('Coin balance', style: TextStyle(color: MtaaniColors.muted)),
                      const SizedBox(height: 8),
                      Text(
                        NumberFormat.decimalPattern().format(balance),
                        style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        paystackConfigured
                            ? 'Pay securely with Paystack'
                            : 'Dev mode: purchases are simulated until Paystack keys are set',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: MtaaniColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (_pendingReference != null) ...[
                  const SizedBox(height: 12),
                  SoftCard(
                    onTap: _verifyPending,
                    child: Row(
                      children: [
                        const Icon(Icons.sync_rounded, color: MtaaniColors.coralDeep),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Payment pending — tap to verify & credit coins',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (_buying)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                const SectionLabel('Buy coins'),
                if (packages.isEmpty)
                  const Text('No packages available.', style: TextStyle(color: MtaaniColors.muted))
                else
                  for (final raw in packages)
                    if (raw is Map)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SoftCard(
                          onTap: _buying
                              ? null
                              : () => _buy(
                                    '${raw['id']}',
                                    paystackConfigured: paystackConfigured,
                                  ),
                          child: Row(
                            children: [
                              const Icon(Icons.monetization_on_rounded, color: MtaaniColors.gold, size: 32),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${raw['coins'] ?? raw['amount'] ?? raw['name'] ?? 'Coins'} coins',
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                    ),
                                    Text(
                                      _priceLabel(raw),
                                      style: const TextStyle(color: MtaaniColors.muted),
                                    ),
                                  ],
                                ),
                              ),
                              if (_buying)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              else
                                const Icon(Icons.chevron_right_rounded, color: MtaaniColors.muted),
                            ],
                          ),
                        ),
                      ),
                const SizedBox(height: 10),
                const SectionLabel('History'),
                if (snap.data!.history.isEmpty)
                  const Text('No wallet activity yet.', style: TextStyle(color: MtaaniColors.muted))
                else
                  for (final raw in snap.data!.history)
                    if (raw is Map)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${raw['description'] ?? raw['type'] ?? 'Transaction'}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text('${raw['created_at'] ?? raw['posted_at'] ?? ''}'),
                        trailing: Text(
                          '${raw['amount_coins'] ?? raw['amount'] ?? 0}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _priceLabel(Map raw) {
    final label = raw['price_label'];
    if (label != null && '$label'.isNotEmpty) return '$label';
    final amount = raw['price_amount'] ?? raw['price'];
    final currency = raw['currency'] ?? 'KES';
    if (amount == null) return '';
    return '$currency $amount';
  }
}

class _WalletBundle {
  final Map<String, dynamic> wallet;
  final Map<String, dynamic> catalogue;
  final List<dynamic> history;

  const _WalletBundle({
    required this.wallet,
    required this.catalogue,
    required this.history,
  });
}

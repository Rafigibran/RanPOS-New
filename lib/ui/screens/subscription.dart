import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/money.dart';
import '../../core/plans.dart';
import '../../data/sakurupiah_service.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

class SubscriptionPage extends ConsumerStatefulWidget {
  const SubscriptionPage({super.key});
  @override
  ConsumerState<SubscriptionPage> createState() => _SubscriptionPageState();
}

class _SubscriptionPageState extends ConsumerState<SubscriptionPage> {
  bool _busy = false;

  Future<void> _upgrade(PlanId plan) async {
    if (plan == PlanId.free) return;
    setState(() => _busy = true);
    try {
      final result = await SakuRupiahService().createSubscription(plan);
      final url = result.paymentUrl;
      if (url != null && url.isNotEmpty) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(result.message)));
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${result.message} Referensi: ${result.reference ?? '-'}',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Paket dan Langganan')),
      body: FutureBuilder(
        future: Future.wait([
          pos.currentPlan(),
          pos.activeProductCount(),
          pos.salesThisMonth(),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final current = snap.data![0] as PlanId;
          final products = snap.data![1] as int;
          final sales = snap.data![2] as int;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              RanCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Paket aktif: ${planName(current)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    Text('Produk aktif: $products'),
                    Text('Transaksi bulan ini: $sales'),
                    const Text(
                      'Tidak ada iklan di aplikasi ini pada paket manapun.',
                      style: TextStyle(color: RanTheme.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              for (final plan in PlanId.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RanCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              planName(plan),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                              ),
                            ),
                            if (current == plan)
                              StatusChip(
                                label: 'Aktif',
                                color: RanTheme.green,
                                icon: Icons.check,
                              ),
                          ],
                        ),
                        Text(
                          planLimits[plan]!.priceMinor == 0
                              ? 'Rp0 / bulan'
                              : '${formatMoney(planLimits[plan]!.priceMinor, 'IDR', 'Rp')} / bulan',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${planLimits[plan]!.maxOutlets} outlet, ${planLimits[plan]!.maxAccounts} akun',
                        ),
                        Text(
                          planLimits[plan]!.maxProducts == null
                              ? 'Produk: tanpa batas praktis (${planLimits[plan]!.maxProducts})'
                              : 'Maksimal ${planLimits[plan]!.maxProducts} produk',
                        ),
                        Text(
                          planLimits[plan]!.maxTransactionsPerMonth == null
                              ? 'Transaksi: tanpa batas (fair use)'
                              : 'Maksimal ${planLimits[plan]!.maxTransactionsPerMonth} transaksi per bulan',
                        ),
                        Text(
                          'Cetak Bluetooth: ${planLimits[plan]!.bluetoothPrinting ? 'Ya' : 'Tidak'}',
                        ),
                        Text(
                          'Multi outlet: ${planLimits[plan]!.multiOutlet ? 'Ya' : 'Tidak'}',
                        ),
                        Text(
                          'Analitik lanjutan: ${planLimits[plan]!.advancedAnalytics ? 'Ya' : 'Tidak'}',
                        ),
                        const SizedBox(height: 10),
                        if (plan != PlanId.free && current != plan)
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _busy ? null : () => _upgrade(plan),
                              child: Text(
                                'Upgrade ke ${planName(plan)} via SakuRupiah',
                              ),
                            ),
                          ),
                        if (plan != PlanId.free)
                          const Text(
                            'Pembayaran diproses oleh Edge Function SakuRupiah di Supabase. Bila fungsi belum ter-deploy, tombol menampilkan langkah setup owner, bukan sukses palsu.',
                            style: TextStyle(
                              color: RanTheme.muted,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

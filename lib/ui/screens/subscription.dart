import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/money.dart';
import '../../core/permissions.dart';
import '../../core/plans.dart';
import 'manual_payment.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Subscription plans with visible usage counters and plan-limit
/// enforcement. Upgrade flow: choose a plan, pay manually with the
/// business QRIS code, type the amount paid, and upload a proof
/// photo. The owner verifies the payment in the web admin panel
/// and the plan activates only after approval. The pending card
/// keeps owner PIN activation as a fallback. No fake success is
/// ever shown: until activation, the old plan stays active.
class SubscriptionPage extends ConsumerStatefulWidget {
  const SubscriptionPage({super.key});
  @override
  ConsumerState<SubscriptionPage> createState() => _SubscriptionPageState();
}

class _SubscriptionPageState extends ConsumerState<SubscriptionPage> {
  Future<void> _upgrade(PlanId plan) async {
    if (plan == PlanId.free) return;
    final session = ref.read(currentSessionProvider);
    final submitted = await showManualPaymentSheet(
      context,
      plan: plan,
      submittedBy: session?.name ?? 'Pemilik',
    );
    if (submitted != true || !mounted) return;
    ref.read(refreshProvider.notifier).state++;
    showPlainMessage(
      context,
      'Bukti pembayaran terkirim. Pemilik akan memeriksa pembayaran ini di panel admin.',
    );
  }

  Future<void> _activatePending(PlanId plan) async {
    final session = ref.read(currentSessionProvider);
    if (session == null || !Permissions.canApproveDiscount(session.role)) {
      showPlainMessage(
        context,
        'Aktivasi paket hanya bisa dilakukan pemilik atau manager.',
      );
      return;
    }
    final approver = await askApproval(
      context,
      'Aktifkan paket ${planName(plan)}? Pastikan pembayaran sudah diterima sebelum menyetujui.',
    );
    if (approver == null || !mounted) return;
    await ref.read(posProvider).activatePlan(plan, approver);
    ref.read(refreshProvider.notifier).state++;
    if (mounted) {
      showPlainMessage(context, 'Paket ${planName(plan)} sudah aktif.');
    }
  }

  String _usageLine(String label, int used, int? max) =>
      max == null ? '$label: $used (tanpa batas)' : '$label: $used dari $max';

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    final session = ref.watch(currentSessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Paket dan Langganan')),
      body: FutureBuilder(
        future: pos.subscriptionUsage(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final usage = snap.data!;
          final current = usage['plan'] as PlanId;
          final limits = usage['limits'] as PlanLimits;
          final sub = usage['subscription'] as Map<String, dynamic>?;
          final pendingPlan = sub != null && sub['status'] == 'pending'
              ? planFromName(sub['plan'] as String?)
              : null;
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
                    const SizedBox(height: 6),
                    Text(
                      _usageLine(
                        'Produk aktif',
                        usage['products'] as int,
                        limits.maxProducts,
                      ),
                    ),
                    Text(
                      _usageLine(
                        'Transaksi bulan ini',
                        usage['salesThisMonth'] as int,
                        limits.maxTransactionsPerMonth,
                      ),
                    ),
                    Text(
                      _usageLine(
                        'Akun',
                        usage['accounts'] as int,
                        limits.maxAccounts,
                      ),
                    ),
                    Text(
                      _usageLine(
                        'Outlet',
                        usage['outlets'] as int,
                        limits.maxOutlets,
                      ),
                    ),
                    Text(
                      'Tidak ada iklan di aplikasi ini pada paket manapun.',
                      style: TextStyle(color: RanTheme.mutedOf(context)),
                    ),
                  ],
                ),
              ),
              if (pendingPlan != null) ...[
                const SizedBox(height: 12),
                RanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Pembayaran menunggu aktivasi',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Pembayaran manual menunggu verifikasi pemilik di panel admin. Paket lama tetap aktif sampai pemilik menyetujui pembayaran.',
                      ),
                      if (sub?['external_ref'] != null)
                        Text(
                          'Referensi: ${sub!['external_ref']}',
                          style: TextStyle(color: RanTheme.mutedOf(context)),
                        ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => _activatePending(pendingPlan),
                          child: const Text('Aktifkan paket (PIN pemilik)'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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
                              ? 'Produk: tanpa batas'
                              : 'Maksimal ${planLimits[plan]!.maxProducts} produk',
                        ),
                        Text(
                          planLimits[plan]!.maxTransactionsPerMonth == null
                              ? 'Transaksi: tanpa batas (pemakaian wajar)'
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
                              onPressed: () => _upgrade(plan),
                              child: Text('Pilih ${planName(plan)}'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (session == null || session.role == StaffRole.owner)
                TextButton(
                  onPressed: () async {
                    final ok = await confirmAction(
                      context,
                      title: 'Kembali ke paket gratis?',
                      message:
                          'Paket akan kembali ke FREE dengan batas 50 produk dan 100 transaksi per bulan. Fitur berbayar akan terkunci.',
                      confirmLabel: 'Ya, kembali',
                    );
                    if (!ok) return;
                    await pos.activatePlan(PlanId.free, session?.name ?? '');
                    ref.read(refreshProvider.notifier).state++;
                  },
                  child: const Text('Kembali ke paket gratis'),
                ),
            ],
          );
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/money.dart';
import '../../core/permissions.dart';
import '../../core/plans.dart';
import '../../data/sekalipay_service.dart';
import '../../data/supabase_config.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Subscription plans with visible usage counters and plan-limit
/// enforcement. Upgrade flow: choose a plan, create an invoice
/// through the payment gateway, record it as pending, and open the
/// gateway payment page in the browser. Payment is confirmed by
/// the gateway webhook or by checking the invoice status, and the
/// plan activates only after confirmation. The pending card keeps
/// a button to reopen the payment page and a button to check the
/// status. When the gateway is unavailable, choosing a plan
/// records it as pending right away so the owner can still
/// activate it with a PIN after receiving the payment outside the
/// app. No fake success is ever shown: until activation, the old
/// plan stays active.
class SubscriptionPage extends ConsumerStatefulWidget {
  const SubscriptionPage({super.key});
  @override
  ConsumerState<SubscriptionPage> createState() => _SubscriptionPageState();
}

class _SubscriptionPageState extends ConsumerState<SubscriptionPage> {
  bool _busy = false;

  Future<void> _upgrade(PlanId plan) async {
    if (plan == PlanId.free) return;
    final session = ref.read(currentSessionProvider);
    final business = await ref.read(businessProvider.future);
    if (!mounted) return;
    final name = session?.name ?? (business?['name'] as String? ?? 'Pelanggan');
    final email =
        session?.email ?? SupabaseConfig.client?.auth.currentUser?.email ?? '';
    final phone = (business?['phone'] as String? ?? '').trim();
    if (!email.contains('@')) {
      showPlainMessage(
        context,
        'Email akun belum tersedia. Masuk ulang, lalu coba lagi.',
      );
      return;
    }
    if (phone.isEmpty) {
      showPlainMessage(
        context,
        'Nomor HP usaha belum diisi. Isi di Pengaturan, lalu coba lagi.',
      );
      return;
    }
    setState(() => _busy = true);
    final service = SekaliPayService();
    try {
      final reference = service.newMerchantRefId(plan);
      final invoice = await service.createInvoice(
        plan: plan,
        merchantRefId: reference,
        customerName: name,
        customerEmail: email,
        customerPhone: phone,
      );
      try {
        await ref.read(posProvider).recordPendingSubscription(plan, reference);
      } catch (_) {
        if (mounted) {
          showPlainMessage(
            context,
            'Pembayaran tidak bisa dicatat. Periksa koneksi internet, lalu coba lagi.',
          );
        }
        return;
      }
      if (!mounted) return;
      ref.read(refreshProvider.notifier).state++;
      // Payment happens on the gateway website, not inside the
      // app: open its payment page in the browser. The pending
      // card below keeps the invoice reachable and checkable when
      // the user comes back.
      var opened = false;
      try {
        opened = await launchUrl(
          Uri.parse(invoice.paymentLink),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        opened = false;
      }
      if (!mounted) return;
      if (opened) {
        showPlainMessage(
          context,
          'Halaman pembayaran dibuka di browser. Setelah membayar, kembali ke aplikasi dan tekan Periksa status pembayaran di halaman ini.',
        );
      } else {
        showPlainMessage(
          context,
          'Halaman pembayaran tidak bisa dibuka. Tekan Buka halaman bayar pada kartu tertunda di halaman ini.',
        );
      }
    } on SekaliPayUnavailable {
      // The invoice cannot be created, so record the plan as
      // pending instead of dead-ending. The owner receives the
      // payment outside the app and activates the plan with a PIN
      // from the pending card below. The old plan stays active
      // until then; nothing is shown as paid.
      try {
        await ref.read(posProvider).recordPendingSubscription(plan, null);
        ref.read(refreshProvider.notifier).state++;
        if (mounted) {
          showPlainMessage(
            context,
            'Layanan pembayaran belum tersedia. Paket ${planName(plan)} dicatat sebagai tertunda. Terima pembayaran di luar aplikasi, lalu minta pemilik mengaktifkan paket dengan PIN di halaman ini.',
          );
        }
      } catch (_) {
        if (mounted) {
          showPlainMessage(
            context,
            'Layanan pembayaran belum siap dan paket tidak bisa dicatat. Periksa koneksi internet, lalu coba lagi.',
          );
        }
      }
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkPendingPayment(String reference) async {
    setState(() => _busy = true);
    try {
      final result = await SekaliPayService().checkStatus(reference);
      ref.read(refreshProvider.notifier).state++;
      if (!mounted) return;
      if (result.paid) {
        showPlainMessage(context, 'Pembayaran diterima. Paket sudah aktif.');
      } else {
        showPlainMessage(
          context,
          'Pembayaran belum diterima. Bila sudah membayar, tunggu sebentar lalu periksa lagi.',
        );
      }
    } on SekaliPayUnavailable catch (e) {
      if (mounted) showPlainMessage(context, e.message);
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPendingPayment(String reference) async {
    setState(() => _busy = true);
    try {
      final result = await SekaliPayService().checkStatus(reference);
      if (!mounted) return;
      if (result.paid) {
        ref.read(refreshProvider.notifier).state++;
        showPlainMessage(context, 'Pembayaran diterima. Paket sudah aktif.');
        return;
      }
      final link = result.paymentLink;
      if (link == null || link.isEmpty) {
        showPlainMessage(
          context,
          'Halaman pembayaran tidak tersedia. Coba lagi nanti.',
        );
        return;
      }
      var opened = false;
      try {
        opened = await launchUrl(
          Uri.parse(link),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        opened = false;
      }
      if (!mounted) return;
      if (!opened) {
        showPlainMessage(
          context,
          'Halaman pembayaran tidak bisa dibuka. Coba lagi nanti.',
        );
      }
    } on SekaliPayUnavailable catch (e) {
      if (mounted) showPlainMessage(context, e.message);
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
                        'Paket ${planName(pendingPlan)} sudah diminta dan menunggu konfirmasi pembayaran. Paket lama tetap aktif sampai pemilik mengaktifkannya.',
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
                          onPressed: _busy
                              ? null
                              : () => _activatePending(pendingPlan),
                          child: const Text('Aktifkan paket (PIN pemilik)'),
                        ),
                      ),
                      if (sub?['external_ref'] != null &&
                          sub!['external_ref'] != 'owner-activated') ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _openPendingPayment(
                                    sub['external_ref'] as String,
                                  ),
                            child: const Text('Buka halaman bayar'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _checkPendingPayment(
                                    sub['external_ref'] as String,
                                  ),
                            child: const Text('Periksa status pembayaran'),
                          ),
                        ),
                      ],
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
                              onPressed: _busy ? null : () => _upgrade(plan),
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

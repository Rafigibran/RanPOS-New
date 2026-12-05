import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../data/backup_service.dart';
import '../../data/external_storage.dart';
import '../../data/update_check.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../update_dialog.dart';
import '../update_download_dialog.dart';
import '../widgets.dart';

/// Donation page for RanPOS. Opens in the browser, never inside
/// the app, so the donation itself happens on Saweria's own page.
const String donationUrl = 'https://saweria.co/rafdev';

const _paymentMethodOptions = [
  ('cash', 'Tunai'),
  ('qris', 'QRIS'),
  ('transfer', 'Transfer bank'),
  ('card', 'Kartu'),
];

/// Settings that are actually applied: currency, tax, service
/// charge, date and number format, receipt number prefix, enabled
/// payment methods, language, theme, negative stock, rounding,
/// and auto lock. All labels are plain Indonesian; technical
/// detail stays in the owner guide only.
class SettingsPage extends ConsumerStatefulWidget {
  final String lang;
  const SettingsPage({super.key, required this.lang});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _loaded = false;
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _footer = TextEditingController();
  final _logo = TextEditingController();
  final _tax = TextEditingController();
  final _service = TextEditingController();
  final _prefix = TextEditingController();
  String _currency = 'IDR';
  bool _taxInclusive = false;
  String _dateFormat = 'dd/mm/yyyy';
  String _numberFormat = 'id';
  Set<String> _methods = {'cash', 'qris', 'transfer', 'card'};
  bool _allowNegative = false;
  bool _rounding = false;
  String _theme = 'light';
  String? _lastBackupText;
  String? _backupFolderPath;
  bool _backupFolderShared = false;
  bool _backupBusy = false;
  bool _updateBusy = false;
  String? _currentVersion;

  String tr(String k) => L.t(widget.lang, k);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(repoProvider);
    final biz = await repo.business();
    final settings = await repo.allSettings();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _name.text = biz?['name'] as String? ?? '';
      _address.text = biz?['address'] as String? ?? '';
      _phone.text = biz?['phone'] as String? ?? '';
      _email.text = biz?['email'] as String? ?? '';
      _footer.text = biz?['receipt_footer'] as String? ?? '';
      _logo.text = biz?['logo_path'] as String? ?? '';
      _tax.text = (biz?['tax_percent'] as int? ?? 10).toString();
      _service.text = (biz?['service_percent'] as int? ?? 0).toString();
      _currency = biz?['currency_code'] as String? ?? 'IDR';
      _taxInclusive = (biz?['tax_inclusive'] as int? ?? 0) == 1;
      _dateFormat = settings['date_format'] ?? 'dd/mm/yyyy';
      _numberFormat = settings['number_format'] ?? 'id';
      _prefix.text = settings['receipt_prefix'] ?? 'RAN';
      _methods = (settings['payment_methods'] ?? 'cash,qris,transfer,card')
          .split(',')
          .where((e) => e.isNotEmpty)
          .toSet();
      if (_methods.isEmpty) _methods = {'cash'};
      _allowNegative = settings['allow_negative_stock'] == '1';
      _rounding = settings['round_total'] == '1';
      _theme = prefs.getString('ranpos_theme_mode') ?? 'dark';
      _loaded = true;
    });
    _refreshLastBackupText();
    _refreshBackupFolder();
  }

  Future<void> _refreshBackupFolder() async {
    try {
      final dir = await BackupService().backupDirectory();
      final shared = await const ExternalStorageAccess()
          .canWriteSharedStorage();
      if (!mounted) return;
      setState(() {
        _backupFolderPath = dir.path;
        _backupFolderShared = shared;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _backupFolderPath = null;
        _backupFolderShared = false;
      });
    }
  }

  Future<void> _enableSharedFolder() async {
    const access = ExternalStorageAccess();
    if (await access.canWriteSharedStorage()) {
      await _refreshBackupFolder();
      if (mounted) {
        showPlainMessage(
          context,
          'Folder backup sudah di tempat yang bisa dibuka.',
        );
      }
      return;
    }
    await access.openManageStorageSettings();
    if (mounted) {
      showPlainMessage(
        context,
        'Aktifkan akses semua file untuk RanPOS di Pengaturan, lalu kembali dan ketuk tombol ini lagi.',
      );
    }
  }

  Future<void> _refreshLastBackupText() async {
    final at = await BackupService().lastBackupAt();
    if (!mounted) return;
    setState(() {
      _lastBackupText = at == null
          ? null
          : '${at.day}/${at.month}/${at.year} '
                '${at.hour.toString().padLeft(2, '0')}:'
                '${at.minute.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _backupNow() async {
    setState(() => _backupBusy = true);
    try {
      final file = await BackupService().runBackup(manual: true);
      await _refreshLastBackupText();
      await _refreshBackupFolder();
      if (mounted) {
        showPlainMessage(
          context,
          'Backup tersimpan di folder RanPOS: ${file.uri.pathSegments.last}.',
        );
      }
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _restoreBackup() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked == null || picked.files.single.path == null) return;
    if (!mounted) return;
    final ok = await confirmAction(
      context,
      title: 'Pulihkan backup?',
      message:
          'Semua data saat ini akan diganti dengan isi berkas backup yang dipilih. Lanjutkan?',
      confirmLabel: 'Pulihkan',
    );
    if (!ok || !mounted) return;
    try {
      await BackupService().restoreFromFile(File(picked.files.single.path!));
      ref.read(refreshProvider.notifier).state++;
      if (mounted) {
        showPlainMessage(
          context,
          'Backup dipulihkan. Data sekarang sesuai berkas backup.',
        );
      }
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
    }
  }

  Future<void> _openDonation() async {
    final opened = await launchUrl(
      Uri.parse(donationUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      showPlainMessage(context, 'Tidak bisa membuka tautan donasi.');
    }
  }

  /// Manual update check. Unlike the automatic check at startup,
  /// this one answers plainly: newest version, a newer release,
  /// or no connection.
  Future<void> _checkUpdate() async {
    if (_updateBusy) return;
    setState(() => _updateBusy = true);
    try {
      final current = _currentVersion ?? await currentVersionString();
      if (mounted) setState(() => _currentVersion = current);
      final result = await UpdateChecker().check(current);
      if (!mounted) return;
      switch (result.status) {
        case UpdateStatus.available:
          final download = await showUpdateDialog(
            context,
            release: result.release!,
            currentVersion: current,
          );
          if (download && mounted) {
            await showUpdateDownloadDialog(context, release: result.release!);
          }
        case UpdateStatus.upToDate:
          showPlainMessage(context, 'Kamu memakai versi terbaru.');
        case UpdateStatus.noApk:
          showPlainMessage(
            context,
            'Pembaruan ditemukan, tapi berkas downloadnya belum tersedia. Coba lagi nanti.',
          );
        case UpdateStatus.unavailable:
          showPlainMessage(
            context,
            'Tidak bisa memeriksa pembaruan. Periksa internet lalu coba lagi.',
          );
      }
    } catch (_) {
      if (mounted) {
        showPlainMessage(
          context,
          'Tidak bisa memeriksa pembaruan. Periksa internet lalu coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _updateBusy = false);
    }
  }

  Future<void> _save() async {
    final repo = ref.read(repoProvider);
    await repo.saveBusiness({
      'name': _name.text.trim(),
      'currency_code': _currency,
      'currency_symbol': currencySymbols[_currency] ?? _currency,
      'tax_percent': parseIntInput(_tax.text),
      'tax_inclusive': _taxInclusive,
      'address': _address.text.trim(),
      'phone': _phone.text.trim(),
      'service_percent': parseIntInput(_service.text),
      'email': _email.text.trim(),
      'receipt_footer': _footer.text.trim(),
      'logo_path': _logo.text.trim(),
    });
    await repo.setSetting('date_format', _dateFormat);
    await repo.setSetting('number_format', _numberFormat);
    await repo.setSetting('receipt_prefix', _prefix.text.trim());
    await repo.setSetting('payment_methods', _methods.join(','));
    await repo.setSetting('allow_negative_stock', _allowNegative ? '1' : '0');
    await repo.setSetting('round_total', _rounding ? '1' : '0');
    ref.read(refreshProvider.notifier).state++;
    if (mounted) {
      showPlainMessage(context, 'Pengaturan tersimpan.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final langChoice = ref.watch(languageProvider);
    if (!_loaded) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('settings'))),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('settings'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Usaha',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nama usaha'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _address,
              decoration: const InputDecoration(labelText: 'Alamat'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              decoration: const InputDecoration(labelText: 'Nomor telepon'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email usaha'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _footer,
              decoration: const InputDecoration(
                labelText: 'Tulisan di bawah struk',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _logo,
              decoration: const InputDecoration(
                labelText: 'Lokasi file logo (opsional)',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _currency,
              decoration: const InputDecoration(labelText: 'Mata uang'),
              items: [
                for (final e in currencySymbols.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text('${e.key} (${e.value})'),
                  ),
              ],
              onChanged: (v) => setState(() => _currency = v ?? 'IDR'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tax,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Pajak (%)'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _service,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Biaya layanan (%)',
                    ),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Harga sudah termasuk pajak'),
              value: _taxInclusive,
              onChanged: (v) => setState(() => _taxInclusive = v),
            ),
            const SizedBox(height: 12),
            const Text(
              'Struk dan transaksi',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _prefix,
              decoration: const InputDecoration(
                labelText: 'Awalan nomor struk',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _dateFormat,
              decoration: const InputDecoration(labelText: 'Format tanggal'),
              items: const [
                DropdownMenuItem(
                  value: 'dd/mm/yyyy',
                  child: Text('Hari/Bulan/Tahun (31/12/2026)'),
                ),
                DropdownMenuItem(
                  value: 'mm/dd/yyyy',
                  child: Text('Bulan/Hari/Tahun (12/31/2026)'),
                ),
                DropdownMenuItem(
                  value: 'yyyy-mm-dd',
                  child: Text('Tahun-Bulan-Hari (2026-12-31)'),
                ),
              ],
              onChanged: (v) => setState(() => _dateFormat = v ?? 'dd/mm/yyyy'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _numberFormat,
              decoration: const InputDecoration(labelText: 'Format angka'),
              items: const [
                DropdownMenuItem(
                  value: 'id',
                  child: Text('Indonesia (1.000,50)'),
                ),
                DropdownMenuItem(
                  value: 'en',
                  child: Text('Inggris (1,000.50)'),
                ),
              ],
              onChanged: (v) => setState(() => _numberFormat = v ?? 'id'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Metode bayar yang dipakai',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final (value, label) in _paymentMethodOptions)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(label),
                value: _methods.contains(value),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _methods.add(value);
                  } else {
                    _methods.remove(value);
                  }
                  if (_methods.isEmpty) _methods.add('cash');
                }),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Izinkan stok minus'),
              subtitle: const Text(
                'Bila dimatikan, penjualan melebihi stok akan ditolak.',
              ),
              value: _allowNegative,
              onChanged: (v) => setState(() => _allowNegative = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bulatkan total ke 500 terdekat'),
              value: _rounding,
              onChanged: (v) => setState(() => _rounding = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _theme,
              decoration: const InputDecoration(labelText: 'Tampilan'),
              items: const [
                DropdownMenuItem(value: 'light', child: Text('Terang')),
                DropdownMenuItem(value: 'dark', child: Text('Gelap')),
              ],
              onChanged: (v) async {
                if (v == null) return;
                setState(() => _theme = v);
                ref.read(themeModeProvider.notifier).state = v == 'dark'
                    ? ThemeMode.dark
                    : ThemeMode.light;
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('ranpos_theme_mode', v);
              },
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _save,
                child: const Text('Simpan pengaturan'),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Bahasa',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey(langChoice),
              initialValue: langChoice,
              items: [
                DropdownMenuItem(
                  value: 'system',
                  child: Text(tr('systemDefault')),
                ),
                const DropdownMenuItem(
                  value: 'id',
                  child: Text('Bahasa Indonesia'),
                ),
                const DropdownMenuItem(value: 'en', child: Text('English')),
                const DropdownMenuItem(value: 'ja', child: Text('日本語')),
                const DropdownMenuItem(value: 'zh', child: Text('简体中文')),
                const DropdownMenuItem(value: 'es', child: Text('Español')),
                const DropdownMenuItem(value: 'ar', child: Text('العربية')),
              ],
              onChanged: (v) async {
                if (v == null) return;
                ref.read(languageProvider.notifier).state = v;
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('ranpos_language', v);
              },
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () async {
                  final ok = await confirmAction(
                    context,
                    title: 'Hapus semua data?',
                    message:
                        'Semua produk, transaksi, dan pengaturan akan dihapus dari database usaha. Lanjutkan?',
                  );
                  if (ok) {
                    await ref.read(repoProvider).clearAllData();
                    ref.read(refreshProvider.notifier).state++;
                  }
                },
                child: const Text('Hapus semua data'),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Backup otomatis',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            RanCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Setiap 24 jam aplikasi otomatis menyimpan salinan semua data ke folder RanPOS. Backup lama otomatis dihapus setelah 7 backup, backup manual tidak pernah dihapus.',
                  ),
                  const SizedBox(height: 6),
                  if (_backupFolderPath != null)
                    Text(
                      'Folder: $_backupFolderPath.',
                      style: TextStyle(color: RanTheme.mutedOf(context)),
                    ),
                  if (_backupFolderPath != null && !_backupFolderShared) ...[
                    const SizedBox(height: 6),
                    const Text(
                      'Folder ini masih di dalam data aplikasi dan tidak bisa dibuka dari file manager. Pindahkan ke penyimpanan utama supaya bisa dibuka.',
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _enableSharedFolder,
                        child: const Text(
                          'Pindahkan ke folder yang bisa dibuka',
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    _lastBackupText == null
                        ? 'Belum ada backup.'
                        : 'Backup terakhir: $_lastBackupText.',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _backupBusy ? null : _backupNow,
                      child: Text(
                        _backupBusy ? 'Menyimpan...' : 'Backup sekarang',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _backupBusy ? null : _restoreBackup,
                      child: const Text('Pulihkan dari backup'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Pembaruan aplikasi',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            RanCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _currentVersion == null
                        ? 'Pembaruan diperiksa otomatis dari internet. Saat ada versi baru, dialog pembaruan muncul sendiri begitu aplikasi dibuka.'
                        : 'Versi terpasang: $_currentVersion.',
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _updateBusy ? null : _checkUpdate,
                      child: Text(
                        _updateBusy ? 'Memeriksa...' : 'Periksa pembaruan',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Dukung RanPOS',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            RanCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'RanPOS gratis, tanpa paket dan tanpa iklan. Bila aplikasi ini membantu usahamu, kamu bisa berdonasi lewat Saweria.',
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _openDonation,
                      child: const Text('Donasi lewat Saweria'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

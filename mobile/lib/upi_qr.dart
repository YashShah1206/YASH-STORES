import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'domain.dart';
import 'l10n.dart';

class UpiSettings {
  const UpiSettings({this.upiId = '', this.payeeName = 'Kamlesh Stores'});
  final String upiId;
  final String payeeName;
  bool get isConfigured => upiId.contains('@') && upiId.trim().length >= 5;
}

class UpiNotifier extends Notifier<UpiSettings> {
  static const _storage = FlutterSecureStorage();
  static const _idKey = 'shop_upi_id_v1';
  static const _nameKey = 'shop_upi_name_v1';

  @override
  UpiSettings build() {
    _load();
    return const UpiSettings();
  }

  Future<void> _load() async {
    final id = await _storage.read(key: _idKey) ?? '';
    final name = await _storage.read(key: _nameKey) ?? 'Kamlesh Stores';
    state = UpiSettings(upiId: id.trim(), payeeName: name.trim().isEmpty ? 'Kamlesh Stores' : name.trim());
  }

  Future<void> save(String upiId, String payeeName) async {
    final cleanId = upiId.trim();
    final cleanName = payeeName.trim().isEmpty ? 'Kamlesh Stores' : payeeName.trim();
    state = UpiSettings(upiId: cleanId, payeeName: cleanName);
    await _storage.write(key: _idKey, value: cleanId);
    await _storage.write(key: _nameKey, value: cleanName);
  }
}

final upiProvider = NotifierProvider<UpiNotifier, UpiSettings>(UpiNotifier.new);

String buildUpiUri({
  required String upiId,
  required String payeeName,
  required int amountPaise,
  String note = 'Bill Payment',
}) {
  final pa = upiId.trim();
  final pn = Uri.encodeComponent(
    payeeName.trim().isEmpty ? 'Kamlesh Stores' : payeeName.trim(),
  );
  final am = rupees(amountPaise);
  final tn = Uri.encodeComponent(
    note.trim().isEmpty ? 'Bill Payment' : note.trim(),
  );
  // Keep '@' literal in pa= and use %20 (not '+') for Google Lens & NPCI compatibility.
  return 'upi://pay?pa=$pa&pn=$pn&am=$am&cu=INR&tn=$tn';
}

Future<void> showUpiSettingsDialog(BuildContext context, WidgetRef ref) async {
  final lang = ref.read(langProvider);
  final current = ref.read(upiProvider);
  final idCtrl = TextEditingController(text: current.upiId);
  final nameCtrl = TextEditingController(text: current.payeeName);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(tr(lang, 'upi_settings')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: idCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: tr(lang, 'upi_id'),
              hintText: '9876543210@ybl / name@okaxis',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: nameCtrl,
            decoration: InputDecoration(
              labelText: tr(lang, 'payee_name'),
              hintText: 'Kamlesh Stores',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(lang, 'cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(lang, 'save'))),
      ],
    ),
  );
  if (ok == true) {
    await ref.read(upiProvider.notifier).save(idCtrl.text, nameCtrl.text);
  }
}

class UpiQrCard extends ConsumerWidget {
  const UpiQrCard({required this.amountPaise, this.note = 'Kamlesh Stores Bill', super.key});
  final int amountPaise;
  final String note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upi = ref.watch(upiProvider);
    final lang = ref.watch(langProvider);
    if (amountPaise <= 0) return const SizedBox.shrink();
    if (!upi.isConfigured) {
      return Card(
        elevation: 0,
        color: Colors.amber.shade50,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.amber.shade400),
        ),
        child: ListTile(
          leading: Icon(Icons.qr_code_2, color: Colors.amber.shade900),
          title: Text(tr(lang, 'setup_upi_qr')),
          subtitle: Text(tr(lang, 'setup_upi_hint')),
          trailing: const Icon(Icons.settings_outlined),
          onTap: () => showUpiSettingsDialog(context, ref),
        ),
      );
    }
    final uri = buildUpiUri(
      upiId: upi.upiId,
      payeeName: upi.payeeName,
      amountPaise: amountPaise,
      note: note,
    );
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.green.shade400, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Icon(Icons.qr_code_2, color: Colors.green.shade800),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "${tr(lang, 'scan_to_pay')}  ₹${rupees(amountPaise)}",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Colors.green.shade900,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr(lang, 'upi_settings'),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => showUpiSettingsDialog(context, ref),
                ),
              ],
            ),
            const SizedBox(height: 8),
            QrImageView(
              data: uri,
              version: QrVersions.auto,
              errorCorrectionLevel: QrErrorCorrectLevel.M,
              padding: const EdgeInsets.all(10),
              size: 200,
              backgroundColor: Colors.white,
            ),
            const SizedBox(height: 8),
            Text(
              '${upi.payeeName} · ${upi.upiId}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade800, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              tr(lang, 'upi_confirm_hint'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}

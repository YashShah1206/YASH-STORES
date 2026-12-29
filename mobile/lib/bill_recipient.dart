import 'package:material_ui/material_ui.dart';
import 'l10n.dart';

/// WhatsApp expects country code and national number, with no plus sign.
/// Only assume India for a local number. Other countries need + or 00.
String? billPhone(String? input) {
  var number = (input ?? '').trim().replaceAll(RegExp(r'[\s()\-]'), '');
  number = number.replaceAllMapped(RegExp('[०-९૦-૯]'), (match) {
    final code = match[0]!.codeUnitAt(0);
    return (code - (code >= 0x0AE6 ? 0x0AE6 : 0x0966)).toString();
  });
  final international = number.startsWith('+') || number.startsWith('00');
  if (international) {
    number = number.substring(number.startsWith('+') ? 1 : 2);
    if (!number.startsWith('91')) {
      return RegExp(r'^[1-9][0-9]{7,14}$').hasMatch(number) ? number : null;
    }
    number = number.substring(2);
  } else if (number.length == 12 && number.startsWith('91')) {
    number = number.substring(2);
  }
  if (number.length == 11 && number.startsWith('0')) number = number.substring(1);
  if (!RegExp(r'^[6-9][0-9]{9}$').hasMatch(number)) return null;
  return '91$number';
}

enum BillShare { pdf, image, summary, text, sms }

class BillRecipient extends StatefulWidget {
  const BillRecipient({
    required this.initial,
    required this.lang,
    this.sms = false,
    this.edit = false,
    super.key,
  });
  final String initial;
  final AppLang lang;
  final bool sms;
  final bool edit;
  @override
  State<BillRecipient> createState() => _BillRecipientState();
}

class _BillRecipientState extends State<BillRecipient> {
  final form = GlobalKey<FormState>();
  late final number = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    number.dispose();
    super.dispose();
  }

  void submit() {
    if (form.currentState!.validate()) Navigator.pop(context, billPhone(number.text));
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    String t(String key) => tr(lang, key);
    return AlertDialog(
      scrollable: true,
      title: Text(t('recipient_mobile')),
      content: Form(
        key: form,
        child: TextFormField(
          key: const Key('billPhone'),
          autofocus: true,
          controller: number,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => submit(),
          decoration: InputDecoration(
            labelText: t('phone_label'),
            prefixIcon: const Icon(Icons.phone_outlined),
            hintText: '98765 43210',
            helperText: t('phone_help'),
            helperMaxLines: 3,
            errorMaxLines: 3,
          ),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (value) => billPhone(value) == null ? t('invalid_mobile') : null,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
        FilledButton(
          onPressed: submit,
          child: Text(
            t(
              widget.edit
                  ? 'use_number'
                  : widget.sms
                  ? 'open_sms'
                  : 'open_whatsapp',
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';

/// HelpLink: lets a dealer enter the personal licence key issued with the
/// subscription. The key is stored in the option `dealer-licence-key` and is
/// sent with every connection request this app starts.
const String kOptionDealerLicenceKey = 'dealer-licence-key';

bool dealerLicenceKeySet() =>
    bind.mainGetOptionSync(key: kOptionDealerLicenceKey).trim().isNotEmpty;

void showDealerLicenceDialog() {
  final controller = TextEditingController(
      text: bind.mainGetOptionSync(key: kOptionDealerLicenceKey));
  var obscure = true;
  gFFI.dialogManager.show((setState, close, context) {
    Future<void> save() async {
      await bind.mainSetOption(
          key: kOptionDealerLicenceKey, value: controller.text.trim());
      close();
    }

    return CustomAlertDialog(
      title: Text(translate('Dealer licence key')),
      content: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(translate('Enter the licence key you received with your subscription.'))
                .marginOnly(bottom: 12),
            TextField(
              controller: controller,
              obscureText: obscure,
              autofocus: true,
              decoration: InputDecoration(
                labelText: translate('Licence key'),
                suffixIcon: IconButton(
                  icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => obscure = !obscure),
                ),
              ),
              onSubmitted: (_) => save(),
            ),
          ],
        ),
      ),
      actions: [
        dialogButton('Cancel', onPressed: close, isOutline: true),
        dialogButton('OK', onPressed: save),
      ],
      onSubmit: save,
      onCancel: close,
    );
  });
}

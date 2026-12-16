import 'package:flutter/material.dart';

import '../models/order.dart';
import '../models/transaction.dart';

extension PaymentMethodTypeUi on PaymentMethodType {
  IconData get uiIcon => switch (this) {
    PaymentMethodType.cash => PaymentMethodTx.cash.icon,
    PaymentMethodType.qris => PaymentMethodTx.qris.icon,
  };
  String get uiLabel => label;
}

extension PaymentMethodTxUi on PaymentMethodTx {
  IconData get uiIcon => icon;
  String get uiLabel => this == PaymentMethodTx.cash ? 'Tunai' : label;
}

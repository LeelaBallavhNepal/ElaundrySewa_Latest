import 'dart:async';
import 'dart:convert';

import 'package:razorpay_flutter/razorpay_flutter.dart';

import 'models.dart';

/// How Razorpay's checkout closed. Only the server's own check with Razorpay decides whether money arrived.
enum CheckoutEnd { paid, cancelled, failed }

class CheckoutResult {
  const CheckoutResult(this.end, [this.message]);
  final CheckoutEnd end;

  /// Razorpay's reason when it failed.
  final String? message;
}

/// Opens Razorpay's checkout inside the app for a Razorpay order the server made, and completes when it closes.
/// Tests put a pretend checkout here.
Future<CheckoutResult> Function(Json checkout) payInApp = _razorpayCheckout;

Future<CheckoutResult> _razorpayCheckout(Json checkout) {
  final done = Completer<CheckoutResult>();
  final razorpay = Razorpay();
  void finish(CheckoutResult result) {
    if (done.isCompleted) return;
    done.complete(result);
    razorpay.clear();
  }

  razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse _) => finish(const CheckoutResult(CheckoutEnd.paid)));
  razorpay.on(
    Razorpay.EVENT_PAYMENT_ERROR,
    (PaymentFailureResponse r) =>
        finish(r.code == Razorpay.PAYMENT_CANCELLED ? const CheckoutResult(CheckoutEnd.cancelled) : CheckoutResult(CheckoutEnd.failed, failureText(r.message))),
  );
  // A wallet app that takes over the payment: the server's check finds out whether it was paid.
  razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse _) => finish(const CheckoutResult(CheckoutEnd.cancelled)));
  razorpay.open(checkoutOptions(checkout));
  return done.future;
}

/// Razorpay's reason for a failed payment, in words. On Android it comes as JSON with the words in error.description.
String? failureText(String? message) {
  if (message == null || message.trim().isEmpty) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(message);
  } on FormatException {
    return message;
  }
  final error = decoded is Map ? decoded['error'] : null;
  final words = error is Map ? error['description'] : null;
  return words is String && words.isNotEmpty && words != 'undefined' ? words : null;
}

/// Razorpay's checkout options for what the server sent. The person's own phone and email are filled in and locked,
/// so the checkout goes straight to UPI, cards and banks instead of asking for them.
Map<String, dynamic> checkoutOptions(Json checkout) {
  final prefill = <String, dynamic>{
    for (final MapEntry(:key, :value) in (checkout['prefill'] as Map? ?? {}).entries)
      if (value is String && value.isNotEmpty) key as String: value,
  };
  final known = {
    for (final field in ['contact', 'email']) field: prefill.containsKey(field),
  };
  return {
    'key': checkout['key'],
    'order_id': checkout['order'],
    'amount': checkout['amount'],
    'currency': checkout['currency'] ?? 'INR',
    'name': checkout['name'] ?? 'eLaundry Sewa',
    'description': checkout['description'] ?? '',
    'prefill': prefill,
    'readonly': known,
    'hidden': known,
    'theme': {'color': '#0E5A61'},
    'retry': {'enabled': true, 'max_count': 3},
    'send_sms_hash': true,
  };
}

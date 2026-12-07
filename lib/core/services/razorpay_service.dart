import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'fcm_service.dart'; // Or your NotificationService import

class RazorpayService {
  // Replace with your exact working Vercel URL from the test above
  static const String _backendUrl =
      'https://kissan-connect-payment-api.vercel.app/api/create-order';

  late Razorpay _razorpay;
  String? _activeBookingId;
  String? _activeOwnerId;
  String? _equipmentName;
  double? _paidAmount;
  VoidCallback? _onSuccessCallback;
  Function(String)? _onErrorCallback;

  void init() {
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
  }

  void dispose() {
    _razorpay.clear();
  }

  Future<void> startBookingPayment({
    required String bookingId,
    required String ownerId,
    required String equipmentName,
    required double totalAmount,
    required String renterPhone,
    required String renterEmail,
    required VoidCallback onSuccess,
    required Function(String error) onError,
  }) async {
    _activeBookingId = bookingId;
    _activeOwnerId = ownerId;
    _equipmentName = equipmentName;
    _paidAmount = totalAmount;
    _onSuccessCallback = onSuccess;
    _onErrorCallback = onError;

    try {
      // 1. Fetch owner's linked account ID (falls back to 'acc_test_demo' in test mode)
      final ownerDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(ownerId)
          .get();
      final String ownerAccountId =
          (ownerDoc.data()?['razorpayAccountId'] as String?) ?? 'acc_test_demo';

      // 2. Call your Vercel API to create the Razorpay order & 95.5% / 4.5% split
      final response = await http.post(
        Uri.parse(_backendUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'bookingId': bookingId,
          'totalAmount': totalAmount,
          'ownerAccountId': ownerAccountId,
        }),
      );

      if (response.statusCode != 200) {
        onError('Order creation failed: ${response.body}');
        return;
      }

      final data = jsonDecode(response.body);

      // 3. Save order ID & split breakdown to Firestore
      await FirebaseFirestore.instance
          .collection('bookings')
          .doc(bookingId)
          .update({
            'razorpayOrderId': data['orderId'],
            'ownerPayoutAmount': data['ownerPayoutAmount'],
            'platformFee': data['platformFee'],
            'paymentStatus': 'pending',
          });

      // 4. Launch Razorpay Checkout Sheet
      _razorpay.open({
        'key': data['keyId'],
        'amount': data['amount'],
        'name': 'Kissan Connect',
        'order_id': data['orderId'],
        'description': 'Rental: $equipmentName',
        'prefill': {
          'contact': renterPhone,
          'email': renterEmail.isNotEmpty
              ? renterEmail
              : 'farmer@kissanconnect.in',
        },
        'theme': {'color': '#2E7D32'},
      });
    } catch (e) {
      onError('Payment error: $e');
    }
  }

  Future<void> _handlePaymentSuccess(PaymentSuccessResponse response) async {
    if (_activeBookingId == null) return;

    await FirebaseFirestore.instance
        .collection('bookings')
        .doc(_activeBookingId)
        .update({
          'status': 'confirmed',
          'paymentStatus': 'paid',
          'razorpayPaymentId': response.paymentId,
          'paidAt': FieldValue.serverTimestamp(),
        });

    _onSuccessCallback?.call();
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    _onErrorCallback?.call(response.message ?? 'Payment cancelled or failed');
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:kissan_connect/core/constants/app_colors.dart';
import 'package:kissan_connect/core/models/booking_model.dart';
import 'package:kissan_connect/core/models/notification_model.dart';
import 'package:kissan_connect/core/services/notification_service.dart';
import 'package:kissan_connect/core/services/razorpay_service.dart';
import 'package:kissan_connect/core/utils/contact_helper.dart';
import 'package:kissan_connect/features/profile/provider/user_provider.dart';
import 'package:provider/provider.dart';

class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key});

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  @override
  Widget build(BuildContext context) {
    final RazorpayService _razorpayService = RazorpayService();
    String? _payingBookingId;

    @override
    void initState() {
      super.initState();
      _razorpayService.init();
    }

    @override
    void dispose() {
      _razorpayService.dispose();
      super.dispose();
    }

    Future<void> _initiatePayment(BookingModel booking) async {
      setState(() => _payingBookingId = booking.id);

      final user = context.read<UserProvider>().currentUser;

      await _razorpayService.startBookingPayment(
        bookingId: booking.id,
        ownerId: booking.ownerId,
        equipmentName: booking.equipmentName,
        totalAmount: booking.totalAmount,
        renterPhone: user?.phone ?? booking.renterPhone,

        onSuccess: () {
          if (!mounted) return;
          setState(() => _payingBookingId = null);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Payment successful! Booking is now confirmed.'),
              backgroundColor: Color(0xFF2E7D32),
            ),
          );
        },
        onError: (error) {
          if (!mounted) return;
          setState(() => _payingBookingId = null);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error), backgroundColor: Colors.red),
          );
        },
      );
    }

    final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAF8),
        appBar: AppBar(
          backgroundColor: const Color(0xFF388E3C),
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new,
              color: Colors.white,
              size: 18,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text(
            'Rental Activities',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
          bottom: const TabBar(
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            tabs: [
              Tab(text: 'My Rentals'),
              Tab(text: 'Received Requests'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Tab 1: Bookings placed by current user as a renter
            _BookingsList(
              query: FirebaseFirestore.instance
                  .collection('bookings')
                  .where('renterId', isEqualTo: currentUserId)
                  .orderBy('createdAt', descending: true),
              isOwnerView: false,
            ),

            // Tab 2: Booking requests received by current user as machinery owner
            _BookingsList(
              query: FirebaseFirestore.instance
                  .collection('bookings')
                  .where('ownerId', isEqualTo: currentUserId)
                  .orderBy('createdAt', descending: true),
              isOwnerView: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _BookingsList extends StatelessWidget {
  final Query query;
  final bool isOwnerView;

  const _BookingsList({required this.query, required this.isOwnerView});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: query.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Error loading bookings: ${snapshot.error}',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          );
        }

        final docs = snapshot.data?.docs ?? [];

        if (docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.calendar_month_outlined,
                  size: 64,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 12),
                Text(
                  isOwnerView
                      ? 'No incoming requests yet'
                      : 'No machinery booked yet',
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final doc = docs[index];
            final booking = BookingModel.fromMap(
              doc.data() as Map<String, dynamic>,
              docId: doc.id,
            );
            return _BookingCard(booking: booking, isOwnerView: isOwnerView);
          },
        );
      },
    );
  }
}

class _BookingCard extends StatefulWidget {
  final BookingModel booking;
  final bool isOwnerView;

  const _BookingCard({required this.booking, required this.isOwnerView});

  @override
  State<_BookingCard> createState() => _BookingCardState();
}

class _BookingCardState extends State<_BookingCard> {
  final RazorpayService _razorpayService = RazorpayService();
  bool _isPaying = false;

  @override
  void initState() {
    super.initState();
    if (!widget.isOwnerView) {
      _razorpayService.init();
    }
  }

  @override
  void dispose() {
    if (!widget.isOwnerView) {
      _razorpayService.dispose();
    }
    super.dispose();
  }

  Color _getStatusColor(BookingStatus status) {
    switch (status) {
      case BookingStatus.accepted:
        return const Color(0xFF6A1B9A);
      case BookingStatus.confirmed:
        return const Color(0xFF2E7D32);
      case BookingStatus.inProgress:
        return const Color(0xFF0288D1);
      case BookingStatus.completed:
        return Colors.blueGrey;
      case BookingStatus.cancelled:
        return Colors.red;
      case BookingStatus.pending:
      default:
        return const Color(0xFFF57C00);
    }
  }

  String _getStatusLabel(BookingModel booking) {
    if (booking.status == BookingStatus.accepted) {
      return widget.isOwnerView ? 'AWAITING PAYMENT' : 'PAY TO CONFIRM';
    }
    if (booking.status == BookingStatus.confirmed &&
        booking.paymentStatus == 'paid') {
      return 'CONFIRMED • PAID';
    }
    return booking.status.name.toUpperCase();
  }

  Future<void> _startPayment() async {
    setState(() => _isPaying = true);

    await _razorpayService.startBookingPayment(
      bookingId: widget.booking.id,
      ownerId: widget.booking.ownerId,
      equipmentName: widget.booking.equipmentName,
      totalAmount: widget.booking.totalAmount,
      renterPhone: widget.booking.renterPhone,

      onSuccess: () {
        if (!mounted) return;
        setState(() => _isPaying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment successful! Booking is confirmed.'),
            backgroundColor: Color(0xFF2E7D32),
          ),
        );
      },
      onError: (err) {
        if (!mounted) return;
        setState(() => _isPaying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: Colors.red),
        );
      },
    );
  }

  Future<void> _handleContact(BuildContext context) async {
    final booking = widget.booking;
    String targetPhone = widget.isOwnerView
        ? booking.renterPhone
        : booking.ownerPhone;
    String targetName = widget.isOwnerView
        ? booking.renterName
        : booking.ownerName;

    if (targetPhone.isEmpty) {
      final targetUid = widget.isOwnerView ? booking.renterId : booking.ownerId;
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(targetUid)
          .get();
      if (doc.exists && doc.data() != null) {
        targetPhone = doc.data()!['phone'] ?? '';
        targetName = doc.data()!['name'] ?? targetName;
      }
    }

    if (targetPhone.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Contact number is not available for this user'),
          ),
        );
      }
      return;
    }

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Contact $targetName',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(targetPhone, style: TextStyle(color: Colors.grey.shade600)),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E7D32).withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.call, color: Color(0xFF2E7D32)),
                ),
                title: const Text(
                  'Direct Phone Call',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  ContactHelper.makePhoneCall(context, targetPhone);
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF25D366).withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.chat_bubble_outline,
                    color: Color(0xFF25D366),
                  ),
                ),
                title: const Text(
                  'Message on WhatsApp',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  ContactHelper.openWhatsApp(
                    context,
                    targetPhone,
                    message:
                        'Hello $targetName, regarding booking for ${booking.equipmentName} on Kissan Connect...',
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _updateStatus(
    BuildContext context,
    String docId,
    BookingStatus newStatus,
  ) async {
    final booking = widget.booking;
    try {
      await FirebaseFirestore.instance
          .collection('bookings')
          .doc(docId)
          .update({
            'status': newStatus.name,
            if (newStatus == BookingStatus.accepted) 'paymentStatus': 'unpaid',
            'updatedAt': FieldValue.serverTimestamp(),
          });
      await NotificationService.sendNotification(
        recipientId: booking.renterId,
        title: newStatus == BookingStatus.accepted
            ? 'Request Accepted! Complete Payment 💳'
            : 'Booking Declined',
        body: newStatus == BookingStatus.accepted
            ? 'Your request for ${booking.equipmentName} was accepted. Tap Pay Now to confirm.'
            : 'Your request for ${booking.equipmentName} could not be accepted.',
        type: newStatus == BookingStatus.accepted
            ? NotificationType.bookingAccepted
            : NotificationType.bookingRejected,
        relatedDocId: docId,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to update: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final statusColor = _getStatusColor(booking.status);
    final bool showPayNow =
        !widget.isOwnerView &&
        booking.status == BookingStatus.accepted &&
        booking.paymentStatus != 'paid';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    booking.equipmentImageUrl,
                    width: 70,
                    height: 70,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 70,
                      height: 70,
                      color: AppColors.primaryLight,
                      child: const Icon(
                        Icons.agriculture,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        booking.equipmentName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.isOwnerView
                            ? 'Rented by: ${booking.renterName}'
                            : 'Duration: ${booking.totalHours} hrs',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Date: ${booking.bookingDate.day}/${booking.bookingDate.month}/${booking.bookingDate.year}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _getStatusLabel(booking),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),

            const Divider(height: 20),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.isOwnerView
                          ? 'Your Payout (95.5%)'
                          : 'Total Amount',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade500,
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          widget.isOwnerView
                              ? '₹${(booking.totalAmount * 0.955).toStringAsFixed(0)}'
                              : '₹${booking.totalAmount.toDouble()}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: Color(0xFF2E7D32),
                          ),
                        ),
                        if (booking.paymentStatus == 'paid') ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2E7D32).withOpacity(0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'PAID ✓',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF2E7D32),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                if (widget.isOwnerView &&
                    booking.status == BookingStatus.pending) ...[
                  Row(
                    children: [
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: () => _updateStatus(
                          context,
                          booking.id,
                          BookingStatus.cancelled,
                        ),
                        child: const Text('Reject'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2E7D32),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: () => _updateStatus(
                          context,
                          booking.id,
                          BookingStatus.accepted,
                        ),
                        child: const Text(
                          'Accept',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ] else if (showPayNow) ...[
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Contact Owner',
                        onPressed: () => _handleContact(context),
                        icon: const Icon(
                          Icons.call_outlined,
                          size: 20,
                          color: AppColors.primary,
                        ),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2E7D32),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                        ),
                        onPressed: _isPaying ? null : _startPayment,
                        icon: _isPaying
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.payment_rounded, size: 16),
                        label: Text(
                          _isPaying
                              ? 'Opening...'
                              : 'Pay ₹${booking.totalAmount.toInt()}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  TextButton.icon(
                    onPressed: () => _handleContact(context),
                    icon: const Icon(
                      Icons.call_outlined,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    label: Text(
                      widget.isOwnerView ? 'Call Renter' : 'Contact Owner',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

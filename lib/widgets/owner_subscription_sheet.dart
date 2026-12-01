import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_haptics.dart';
import 'custom_button.dart';

/// Opens the Library Owner Subscription & Seat Upgrade bottom sheet.
/// Returns `true` if a subscription or free-coupon upgrade was activated.
Future<bool> showOwnerSubscriptionSheet(
  BuildContext context, {
  String? triggerReason,
  Map<String, dynamic>? initialData,
  VoidCallback? onActivated,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _OwnerSubscriptionSheet(
      triggerReason: triggerReason,
      initialData: initialData,
      isFullPage: false,
    ),
  );
  if (result == true) {
    onActivated?.call();
    return true;
  }
  return false;
}

/// Opens the Library Owner App Subscription & Extra Seats screen as a dedicated full page.
/// Returns `true` if a subscription or free-coupon upgrade was activated.
Future<bool> openOwnerSubscriptionPage(
  BuildContext context, {
  String? triggerReason,
  Map<String, dynamic>? initialData,
  VoidCallback? onActivated,
}) async {
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (ctx) => _OwnerSubscriptionSheet(
        triggerReason: triggerReason,
        initialData: initialData,
        isFullPage: true,
      ),
    ),
  );
  if (result == true) {
    onActivated?.call();
    return true;
  }
  return false;
}

class _OwnerSubscriptionSheet extends StatefulWidget {
  final String? triggerReason;
  final Map<String, dynamic>? initialData;
  final bool isFullPage;

  const _OwnerSubscriptionSheet({
    this.triggerReason,
    this.initialData,
    this.isFullPage = false,
  });

  @override
  State<_OwnerSubscriptionSheet> createState() => _OwnerSubscriptionSheetState();
}

class _OwnerSubscriptionSheetState extends State<_OwnerSubscriptionSheet> {
  late final Razorpay _razorpay;

  bool _loading = true;
  bool _processingPayment = false;
  bool _applyingCoupon = false;
  String? _errorText;
  Map<String, dynamic>? _subData;

  String _selectedPlanCode = 'SEAT_ADDON_1M';
  final TextEditingController _seatsCtrl = TextEditingController(text: '5');
  final TextEditingController _couponCtrl = TextEditingController();
  bool _enableAutoDebit = true;

  // Coupon breakdown state
  String? _appliedCouponCode;
  String? _couponMessage;
  num? _couponDiscountAmount;

  // Pending checkout awaiting Razorpay callback
  String? _pendingPaymentRecordId;
  String? _pendingCheckoutMode;

  @override
  void initState() {
    super.initState();
    _subData = widget.initialData;
    _loading = widget.initialData == null;
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handleRazorpaySuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handleRazorpayError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
    _fetchSubscription();
  }

  @override
  void dispose() {
    _razorpay.clear();
    _seatsCtrl.dispose();
    _couponCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchSubscription() async {
    final res = await ApiService.getOwnerSubscription();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.success && res.data != null) {
        _subData = res.data;
        _errorText = null;
      } else if (_subData == null) {
        _errorText = res.message ?? 'Could not load subscription details.';
      }
    });
  }

  int get _enteredSeats => int.tryParse(_seatsCtrl.text.trim()) ?? 0;

  bool get _isSeatsOver50 => _selectedPlanCode == 'SEAT_ADDON_1M' && _enteredSeats > 50;

  num get _basePrice {
    switch (_selectedPlanCode) {
      case 'SEAT_ADDON_1M':
        final s = _enteredSeats.clamp(0, 50);
        return s * 10;
      case 'UNLIMITED_1M':
        return 499;
      case 'UNLIMITED_6M':
        return 3000;
      case 'UNLIMITED_12M':
        return 4800;
      default:
        return 0;
    }
  }

  num get _payablePrice {
    final discount = _couponDiscountAmount ?? 0;
    final net = _basePrice - discount;
    return net < 0 ? 0 : net;
  }

  void _clearCoupon() {
    setState(() {
      _appliedCouponCode = null;
      _couponMessage = null;
      _couponDiscountAmount = null;
    });
  }

  void _selectPlan(String planCode) {
    AppHaptics.selection();
    setState(() {
      _selectedPlanCode = planCode;
      _errorText = null;
    });
    if (_appliedCouponCode != null) {
      _applyCoupon();
    }
  }

  Future<void> _applyCoupon() async {
    final code = _couponCtrl.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => _errorText = 'Please enter a coupon code first.');
      return;
    }
    if (_selectedPlanCode == 'SEAT_ADDON_1M' && (_enteredSeats < 1 || _enteredSeats > 50)) {
      setState(() => _errorText = 'Enter between 1 and 50 seats before applying a coupon.');
      return;
    }

    setState(() {
      _applyingCoupon = true;
      _errorText = null;
    });

    final res = await ApiService.validateSubscriptionCoupon(
      planCode: _selectedPlanCode,
      seatCount: _selectedPlanCode == 'SEAT_ADDON_1M' ? _enteredSeats : null,
      couponCode: code,
    );

    if (!mounted) return;
    setState(() {
      _applyingCoupon = false;
      if (res.success && res.data != null) {
        _appliedCouponCode = res.data!['couponCode']?.toString() ?? code;
        _couponDiscountAmount = (res.data!['discountAmount'] as num?) ?? 0;
        _couponMessage = res.data!['message']?.toString() ?? 'Coupon applied!';
        AppHaptics.success();
      } else {
        _appliedCouponCode = null;
        _couponDiscountAmount = null;
        _couponMessage = null;
        _errorText = res.message ?? 'Invalid or expired coupon code';
        AppHaptics.warning();
      }
    });
  }

  Future<void> _startCheckout() async {
    if (_selectedPlanCode == 'SEAT_ADDON_1M') {
      if (_enteredSeats < 1) {
        setState(() => _errorText = 'Please enter at least 1 extra seat (max 50).');
        return;
      }
      if (_enteredSeats > 50) {
        setState(() => _errorText = 'Max 50 seats allowed in Per-Seat plan. Tap "Unlimited Monthly (Rs 499/mo)" for > 50 seats.');
        return;
      }
    }

    setState(() {
      _processingPayment = true;
      _errorText = null;
    });

    final checkoutRes = await ApiService.createSubscriptionCheckout(
      planCode: _selectedPlanCode,
      seatCount: _selectedPlanCode == 'SEAT_ADDON_1M' ? _enteredSeats : null,
      couponCode: _appliedCouponCode,
      enableAutoDebit: (_selectedPlanCode == 'SEAT_ADDON_1M' || _selectedPlanCode == 'UNLIMITED_1M')
          ? _enableAutoDebit
          : false,
    );

    if (!mounted) return;
    if (!checkoutRes.success || checkoutRes.data == null) {
      setState(() {
        _processingPayment = false;
        _errorText = checkoutRes.message ?? 'Unable to initialize Razorpay checkout.';
      });
      AppHaptics.warning();
      return;
    }

    final data = checkoutRes.data!;
    final mode = data['checkoutMode']?.toString() ?? 'ORDER';
    final payRecordId = data['paymentRecordId']?.toString();
    _pendingPaymentRecordId = payRecordId;
    _pendingCheckoutMode = mode;

    // 1. 100% Free Coupon -> already activated on backend
    if (mode == 'FREE_COUPON') {
      setState(() => _processingPayment = false);
      AppHaptics.success();
      _showActivatedBanner(data['message']?.toString() ?? 'Subscription activated!');
      Navigator.of(context).pop(true);
      return;
    }

    // 2. Sandbox Mode (Razorpay test keys not configured on backend yet)
    if (mode == 'SANDBOX' || data['sandboxMode'] == true) {
      setState(() => _processingPayment = false);
      await _showSandboxConfirmDialog(data);
      return;
    }

    // 3. Real Razorpay Checkout (Subscription or Order)
    try {
      final finalAmtPaise = (((data['finalAmount'] as num?) ?? 0) * 100).round();
      final options = <String, dynamic>{
        'key': data['keyId']?.toString() ?? '',
        'name': 'JodoLibrary Partner',
        'description': data['planLabel']?.toString() ?? 'Library Subscription',
        'theme': {'color': '#0F4DD2'},
        'prefill': {
          if (data['ownerPhone'] != null) 'contact': data['ownerPhone'].toString(),
          if (data['ownerEmail'] != null) 'email': data['ownerEmail'].toString(),
          if (data['ownerName'] != null) 'name': data['ownerName'].toString(),
        },
        'notes': {
          'library_name': data['libraryName']?.toString() ?? '',
          'plan_code': _selectedPlanCode,
        },
      };

      if (mode == 'SUBSCRIPTION' && data['razorpaySubscriptionId'] != null) {
        options['subscription_id'] = data['razorpaySubscriptionId'].toString();
      } else {
        options['amount'] = finalAmtPaise;
        options['currency'] = data['currency']?.toString() ?? 'INR';
        if (data['razorpayOrderId'] != null) {
          options['order_id'] = data['razorpayOrderId'].toString();
        }
      }

      _razorpay.open(options);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _processingPayment = false;
        _errorText = 'Could not launch Razorpay checkout: $e';
      });
    }
  }

  Future<void> _showSandboxConfirmDialog(Map<String, dynamic> checkoutData) async {
    final payRecordId = checkoutData['paymentRecordId']?.toString() ?? '';
    final amt = (checkoutData['finalAmount'] as num?) ?? 0;
    final label = checkoutData['planLabel']?.toString() ?? 'Subscription';
    final autoRenew = checkoutData['autoRenew'] == true;
    final refId = (checkoutData['razorpaySubscriptionId'] ?? checkoutData['razorpayOrderId'] ?? '').toString();

    final approved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.verified_user_outlined, color: AppColors.primary),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Razorpay Test Checkout',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.amber50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.amber400),
              ),
              child: const Text(
                'Razorpay live/test API keys are in Sandbox Simulation mode on the server. Confirm below to test full activation.',
                style: TextStyle(fontSize: 11.5, color: AppColors.amber800, height: 1.35),
              ),
            ),
            const SizedBox(height: 12),
            Text('Plan: $label', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('Amount: Rs ${amt.toStringAsFixed(0)}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primary)),
            const SizedBox(height: 4),
            Text('Billing: ${autoRenew ? "Monthly Auto-Debit" : "One-time"}',
                style: const TextStyle(fontSize: 12, color: AppColors.slate600)),
            if (refId.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Ref: $refId', style: const TextStyle(fontSize: 11, color: AppColors.slate500)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(false),
            child: const Text('Cancel', style: TextStyle(color: AppColors.slate600)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.emerald600),
            onPressed: () => Navigator.of(dCtx).pop(true),
            child: Text('Simulate Pay Rs ${amt.toStringAsFixed(0)}'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    setState(() => _processingPayment = true);
    final verifyRes = await ApiService.verifySubscriptionPayment(
      paymentRecordId: payRecordId,
      sandboxApproved: approved == true,
      paymentMethod: autoRenew ? 'RAZORPAY_SANDBOX_AUTOPAY' : 'RAZORPAY_SANDBOX',
    );
    if (!mounted) return;
    setState(() => _processingPayment = false);

    if (verifyRes.success) {
      AppHaptics.success();
      _showActivatedBanner(verifyRes.message ?? 'Subscription activated!');
      Navigator.of(context).pop(true);
    } else {
      setState(() => _errorText = verifyRes.message ?? 'Test payment was cancelled.');
    }
  }

  Future<void> _handleRazorpaySuccess(PaymentSuccessResponse response) async {
    final payRecordId = _pendingPaymentRecordId;
    if (payRecordId == null) {
      if (mounted) setState(() => _processingPayment = false);
      return;
    }
    final res = await ApiService.verifySubscriptionPayment(
      paymentRecordId: payRecordId,
      razorpayPaymentId: response.paymentId,
      razorpayOrderId: response.orderId,
      razorpaySignature: response.signature,
      paymentMethod: _pendingCheckoutMode == 'SUBSCRIPTION' ? 'RAZORPAY_SUBSCRIPTION' : 'RAZORPAY',
    );
    if (!mounted) return;
    setState(() => _processingPayment = false);
    if (res.success) {
      AppHaptics.success();
      _showActivatedBanner(res.message ?? 'Subscription activated!');
      Navigator.of(context).pop(true);
    } else {
      AppHaptics.warning();
      setState(() => _errorText = res.message ?? 'Signature verification failed. Contact support.');
    }
  }

  void _handleRazorpayError(PaymentFailureResponse response) {
    if (!mounted) return;
    AppHaptics.warning();
    setState(() {
      _processingPayment = false;
      _errorText = response.message?.isNotEmpty == true
          ? 'Payment failed: ${response.message}'
          : 'Razorpay payment cancelled or failed.';
    });
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Redirected to wallet: ${response.walletName ?? ""}')),
    );
  }

  void _showActivatedBanner(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w700)),
        backgroundColor: AppColors.emerald600,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _cancelAutopay() async {
    setState(() => _processingPayment = true);
    final res = await ApiService.cancelSubscriptionAutopay();
    if (!mounted) return;
    setState(() => _processingPayment = false);
    if (res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message ?? 'Auto-debit turned off'), backgroundColor: AppColors.primary),
      );
      await _fetchSubscription();
    } else {
      setState(() => _errorText = res.message ?? 'Failed to cancel auto-debit');
    }
  }

  String _formatIsoDate(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    return DateFormat('dd MMM yyyy').format(parsed.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isFullPage) {
      return Scaffold(
        backgroundColor: AppColors.slate50,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.slate900,
          elevation: 0,
          surfaceTintColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'App Subscription',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.slate900),
              ),
              Text(
                'First 10 members free forever • Upgrade anytime',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: AppColors.slate500),
              ),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: _loading && _subData == null
              ? const Center(child: CircularProgressIndicator())
              : _buildBodyList(),
        ),
      );
    }

    return Material(
      color: AppColors.slate50,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        minChildSize: 0.55,
        maxChildSize: 0.96,
        builder: (_, scrollCtrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(color: AppColors.slate300, borderRadius: BorderRadius.circular(4)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.workspace_premium_rounded, color: AppColors.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Library Subscription & Seats',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.slate900),
                        ),
                        Text(
                          'First 10 members free forever • Upgrade anytime',
                          style: TextStyle(fontSize: 12, color: AppColors.slate500),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded, color: AppColors.slate600),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading && _subData == null
                  ? const Center(child: CircularProgressIndicator())
                  : _buildBodyList(scrollCtrl: scrollCtrl),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBodyList({ScrollController? scrollCtrl}) {
    final status = _subData?['status']?.toString() ?? 'FREE_TIER';
    final activeMembers = (_subData?['activeMembers'] as num?)?.toInt() ?? 0;
    final pendingInvites = (_subData?['pendingInvites'] as num?)?.toInt() ?? 0;
    final isUnlimited = _subData?['isUnlimited'] == true;
    final totalAllowed = (_subData?['totalAllowedMembers'] as num?)?.toInt() ?? 10;
    final paidExtraSeats = (_subData?['paidExtraSeats'] as num?)?.toInt() ?? 0;
    final planLabel = _subData?['planLabel']?.toString() ?? 'Free Tier (Up to 10 Members)';
    final autoRenew = _subData?['autoRenew'] == true;
    final expiresAt = _subData?['expiresAt']?.toString();
    final daysRem = (_subData?['daysRemaining'] as num?)?.toInt() ?? 0;
    final payments = (_subData?['payments'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? const [];

    return ListView(
      controller: scrollCtrl,
      padding: EdgeInsets.fromLTRB(20, widget.isFullPage ? 16 : 4, 20, 28),
      children: [
                        if (widget.triggerReason != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: AppColors.amber50,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.amber400),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.lock_open_rounded, color: AppColors.amber700, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    widget.triggerReason!,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.amber800,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // Current Plan Card
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.indigo950, AppColors.indigo900],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: status == 'ACTIVE' || status == 'TRIAL'
                                          ? AppColors.emerald500
                                          : AppColors.primary,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      status.replaceAll('_', ' '),
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    isUnlimited
                                        ? '$activeMembers / Unlimited'
                                        : '${activeMembers + pendingInvites} / $totalAllowed Slots',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                planLabel,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isUnlimited
                                    ? 'Unlimited member onboarding unlocked${expiresAt != null ? " • Valid till ${_formatIsoDate(expiresAt)} ($daysRem days left)" : ""}'
                                    : '10 Free + $paidExtraSeats Paid extra seats • $activeMembers active${pendingInvites > 0 ? ", $pendingInvites pending invite" : ""}',
                                style: const TextStyle(fontSize: 12, color: Colors.white70),
                              ),
                              if (autoRenew) ...[
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Auto-Debit Enabled (Monthly)',
                                      style: TextStyle(fontSize: 11.5, color: AppColors.emerald300, fontWeight: FontWeight.w700),
                                    ),
                                    TextButton(
                                      onPressed: _processingPayment ? null : _cancelAutopay,
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text(
                                        'Turn Off Auto-Debit',
                                        style: TextStyle(fontSize: 11.5, color: AppColors.rose400, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        const Text(
                          'Choose Subscription Plan',
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.slate900),
                        ),
                        const SizedBox(height: 10),

                        // Option 1: Per-Seat Add-on (Rs 10/seat, max 50)
                        _buildPlanCard(
                          planCode: 'SEAT_ADDON_1M',
                          title: 'Buy Extra Seats (Rs 10 / seat / mo)',
                          subtitle: 'Enter 1 to 50 extra seats • Monthly auto-renew plan',
                          priceText: 'Rs ${_enteredSeats.clamp(0, 50) * 10}/mo',
                          badge: 'Flexible',
                          badgeColor: AppColors.primary,
                          child: _selectedPlanCode == 'SEAT_ADDON_1M'
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _seatsCtrl,
                                            keyboardType: TextInputType.number,
                                            inputFormatters: [
                                              FilteringTextInputFormatter.digitsOnly,
                                              LengthLimitingTextInputFormatter(3),
                                            ],
                                            onChanged: (_) {
                                              setState(() => _errorText = null);
                                              if (_appliedCouponCode != null) _clearCoupon();
                                            },
                                            decoration: InputDecoration(
                                              labelText: 'No. of Extra Seats (1-50)',
                                              hintText: 'e.g. 5',
                                              isDense: true,
                                              filled: true,
                                              fillColor: Colors.white,
                                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                          decoration: BoxDecoration(
                                            color: AppColors.primaryLight,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            'Rs ${_enteredSeats.clamp(0, 50) * 10} / mo',
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w900,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [5, 10, 20, 30, 50].map((qty) {
                                        final selected = _enteredSeats == qty;
                                        return ChoiceChip(
                                          label: Text('$qty seats (Rs ${qty * 10})'),
                                          selected: selected,
                                          onSelected: (_) {
                                            _seatsCtrl.text = qty.toString();
                                            setState(() => _errorText = null);
                                            if (_appliedCouponCode != null) _applyCoupon();
                                          },
                                        );
                                      }).toList(),
                                    ),
                                    if (_isSeatsOver50) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: AppColors.emerald50,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: AppColors.emerald500),
                                        ),
                                        child: Row(
                                          children: [
                                            const Expanded(
                                              child: Text(
                                                'More than 50 seats? Save money with Unlimited Members at fixed Rs 499/month!',
                                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.emerald800),
                                              ),
                                            ),
                                            TextButton(
                                              onPressed: () => _selectPlan('UNLIMITED_1M'),
                                              child: const Text('Switch to Rs 499'),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                )
                              : null,
                        ),
                        const SizedBox(height: 10),

                        // Option 2: Unlimited Monthly (>50 seats) Rs 499/mo
                        _buildPlanCard(
                          planCode: 'UNLIMITED_1M',
                          title: 'Unlimited Seats (>50 Members)',
                          subtitle: 'Fixed monthly subscription • No member cap',
                          priceText: 'Rs 499/mo',
                          badge: 'Most Popular',
                          badgeColor: AppColors.emerald600,
                        ),
                        const SizedBox(height: 10),

                        // Option 3: 6-Month Offer (Pay 3000 get 7 months)
                        _buildPlanCard(
                          planCode: 'UNLIMITED_6M',
                          title: '6 Months + 1 Month Free (7 Months)',
                          subtitle: 'Pay Rs 3,000 once for 7 months Unlimited access',
                          priceText: 'Rs 3,000',
                          badge: '+1 Month Free',
                          badgeColor: AppColors.amber700,
                        ),
                        const SizedBox(height: 10),

                        // Option 4: 12-Month Offer (Pay 4800)
                        _buildPlanCard(
                          planCode: 'UNLIMITED_12M',
                          title: '12 Months Annual Unlimited',
                          subtitle: 'Only Rs 400/month • Full 1 year Unlimited access',
                          priceText: 'Rs 4,800',
                          badge: 'Save Rs 1,188',
                          badgeColor: AppColors.indigo800,
                        ),

                        // Auto-debit toggle for monthly plans
                        if (_selectedPlanCode == 'SEAT_ADDON_1M' || _selectedPlanCode == 'UNLIMITED_1M') ...[
                          const SizedBox(height: 12),
                          Material(
                            color: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: const BorderSide(color: AppColors.slate200),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: SwitchListTile.adaptive(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                              title: const Text(
                                'Auto-Debit Monthly Renewal',
                                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                              ),
                              subtitle: const Text(
                                'Automatically renew via Razorpay every 1 month',
                                style: TextStyle(fontSize: 11.5, color: AppColors.slate500),
                              ),
                              value: _enableAutoDebit,
                              activeThumbColor: AppColors.emerald600,
                              onChanged: (v) => setState(() => _enableAutoDebit = v),
                            ),
                          ),
                        ],

                        // Coupon Box
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.slate200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Have a Discount Coupon?',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.slate900),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _couponCtrl,
                                      textCapitalization: TextCapitalization.characters,
                                      decoration: InputDecoration(
                                        hintText: 'Enter coupon code (e.g. WELCOME20)',
                                        isDense: true,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (_appliedCouponCode != null)
                                    TextButton(
                                      onPressed: _clearCoupon,
                                      child: const Text('Remove', style: TextStyle(color: AppColors.rose600)),
                                    )
                                  else
                                    FilledButton(
                                      onPressed: _applyingCoupon ? null : _applyCoupon,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.slate900,
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                      ),
                                      child: Text(_applyingCoupon ? '...' : 'Apply'),
                                    ),
                                ],
                              ),
                              if (_couponMessage != null) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(Icons.check_circle, size: 16, color: AppColors.emerald600),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        _couponMessage!,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.emerald700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),

                        // Price Summary Box
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
                          ),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Plan Subtotal', style: TextStyle(fontSize: 13, color: AppColors.slate700)),
                                  Text('Rs ${_basePrice.toStringAsFixed(0)}',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                ],
                              ),
                              if ((_couponDiscountAmount ?? 0) > 0) ...[
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('Coupon ($_appliedCouponCode)',
                                        style: const TextStyle(fontSize: 13, color: AppColors.emerald700)),
                                    Text('- Rs ${(_couponDiscountAmount ?? 0).toStringAsFixed(0)}',
                                        style: const TextStyle(
                                            fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.emerald700)),
                                  ],
                                ),
                              ],
                              const Divider(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text('Total Payable',
                                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.slate900)),
                                  Text(
                                    'Rs ${_payablePrice.toStringAsFixed(0)}',
                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primary),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        if (_errorText != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.rose50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.rose500),
                            ),
                            child: Text(
                              _errorText!,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.rose700),
                            ),
                          ),
                        ],

                        const SizedBox(height: 16),
                        CustomButton(
                          label: _processingPayment
                              ? 'Connecting to Razorpay...'
                              : _payablePrice == 0
                                  ? 'Activate Free With Coupon'
                                  : 'Pay Rs ${_payablePrice.toStringAsFixed(0)} via Razorpay',
                          leading: _processingPayment
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.lock_open_rounded, size: 18),
                          onPressed: _processingPayment || _isSeatsOver50 ? null : _startCheckout,
                        ),

                        // Recent Subscription Payment History
                        if (payments.isNotEmpty) ...[
                          const SizedBox(height: 22),
                          const Text(
                            'Subscription Payment History',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.slate900),
                          ),
                          const SizedBox(height: 8),
                          ...payments.take(6).map((p) {
                            final st = p['status']?.toString() ?? '';
                            final amt = (p['finalAmount'] as num?) ?? 0;
                            final isPaid = st == 'PAID';
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.slate200),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isPaid ? Icons.check_circle_rounded : Icons.schedule_rounded,
                                    color: isPaid ? AppColors.emerald600 : AppColors.amber600,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p['planLabel']?.toString() ?? 'Subscription',
                                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                        ),
                                        Text(
                                          '${_formatIsoDate(p['paidAt']?.toString() ?? p['createdAt']?.toString())} • ${p['paymentMethod'] ?? p['orderType']}',
                                          style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        'Rs ${amt.toStringAsFixed(0)}',
                                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                                      ),
                                      Text(
                                        st,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: isPaid ? AppColors.emerald700 : AppColors.amber700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ],
                    );
  }

  Widget _buildPlanCard({
    required String planCode,
    required String title,
    required String subtitle,
    required String priceText,
    required String badge,
    required Color badgeColor,
    Widget? child,
  }) {
    final selected = _selectedPlanCode == planCode;
    return InkWell(
      onTap: () => _selectPlan(planCode),
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.slate200,
            width: selected ? 2 : 1,
          ),
          boxShadow: selected
              ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 4))]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: selected ? AppColors.primary : AppColors.slate400,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.slate900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              badge,
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: badgeColor),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.slate500),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  priceText,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.primary),
                ),
              ],
            ),
            if (child != null) child,
          ],
        ),
      ),
    );
  }
}

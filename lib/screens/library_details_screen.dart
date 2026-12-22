import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/library_business_model.dart';
import '../models/library_facilities.dart';
import '../models/library_plan.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/safe_url.dart';
import '../utils/clipboard_helper.dart';

/// Full Google Maps Business Profile screen for Library (Student View & Public View)
class LibraryDetailsScreen extends StatefulWidget {
  final String? libraryId;
  final LibraryBusinessModel? initialData;
  final List<dynamic>? initialSeats;
  final List<LibraryPlanItem>? initialPlans;
  final bool isOwnerPreview;

  const LibraryDetailsScreen({
    super.key,
    this.libraryId,
    this.initialData,
    this.initialSeats,
    this.initialPlans,
    this.isOwnerPreview = false,
  });

  @override
  State<LibraryDetailsScreen> createState() => _LibraryDetailsScreenState();
}

class _LibraryDetailsScreenState extends State<LibraryDetailsScreen> {
  late LibraryBusinessModel _library;
  bool _isLoading = false;
  String? _errorMessage;
  int _currentPhotoIndex = 0;
  final PageController _pageController = PageController();

  // Live Seat Availability & Floor Status
  bool _isLoadingSeats = false;
  Map<String, dynamic>? _seatsSummary;
  List<dynamic> _seatsList = [];
  Map<String, dynamic>? _selectedSeatForDetails;
  bool _showAllSeats = false;

  // Active Library Plans & Shifts from Backend
  bool _isLoadingPlans = false;
  List<LibraryPlanItem> _libraryPlans = [];

  String? _resolvePhotoUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      final host = ApiConfig.baseUrl.replaceAll('/api/v1', '');
      return '$host$trimmed';
    }
    return trimmed;
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialPlans != null && widget.initialPlans!.isNotEmpty) {
      _libraryPlans = List.from(widget.initialPlans!);
    }
    if (widget.initialSeats != null && widget.initialSeats!.isNotEmpty) {
      _seatsList = List.from(widget.initialSeats!);
      int occ = 0;
      int res = 0;
      int ava = 0;
      for (final s in _seatsList) {
        final st = (s is Map ? s['status'] : '')?.toString().toLowerCase() ?? '';
        if (st.contains('occupied')) {
          occ++;
        } else if (st.contains('reserved')) {
          res++;
        } else {
          ava++;
        }
      }
      _seatsSummary = {
        'totalSeats': _seatsList.length,
        'availableSeats': ava,
        'occupiedSeats': occ,
        'reservedSeats': res,
        'seats': _seatsList,
      };
    }
    if (widget.initialData != null) {
      _library = widget.initialData!;
    } else {
      _library = LibraryBusinessModel(
        id: widget.libraryId ?? '',
        name: '',
        address: '',
        city: '',
        totalSeats: 0,
      );
    }

    if (widget.libraryId != null && widget.libraryId!.isNotEmpty) {
      _fetchLibraryDetails();
      _fetchSeatAvailability(widget.libraryId!);
      _fetchLibraryPlans(widget.libraryId!);
    } else if (widget.initialData != null && widget.initialData!.id.isNotEmpty && widget.initialData!.id != 'default') {
      _fetchSeatAvailability(widget.initialData!.id);
      _fetchLibraryPlans(widget.initialData!.id);
    }
  }

  Future<void> _fetchLibraryPlans(String libId) async {
    if (libId.isEmpty || libId == 'default') return;
    setState(() => _isLoadingPlans = true);
    try {
      final res = await ApiService.getLibraryPlans(libId);
      if (res.success && res.data != null && mounted) {
        setState(() {
          _libraryPlans = res.data!.map((m) => LibraryPlanItem.fromJson(m)).toList();
          _isLoadingPlans = false;
        });
      } else if (mounted) {
        setState(() => _isLoadingPlans = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingPlans = false);
    }
  }

  Future<void> _fetchSeatAvailability(String libId) async {
    if (libId.isEmpty || libId == 'default') return;
    setState(() => _isLoadingSeats = true);
    try {
      final res = await ApiService.getLibrarySeats(libId);
      if (res.success && res.data != null && mounted) {
        setState(() {
          _seatsSummary = res.data!;
          _seatsList = (res.data!['seats'] as List?) ?? [];
          _isLoadingSeats = false;
        });
      } else if (mounted) {
        setState(() => _isLoadingSeats = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingSeats = false);
    }
  }

  Future<void> _fetchLibraryDetails() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.getPublicLibraryDetails(widget.libraryId!);
      if (res.success && res.data != null && mounted) {
        final libJson = res.data!['library'] as Map<String, dynamic>? ?? res.data!;
        setState(() {
          _library = LibraryBusinessModel.fromJson(libJson);
          _isLoading = false;
        });
        _fetchSeatAvailability(_library.id);
        _fetchLibraryPlans(_library.id);
      } else if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = res.message;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _launchUrlString(String? url, {String? fallbackScheme}) async {
    if (url == null || url.trim().isEmpty) {
      _showToast('Link not available', 'The library owner has not configured this link yet.');
      return;
    }
    String target = url.trim();
    if (fallbackScheme != null && !target.startsWith('http://') && !target.startsWith('https://')) {
      target = '$fallbackScheme$target';
    }

    // Links come from owner-entered data: only launch allow-listed schemes.
    final uri = SafeUrl.parseLaunchable(target);
    if (uri == null) {
      _showToast('Could not open link', 'This link is not valid.');
      return;
    }
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri);
      }
    } catch (_) {
      _showToast('Could not open link', 'No app available to open this link.');
    }
  }

  void _openGoogleMaps() {
    if (_library.googleMapsUrl != null && _library.googleMapsUrl!.trim().isNotEmpty) {
      _launchUrlString(_library.googleMapsUrl!);
    } else {
      final q = Uri.encodeComponent('${_library.name}, ${_library.address}, ${_library.city}');
      _launchUrlString('https://www.google.com/maps/search/?api=1&query=$q');
    }
  }

  void _callPhone() {
    final phone = _library.contactPhone?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (phone.isNotEmpty) {
      _launchUrlString('tel:+$phone');
    } else {
      _showToast('Phone number unavailable', 'Contact number has not been provided.');
    }
  }

  void _openWhatsApp() {
    String wa = _library.whatsappNumber?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (wa.isEmpty) {
      wa = _library.contactPhone?.replaceAll(RegExp(r'\D'), '') ?? '';
    }
    if (wa.length == 10) wa = '91$wa';

    if (wa.isNotEmpty) {
      final text = Uri.encodeComponent('Hi ${_library.name}, I am interested in joining your library.');
      _launchUrlString('https://wa.me/$wa?text=$text');
    } else {
      _showToast('WhatsApp unavailable', 'WhatsApp number has not been provided.');
    }
  }

  Future<void> _openRequestJoinModal({int? preselectedSeatNumber}) async {
    final libId = _library.id.isNotEmpty ? _library.id : (widget.libraryId ?? '');
    if (libId.isEmpty || libId == 'default') {
      _showToast('Unavailable', 'Library ID missing for admission request.');
      return;
    }

    final activePlans = _libraryPlans.where((p) => p.isActive).toList();
    LibraryPlanItem? selectedPlan = activePlans.isNotEmpty ? activePlans.first : null;
    String selectedDuration = '1m';
    final availableSeatNums = <int>[];
    for (final s in _seatsList) {
      if (s is Map) {
        final st = s['status']?.toString().toLowerCase() ?? '';
        final numVal = (s['seatNumber'] as num?)?.toInt();
        if (numVal != null && numVal > 0 && !st.contains('occupied') && !st.contains('reserved')) {
          availableSeatNums.add(numVal);
        }
      }
    }
    int? chosenSeat = preselectedSeatNumber;
    if (chosenSeat == null && _selectedSeatForDetails != null) {
      final selSt = _selectedSeatForDetails!['status']?.toString().toLowerCase() ?? '';
      final selNum = (_selectedSeatForDetails!['seatNumber'] as num?)?.toInt();
      if (selNum != null && !selSt.contains('occupied') && !selSt.contains('reserved')) {
        chosenSeat = selNum;
      }
    }
    bool submitting = false;
    String? errorMsg;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) {
          final feeVal = selectedPlan != null
              ? selectedPlan!.feeForDuration(selectedDuration).toInt()
              : _library.monthlyPrice.toInt();

          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              24 + MediaQuery.viewInsetsOf(modalCtx).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.slate300,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.event_seat_rounded, color: AppColors.primary, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Request Seat / Admission',
                              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: AppColors.slate900),
                            ),
                            Text(
                              _library.displayName,
                              style: const TextStyle(fontSize: 12, color: AppColors.slate500, fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: submitting ? null : () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, color: AppColors.slate500),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  if (activePlans.isNotEmpty) ...[
                    const Text(
                      'CHOOSE SHIFT / PLAN',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppColors.slate500, letterSpacing: 0.7),
                    ),
                    const SizedBox(height: 8),
                    ...activePlans.map((p) {
                      final isSel = selectedPlan?.id == p.id;
                      return GestureDetector(
                        onTap: submitting
                            ? null
                            : () => setModalState(() {
                                  selectedPlan = p;
                                  if (!p.availableDurations.contains(selectedDuration)) {
                                    selectedDuration = '1m';
                                  }
                                }),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isSel ? AppColors.primaryLight : AppColors.slate50,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: isSel ? AppColors.primary : AppColors.slate200, width: isSel ? 1.5 : 1),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSel ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                                size: 18,
                                color: isSel ? AppColors.primary : AppColors.slate400,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(p.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.slate900)),
                                    Text(p.shiftTiming, style: const TextStyle(fontSize: 11, color: AppColors.slate600)),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '₹${p.price1m.toInt()}/mo',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.primary),
                                  ),
                                  if (p.has3mPlan)
                                    Text(
                                      '3M: ₹${p.effectiveMonthlyFor('3m').round()}/mo${p.discountPercentFor('3m') > 0 ? " (-${p.discountPercentFor('3m')}%)" : ""}',
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.emerald700),
                                    ),
                                  if (p.has6mPlan)
                                    Text(
                                      '6M: ₹${p.effectiveMonthlyFor('6m').round()}/mo${p.discountPercentFor('6m') > 0 ? " (-${p.discountPercentFor('6m')}%)" : ""}',
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.emerald700),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.amber50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.amber200),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.local_offer_outlined, size: 14, color: AppColors.amber800),
                          SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'For more offers & multi-month packages, please contact the library.',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.amber800),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  const Text(
                    'DURATION',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppColors.slate500, letterSpacing: 0.7),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var i = 0; i < (selectedPlan?.availableDurations ?? const ['1m']).length; i++) ...[
                        Builder(
                          builder: (_) {
                            final durations = selectedPlan?.availableDurations ?? const ['1m'];
                            final code = durations[i];
                            final isSel = selectedDuration == code;
                            final perMo = selectedPlan != null
                                ? selectedPlan!.effectiveMonthlyFor(code).round()
                                : _library.monthlyPrice.toInt();
                            final discPct = code == '1m' ? 0 : (selectedPlan?.discountPercentFor(code) ?? 0);
                            return Expanded(
                              child: GestureDetector(
                                onTap: submitting ? null : () => setModalState(() => selectedDuration = code),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                                  decoration: BoxDecoration(
                                    color: isSel ? AppColors.primary : AppColors.slate50,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSel ? AppColors.primary : AppColors.slate200,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        code == '1m' ? '1 Month' : (code == '3m' ? '3 Months' : '6 Months'),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: isSel ? Colors.white : AppColors.slate700,
                                        ),
                                      ),
                                      if (perMo > 0) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          '₹$perMo/mo${discPct > 0 ? " (-$discPct%)" : ""}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: isSel ? Colors.white70 : AppColors.emerald700,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        if (i < (selectedPlan?.availableDurations ?? const ['1m']).length - 1) const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),

                  const Text(
                    'PREFERRED SEAT (OPTIONAL)',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppColors.slate500, letterSpacing: 0.7),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: AppColors.slate50,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.slate200),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int?>(
                        value: (chosenSeat != null && availableSeatNums.contains(chosenSeat)) ? chosenSeat : null,
                        isExpanded: true,
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('Any Available Desk (Owner assigns)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                          ),
                          ...availableSeatNums.map((n) => DropdownMenuItem<int?>(
                                value: n,
                                child: Text('Seat #$n (Vacant)', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                              )),
                        ],
                        onChanged: submitting ? null : (val) => setModalState(() => chosenSeat = val),
                      ),
                    ),
                  ),
                  if (feeVal > 0) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.emerald50,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.emerald200),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Estimated Plan Fee',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.emerald800),
                              ),
                              if (selectedPlan != null && selectedDuration != '1m')
                                Text(
                                  '₹${selectedPlan!.effectiveMonthlyFor(selectedDuration).round()}/mo${selectedPlan!.discountPercentFor(selectedDuration) > 0 ? " (${selectedPlan!.discountPercentFor(selectedDuration)}% off)" : ""}',
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.emerald700),
                                ),
                            ],
                          ),
                          Text(
                            '₹$feeVal',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.emerald700),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (errorMsg != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorMsg!,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.rose600),
                    ),
                  ],
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: submitting
                        ? null
                        : () async {
                            setModalState(() {
                              submitting = true;
                              errorMsg = null;
                            });
                            final res = await ApiService.studentRequestLibraryJoin(
                              libraryId: libId,
                              seatNumber: chosenSeat,
                              planId: selectedPlan?.id,
                              planName: selectedPlan?.name,
                              shiftTiming: selectedPlan?.shiftTiming ?? (_library.timing.isNotEmpty ? _library.timing : null),
                              durationType: selectedDuration,
                            );
                            if (!ctx.mounted) return;
                            setModalState(() => submitting = false);
                            if (res.success) {
                              Navigator.pop(ctx);
                              _showToast(
                                'Request Sent!',
                                res.message ?? 'Library owner will review and confirm your desk shortly.',
                              );
                            } else {
                              setModalState(() {
                                errorMsg = res.message ?? 'Could not send request. Please try again.';
                              });
                            }
                          },
                    icon: submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(
                      submitting ? 'Sending Request...' : 'Send Admission Request',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _shareLibrary() {
    _showShareModal();
  }

  void _showShareModal() {
    final info = '${_library.displayName}\n'
        '📍 Address: ${_library.address}\n'
        '${_library.timing.trim().isNotEmpty || _library.operatingDays.trim().isNotEmpty ? "⏰ Timings: ${_library.timing.trim().isNotEmpty ? _library.timing.trim() : "N/A"}${_library.operatingDays.trim().isNotEmpty ? " (${_library.operatingDays.trim()})" : ""}\n" : ""}'
        '📞 Phone: ${_library.contactPhone ?? "Available on JodoLibrary"}\n'
        '${_library.whatsappNumber != null && _library.whatsappNumber!.isNotEmpty ? "💬 WhatsApp: ${_library.whatsappNumber}\n" : ""}'
        '${_library.googleMapsUrl != null && _library.googleMapsUrl!.isNotEmpty ? "🗺️ Maps: ${_library.googleMapsUrl}\n" : ""}'
        '🚀 Discover & Book seats on JodoLibrary: https://jodolibrary.com';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.slate300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Share Library',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: AppColors.slate900,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: AppColors.slate500),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Text(
                'Share library details and address directly with friends or students.',
                style: TextStyle(fontSize: 13, color: AppColors.slate500),
              ),
              const SizedBox(height: 24),
              // App Icons Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  // WhatsApp
                  _buildShareAppTarget(
                    icon: Icons.chat_bubble_rounded,
                    label: 'WhatsApp',
                    color: const Color(0xFF25D366),
                    onTap: () {
                      Navigator.pop(ctx);
                      final encoded = Uri.encodeComponent(info);
                      _launchUrlString('whatsapp://send?text=$encoded', fallbackScheme: 'https://wa.me/?text=$encoded');
                    },
                  ),
                  // Messages (SMS)
                  _buildShareAppTarget(
                    icon: Icons.sms_rounded,
                    label: 'Messages',
                    color: AppColors.orange500,
                    onTap: () {
                      Navigator.pop(ctx);
                      final encoded = Uri.encodeComponent(info);
                      _launchUrlString('sms:?body=$encoded');
                    },
                  ),
                  // Copy Link / Text
                  _buildShareAppTarget(
                    icon: Icons.copy_rounded,
                    label: 'Copy Details',
                    color: AppColors.primary,
                    onTap: () {
                      Navigator.pop(ctx);
                      Clipboard.setData(ClipboardData(text: info));
                      _showToast('Copied to Clipboard', 'Library details copied and ready to share!');
                    },
                  ),
                  // More Apps (System Chooser)
                  _buildShareAppTarget(
                    icon: Icons.share_rounded,
                    label: 'More Apps',
                    color: AppColors.indigo950,
                    onTap: () async {
                      Navigator.pop(ctx);
                      try {
                        const channel = MethodChannel('com.jodo.library/app_install');
                        await channel.invokeMethod('shareText', {
                          'text': info,
                          'title': 'Share ${_library.displayName}',
                        });
                      } catch (_) {
                        Clipboard.setData(ClipboardData(text: info));
                        _showToast('Copied to Clipboard', 'Library details copied!');
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 22),
              // Quick Preview card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.slate50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.local_library_rounded, color: AppColors.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _library.displayName,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.slate900,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _library.address,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.slate500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildShareAppTarget({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.35), width: 1.5),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.slate800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showToast(String title, String subtitle) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            Text(subtitle, style: const TextStyle(fontSize: 11)),
          ],
        ),
        backgroundColor: AppColors.slate900,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _openFullScreenPhoto(int initialIndex) {
    if (_library.photos.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
            title: Text(
              '${_library.name} Photos (${initialIndex + 1}/${_library.photos.length})',
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
          ),
          body: PageView.builder(
            itemCount: _library.photos.length,
            controller: PageController(initialPage: initialIndex),
            itemBuilder: (context, idx) {
              return InteractiveViewer(
                child: Center(
                  child: Image.network(
                    _resolvePhotoUrl(_library.photos[idx]) ?? _library.photos[idx],
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Center(
                      child: Icon(Icons.broken_image_rounded, color: Colors.white54, size: 48),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photos = _library.photos;

    return Scaffold(
      backgroundColor: AppColors.slate50,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                // 1. Hero Image App Bar / Carousel (Auto-adjust aspect ratio)
                SliverAppBar(
                  expandedHeight: 280,
                  pinned: true,
                  backgroundColor: AppColors.indigo950,
                  leading: Padding(
                    padding: const EdgeInsets.all(8),
                    child: CircleAvatar(
                      backgroundColor: Colors.black.withValues(alpha: 0.5),
                      child: IconButton(
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                  flexibleSpace: FlexibleSpaceBar(
                    background: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (photos.isEmpty)
                          Container(
                            color: AppColors.indigo950,
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.local_library_rounded, size: 56, color: AppColors.indigo300),
                                SizedBox(height: 10),
                                Text(
                                  'No photos uploaded by owner yet',
                                  style: TextStyle(
                                    color: AppColors.indigo200,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          // Page View Image Carousel
                          PageView.builder(
                            controller: _pageController,
                            physics: const BouncingScrollPhysics(),
                            itemCount: photos.length,
                            onPageChanged: (idx) => setState(() => _currentPhotoIndex = idx),
                            itemBuilder: (context, idx) {
                              return GestureDetector(
                                onTap: () => _openFullScreenPhoto(idx),
                                child: Hero(
                                  tag: 'lib_photo_$idx',
                                  child: Image.network(
                                    _resolvePhotoUrl(photos[idx]) ?? photos[idx],
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    errorBuilder: (_, __, ___) => Container(
                                      color: AppColors.slate900,
                                      child: const Center(
                                        child: Icon(Icons.image_not_supported_rounded, color: Colors.white54, size: 48),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),

                        // Gradient protection overlay - wrapped in IgnorePointer to allow horizontal swipe
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black.withValues(alpha: 0.4),
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.75),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Left & Right Carousel Slide Arrows
                        if (photos.length > 1) ...[
                          Positioned(
                            left: 10,
                            top: 0,
                            bottom: 0,
                            child: Center(
                              child: GestureDetector(
                                onTap: () {
                                  if (_currentPhotoIndex > 0) {
                                    _pageController.previousPage(
                                      duration: const Duration(milliseconds: 300),
                                      curve: Curves.easeInOut,
                                    );
                                  }
                                },
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.4),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                  ),
                                  child: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 24),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 10,
                            top: 0,
                            bottom: 0,
                            child: Center(
                              child: GestureDetector(
                                onTap: () {
                                  if (_currentPhotoIndex < photos.length - 1) {
                                    _pageController.nextPage(
                                      duration: const Duration(milliseconds: 300),
                                      curve: Curves.easeInOut,
                                    );
                                  }
                                },
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.4),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                  ),
                                  child: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 24),
                                ),
                              ),
                            ),
                          ),
                        ],

                        // Photo Counter Badge (e.g. 1/5)
                        Positioned(
                          right: 16,
                          bottom: 16,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.photo_library_rounded, size: 14, color: Colors.white),
                                const SizedBox(width: 6),
                                Text(
                                  '${_currentPhotoIndex + 1}/${photos.length} Photos',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Carousel Dots Indicator
                        if (photos.length > 1)
                          Positioned(
                            left: 16,
                            bottom: 16,
                            child: Row(
                              children: List.generate(
                                photos.length,
                                (i) => AnimatedContainer(
                                  duration: const Duration(milliseconds: 250),
                                  margin: const EdgeInsets.symmetric(horizontal: 3),
                                  width: _currentPhotoIndex == i ? 18 : 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: _currentPhotoIndex == i ? Colors.white : Colors.white.withValues(alpha: 0.4),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // 2. Main Content Body
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_errorMessage != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.rose50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.rose100),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.info_outline, color: AppColors.rose600, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(color: AppColors.rose600, fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        // Header Card: Name, Branch & Operational Badges
                        _buildHeaderCard(),

                        const SizedBox(height: 14),

                        // Google Maps Style Action Bar (Directions, Call, WhatsApp, Website, Share)
                        _buildGoogleActionPills(),

                        const SizedBox(height: 16),

                        // Operating Timings & Schedule
                        _buildTimingsCard(),

                        const SizedBox(height: 16),

                        // Facilities & Amenities (20+ List from 24sevenlibrary)
                        _buildFacilitiesSection(),

                        const SizedBox(height: 16),

                        // Location & Google Maps Navigation Card
                        _buildLocationCard(),

                        const SizedBox(height: 16),

                        // Business Contact & Social Links
                        _buildContactCard(),

                        const SizedBox(height: 16),

                        // Pricing & Seat Availability
                        _buildPricingCard(),
                      ],
                    ),
                  ),
                ),
              ],
            ),

      // Bottom Sticky Booking / Contact Bar
      bottomSheet: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: Builder(
                  builder: (_) {
                    final activePlanPrices = _libraryPlans
                        .where((p) => p.isActive && p.price1m > 0)
                        .map((p) => p.price1m.toInt())
                        .toList();
                    final startingPrice = _library.monthlyPrice > 0
                        ? _library.monthlyPrice.toInt()
                        : (activePlanPrices.isNotEmpty ? activePlanPrices.reduce((a, b) => a < b ? a : b) : 0);

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'STARTING FROM',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate400,
                            letterSpacing: 0.5,
                          ),
                        ),
                        Row(
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                startingPrice > 0 ? '₹$startingPrice' : 'Ask Owner',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            if (startingPrice > 0)
                              const Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    ' / month',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.slate500,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _openRequestJoinModal(),
                        icon: const Icon(Icons.event_seat_rounded, size: 16),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Request Seat'),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'Enquire on WhatsApp',
                      child: InkWell(
                        onTap: _openWhatsApp,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          height: 46,
                          width: 46,
                          decoration: BoxDecoration(
                            color: AppColors.secondaryDark,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.chat_bubble_rounded, color: Colors.white, size: 19),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _library.displayName,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                        color: AppColors.slate900,
                        letterSpacing: -0.4,
                      ),
                    ),
                    if (_library.area != null && _library.area!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.location_on, size: 14, color: AppColors.primary),
                          const SizedBox(width: 4),
                          Text(
                            '${_library.area}, ${_library.city}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.slate600,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.slate100),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildOperationalStatusBadge(),
              if (_library.timing.trim().isNotEmpty)
                _buildBadge(
                  icon: Icons.access_time_filled_rounded,
                  text: _library.timing,
                  bgColor: AppColors.primaryLight,
                  textColor: AppColors.primary,
                ),
              if (_library.operatingDays.trim().isNotEmpty)
                _buildBadge(
                  icon: Icons.event_available_rounded,
                  text: _library.operatingDays,
                  bgColor: AppColors.slate100,
                  textColor: AppColors.slate700,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOperationalStatusBadge() {
    final availableSeats = _seatsSummary?['availableSeats'] as int?;
    if (availableSeats != null && availableSeats > 0) {
      return _buildBadge(
        icon: Icons.how_to_reg_rounded,
        text: 'Direct Admission Open ($availableSeats Vacant)',
        bgColor: AppColors.emerald50,
        textColor: AppColors.emerald700,
      );
    } else if (availableSeats != null && availableSeats == 0 && (_seatsSummary?['totalSeats'] as int? ?? 0) > 0) {
      return _buildBadge(
        icon: Icons.event_seat_rounded,
        text: 'Full Capacity',
        bgColor: AppColors.amber50,
        textColor: AppColors.amber800,
      );
    } else if (_library.totalSeats > 0) {
      return _buildBadge(
        icon: Icons.how_to_reg_rounded,
        text: 'Admissions Open (${_library.totalSeats} Desks)',
        bgColor: AppColors.emerald50,
        textColor: AppColors.emerald700,
      );
    }
    return _buildBadge(
      icon: Icons.local_library_rounded,
      text: 'Active JodoLibrary Hub',
      bgColor: AppColors.emerald50,
      textColor: AppColors.emerald700,
    );
  }

  Widget _buildBadge({
    required IconData icon,
    required String text,
    required Color bgColor,
    required Color textColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: textColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGoogleActionPills() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildActionPill(
            icon: Icons.directions_rounded,
            label: 'Directions',
            color: AppColors.primary,
            isPrimary: true,
            onTap: _openGoogleMaps,
          ),
          const SizedBox(width: 10),
          _buildActionPill(
            icon: Icons.phone_rounded,
            label: 'Call',
            color: AppColors.slate700,
            onTap: _callPhone,
          ),
          const SizedBox(width: 10),
          _buildActionPill(
            icon: Icons.chat_bubble_outline_rounded,
            label: 'WhatsApp',
            color: AppColors.secondaryDark,
            onTap: _openWhatsApp,
          ),
          const SizedBox(width: 10),
          _buildActionPill(
            icon: Icons.share_rounded,
            label: 'Share',
            color: AppColors.slate700,
            onTap: _shareLibrary,
          ),
        ],
      ),
    );
  }

  Widget _buildActionPill({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isPrimary ? color : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: isPrimary ? color : AppColors.slate200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: isPrimary ? Colors.white : color),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: isPrimary ? Colors.white : AppColors.slate800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimingsCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.schedule_rounded, color: AppColors.primary, size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Operating Hours & Schedule',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildInfoTile(
                  title: 'Daily Timing',
                  subtitle: _library.timing.trim().isNotEmpty ? _library.timing : 'Not specified',
                  icon: Icons.access_time_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildInfoTile(
                  title: 'Operating Days',
                  subtitle: _library.operatingDays.trim().isNotEmpty ? _library.operatingDays : 'Not specified',
                  icon: Icons.calendar_month_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoTile({
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: AppColors.slate500),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.slate900,
            ),
          ),
        ],
      ),
    );
  }

  String _getShortFacilityName(String fullName) {
    if (fullName.contains('Wi-Fi')) return '5G Wi-Fi';
    if (fullName.contains('Air-Conditioned')) return 'Full AC';
    if (fullName.contains('RO')) return 'RO Water';
    if (fullName.contains('Power Backup')) return 'Power Backup';
    if (fullName.contains('Lockers')) return 'Lockers';
    if (fullName.contains('Chairs')) return 'Comfort Chairs';
    if (fullName.contains('Charging')) return 'Charging Port';
    if (fullName.contains('CCTV')) return '24×7 CCTV';
    if (fullName.contains('Biometric')) return 'Biometric Access';
    if (fullName.contains('24/7') || fullName.contains('Open 24')) return 'Open 24/7';
    if (fullName.contains('Silent')) return 'Silent Zone';
    if (fullName.contains('Dining')) return 'Cafeteria';
    if (fullName.contains('Newspaper')) return 'Daily News';
    if (fullName.contains('Parking')) return 'Safe Parking';
    if (fullName.contains('Washroom')) return 'Clean Restroom';
    if (fullName.contains('Discussion')) return 'Discussion Room';
    return fullName.split(' ').take(2).join(' ');
  }

  void _showAllFacilitiesModal(List<LibraryFacility> allFacs) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.75,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.slate300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Provided Facilities',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${allFacs.length} Amenities Configured for Students',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: AppColors.slate500),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Divider(height: 20),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: allFacs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 56),
                  itemBuilder: (context, idx) {
                    final fac = allFacs[idx];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                      leading: Container(
                        width: 42,
                        height: 42,
                        decoration: const BoxDecoration(
                          color: AppColors.primaryLight,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(fac.icon, size: 20, color: AppColors.primary),
                      ),
                      title: Text(
                        fac.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: AppColors.slate900,
                        ),
                      ),
                      subtitle: Text(
                        fac.description,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.slate500,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.emerald500,
                        size: 20,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.slate300),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text(
                    'Close',
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.slate700),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFacilitiesSection() {
    final activeAmenities = _library.amenities;
    final facilities = activeAmenities.isNotEmpty
        ? activeAmenities
            .map((id) => LibraryFacilitiesCatalog.findById(id) ?? LibraryFacility(
                  id: id,
                  name: LibraryFacilitiesCatalog.getName(id),
                  description: 'Amenity provided by library',
                  icon: Icons.check_circle_outline_rounded,
                  category: 'General',
                ))
            .toList()
        : <LibraryFacility>[];

    final displayFacs = facilities.length > 8 ? facilities.take(8).toList() : facilities;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: const [
                    Icon(Icons.stars_rounded, color: AppColors.orange500, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Facilities & Amenities',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${facilities.length} Amenities',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Premium student-first study amenities configured by the library owner.',
            style: TextStyle(fontSize: 12, color: AppColors.slate500),
          ),
          const SizedBox(height: 18),
          if (facilities.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  'No specific amenities listed yet by the library owner.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.slate500,
                  ),
                ),
              ),
            )
          else ...[
            // 4-Column Grid with Circular Icon at Top and Label Directly Below
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: displayFacs.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 14,
                crossAxisSpacing: 8,
                mainAxisExtent: 82,
              ),
              itemBuilder: (context, idx) {
                final fac = displayFacs[idx];
                return InkWell(
                  onTap: () => _showAllFacilitiesModal(facilities),
                  borderRadius: BorderRadius.circular(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            width: 1.5,
                          ),
                        ),
                        child: Icon(fac.icon, size: 22, color: AppColors.primary),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _getShortFacilityName(fac.name),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.slate800,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            if (facilities.length > 8) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => _showAllFacilitiesModal(facilities),
                icon: const Icon(Icons.grid_view_rounded, size: 16),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('View All Available Facilities (${facilities.length})'),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(color: AppColors.primary.withValues(alpha: 0.3)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  minimumSize: const Size(double.infinity, 44),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildLocationCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.location_on_rounded, color: AppColors.primary, size: 20),
              SizedBox(width: 8),
              Text(
                'Location & Address',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.slate50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.place_outlined, color: AppColors.slate500, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _library.address,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: AppColors.slate800,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => ClipboardHelper.copy(context, _library.address, label: 'Address'),
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.copy_rounded, size: 16, color: AppColors.slate400),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactCard() {
    final hasEmail = _library.contactEmail != null && _library.contactEmail!.isNotEmpty;
    final hasWebsite = _library.websiteUrl != null && _library.websiteUrl!.isNotEmpty;
    final hasInstagram = _library.instagramUrl != null && _library.instagramUrl!.isNotEmpty;
    final hasFacebook = _library.facebookUrl != null && _library.facebookUrl!.isNotEmpty;
    final hasYoutube = _library.youtubeUrl != null && _library.youtubeUrl!.isNotEmpty;
    final hasPhone = _library.contactPhone != null && _library.contactPhone!.isNotEmpty;
    final hasWhatsapp = _library.whatsappNumber != null && _library.whatsappNumber!.isNotEmpty;

    if (!hasEmail && !hasWebsite && !hasInstagram && !hasFacebook && !hasYoutube && !hasPhone && !hasWhatsapp) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.contact_mail_rounded, color: AppColors.primary, size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Business & Social Contact',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Contact details: Email, Website, Instagram, Facebook, YouTube
          if (hasEmail)
            _buildContactRow(
              icon: Icons.mail_rounded,
              title: 'Email Address',
              value: _library.contactEmail!,
              onTap: () => _launchUrlString(_library.contactEmail, fallbackScheme: 'mailto:'),
            ),
          if (hasWebsite)
            _buildContactRow(
              icon: Icons.language_rounded,
              title: 'Official Website',
              value: _library.websiteUrl!,
              onTap: () => _launchUrlString(_library.websiteUrl),
            ),
          if (hasInstagram)
            _buildContactRow(
              icon: Icons.camera_alt_rounded,
              title: 'Instagram',
              value: _library.instagramUrl!,
              onTap: () => _launchUrlString(_library.instagramUrl),
            ),
          if (hasFacebook)
            _buildContactRow(
              icon: Icons.facebook_rounded,
              title: 'Facebook Page',
              value: _library.facebookUrl!,
              onTap: () => _launchUrlString(_library.facebookUrl),
            ),
          if (hasYoutube)
            _buildContactRow(
              icon: Icons.video_collection_rounded,
              title: 'YouTube Channel',
              value: _library.youtubeUrl!,
              onTap: () => _launchUrlString(_library.youtubeUrl),
            ),
          if (hasPhone || hasWhatsapp) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.slate50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.support_agent_rounded, size: 18, color: AppColors.slate600),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Direct Line: ${hasPhone ? _library.contactPhone : _library.whatsappNumber}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.slate700,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      final contact = hasPhone ? _library.contactPhone : _library.whatsappNumber;
                      if (contact != null) {
                        ClipboardHelper.copy(context, contact, label: 'Contact number');
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.copy_rounded, size: 16, color: AppColors.slate400),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildContactRow({
    required IconData icon,
    required String title,
    required String value,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.slate100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 16, color: AppColors.slate700),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 10, color: AppColors.slate400, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    value,
                    style: const TextStyle(fontSize: 13, color: AppColors.slate900, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: AppColors.slate400),
          ],
        ),
      ),
    );
  }

  Widget _buildPricingCard() {
    final totalSeats = _seatsSummary?['totalSeats'] ?? _library.totalSeats;
    final availableSeats = _seatsSummary?['availableSeats'] ?? totalSeats;
    final occupiedSeats = _seatsSummary?['occupiedSeats'] ?? 0;
    final reservedSeats = _seatsSummary?['reservedSeats'] ?? 0;

    final displaySeats = _showAllSeats
        ? _seatsList
        : (_seatsList.length > 18 ? _seatsList.take(18).toList() : _seatsList);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: const [
                    Icon(Icons.chair_alt_rounded, color: AppColors.primary, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Desk Capacity & Live Availability',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_isLoadingSeats || _isLoadingPlans)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildInfoTile(
                  title: 'Total Capacity',
                  subtitle: '$totalSeats Desks',
                  icon: Icons.meeting_room_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildInfoTile(
                  title: 'Monthly Fee',
                  subtitle: _library.monthlyPrice > 0 ? '₹${_library.monthlyPrice.toInt()} / mo' : 'Ask Owner',
                  icon: Icons.payments_rounded,
                ),
              ),
            ],
          ),
          if (_libraryPlans.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.slate50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      Icon(Icons.workspace_premium_rounded, size: 14, color: AppColors.primary),
                      SizedBox(width: 6),
                      Text(
                        'Shift Plans & Rates',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._libraryPlans.where((p) => p.isActive).map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.name,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.slate800,
                                        ),
                                      ),
                                      Text(
                                        p.shiftTiming,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w500,
                                          color: AppColors.slate500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryLight,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '1M: ₹${p.price1m.toInt()}/mo',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (p.has3mPlan || p.has6mPlan) ...[
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  if (p.has3mPlan)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.emerald50,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppColors.emerald200),
                                      ),
                                      child: Text(
                                        '3M: ₹${p.effectiveMonthlyFor('3m').round()}/mo${p.discountPercentFor('3m') > 0 ? " (-${p.discountPercentFor('3m')}%)" : ""}',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.emerald700,
                                        ),
                                      ),
                                    ),
                                  if (p.has6mPlan)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.emerald50,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppColors.emerald200),
                                      ),
                                      child: Text(
                                        '6M: ₹${p.effectiveMonthlyFor('6m').round()}/mo${p.discountPercentFor('6m') > 0 ? " (-${p.discountPercentFor('6m')}%)" : ""}',
                                        style: const TextStyle(
                                          fontSize: 10,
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
                      )),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.amber50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.amber200),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.local_offer_outlined, size: 14, color: AppColors.amber800),
                        SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'For more offers & multi-month packages, please contact the library.',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.amber800),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),

          // Live Seat Vacancy Badges
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                  decoration: BoxDecoration(
                    color: AppColors.emerald50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.emerald200),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '$availableSeats',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.emerald700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Available',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.emerald700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                  decoration: BoxDecoration(
                    color: AppColors.rose50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.rose200),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '$occupiedSeats',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.rose700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Occupied',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.rose700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                  decoration: BoxDecoration(
                    color: AppColors.amber50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.amber200),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '$reservedSeats',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.amber800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Reserved',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.amber800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Interactive Seat Layout & Timing Inspector
          if (_seatsList.isNotEmpty) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.slate50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: const [
                      Expanded(
                        child: Text(
                          'Live Seat & Timing Plan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate900,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Tap desk for timing',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.slate500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Grid of Desks
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: displaySeats.length,
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 60,
                      childAspectRatio: 1.1,
                      crossAxisSpacing: 6,
                      mainAxisSpacing: 6,
                    ),
                    itemBuilder: (ctx, idx) {
                      final seat = displaySeats[idx] as Map<String, dynamic>;
                      final rawStatus = (seat['status']?.toString() ?? 'available').toLowerCase();
                      final isOccupied = rawStatus.contains('occupied');
                      final isReserved = rawStatus.contains('reserved');
                      final label = seat['label']?.toString() ?? 'D${idx + 1}';
                      final isSelected = _selectedSeatForDetails == seat;

                      Color bg;
                      Color border;
                      Color textCol;
                      IconData icon;

                      if (isOccupied) {
                        bg = isSelected ? AppColors.rose600 : AppColors.rose50;
                        border = isSelected ? AppColors.slate900 : AppColors.rose400;
                        textCol = isSelected ? Colors.white : AppColors.rose700;
                        icon = Icons.person;
                      } else if (isReserved) {
                        bg = isSelected ? AppColors.amber600 : AppColors.amber50;
                        border = isSelected ? AppColors.slate900 : AppColors.amber400;
                        textCol = isSelected ? Colors.white : AppColors.amber800;
                        icon = Icons.schedule;
                      } else {
                        bg = isSelected ? AppColors.emerald600 : AppColors.emerald50;
                        border = isSelected ? AppColors.slate900 : AppColors.emerald400;
                        textCol = isSelected ? Colors.white : AppColors.emerald700;
                        icon = Icons.chair_rounded;
                      }

                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          setState(() {
                            if (_selectedSeatForDetails == seat) {
                              _selectedSeatForDetails = null;
                            } else {
                              _selectedSeatForDetails = seat;
                            }
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected ? AppColors.slate900 : border,
                              width: isSelected ? 2 : 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(icon, size: 12, color: textCol),
                              const SizedBox(height: 2),
                              Text(
                                label.length > 5 ? label.substring(0, 5) : label,
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: textCol,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                  if (_seatsList.length > 18) ...[
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => setState(() => _showAllSeats = !_showAllSeats),
                        icon: Icon(
                          _showAllSeats ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        label: Text(
                          _showAllSeats
                              ? 'Show Less'
                              : 'Show All ${_seatsList.length} Desks',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],

                  // Selected Seat Inspector Card
                  if (_selectedSeatForDetails != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.slate300),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Builder(
                        builder: (context) {
                          final seat = _selectedSeatForDetails!;
                          final rawSt = (seat['status']?.toString() ?? 'available').toLowerCase();
                          final bool isOcc = rawSt.contains('occupied');
                          final bool isRes = rawSt.contains('reserved');
                          final String statusText = isOcc ? 'OCCUPIED' : (isRes ? 'RESERVED' : 'AVAILABLE');
                          final studentName = seat['studentName'] ?? seat['student'];
                          final planName = seat['plan'];
                          final validTill = seat['validTill'];
                          final shiftTiming = seat['shiftTiming']?.toString();

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        isOcc ? Icons.person_rounded : Icons.event_seat_rounded,
                                        size: 16,
                                        color: isOcc ? AppColors.rose600 : AppColors.slate800,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        seat['label']?.toString() ?? 'Desk',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                          color: AppColors.slate900,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isOcc
                                          ? AppColors.rose100
                                          : (isRes ? AppColors.amber100 : AppColors.emerald100),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      statusText,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        color: isOcc
                                            ? AppColors.rose700
                                            : (isRes ? AppColors.amber800 : AppColors.emerald700),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              if (isOcc && studentName != null && studentName.toString().trim().isNotEmpty) ...[
                                Row(
                                  children: [
                                    const Icon(Icons.person_outline_rounded, size: 13, color: AppColors.rose600),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        'Student: $studentName',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.slate900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                              ],
                              Row(
                                children: [
                                  const Icon(Icons.access_time_rounded, size: 13, color: AppColors.slate500),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      isOcc
                                          ? (shiftTiming != null && shiftTiming.isNotEmpty
                                              ? 'Shift: $shiftTiming'
                                              : 'Shift: Full Day Allotted')
                                          : (isRes
                                              ? (shiftTiming != null && shiftTiming.isNotEmpty
                                                  ? 'Reserved for: $shiftTiming'
                                                  : 'Admission Offer Pending')
                                              : _getVacantSeatShiftText()),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.slate700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (!isOcc && !isRes && _libraryPlans.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: _libraryPlans
                                      .where((p) => p.isActive)
                                      .map((p) => Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                                            decoration: BoxDecoration(
                                              color: AppColors.emerald50,
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(color: AppColors.emerald200),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.schedule_rounded, size: 10, color: AppColors.emerald700),
                                                const SizedBox(width: 3),
                                                Text(
                                                  '${p.name} · ${p.shiftTiming} (₹${p.price1m.toInt()}/mo)',
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppColors.emerald800,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ))
                                      .toList(),
                                ),
                              ],
                              if (isOcc && (planName != null || validTill != null)) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(Icons.badge_outlined, size: 13, color: AppColors.slate500),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        'Plan: ${planName ?? "Dedicated Desk"}${validTill != null ? " · Till $validTill" : ""}',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.slate600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                  ],

                  // Legend
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildLegendDot(AppColors.emerald500, 'Vacant'),
                      _buildLegendDot(AppColors.rose500, 'Occupied'),
                      _buildLegendDot(AppColors.amber500, 'Reserved'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.slate600,
          ),
        ),
      ],
    );
  }

  String _getVacantSeatShiftText() {
    final activePlans = _libraryPlans.where((p) => p.isActive).toList();
    if (activePlans.isNotEmpty) {
      final names = activePlans.map((p) => p.name).toList();
      if (names.length <= 2) {
        return 'Vacant · Open for ${activePlans.map((p) => '${p.name} (${p.shiftTiming})').join(' / ')}';
      } else {
        return 'Vacant · Open for All Shifts (${names.join(' / ')})';
      }
    }
    if (_library.timing.trim().isNotEmpty) {
      return 'Vacant · Open during ${_library.timing}';
    }
    return 'Vacant · Open for Enrollment';
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/library_plan.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'custom_button.dart';

const List<String> ownerShiftTypeOptions = ['Day Shift', 'Night Shift'];
const List<String> ownerShiftHourOptions = ['3 hrs', '6 hrs', '8 hrs', '12 hrs', '24 hrs'];
const List<int> ownerPlanDiscountOptions = [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 70, 75];

/// Opens the dedicated full page for managing Student Membership Seat Fee plans.
Future<void> openStudentMembershipPlansPage(
  BuildContext context, {
  required List<LibraryPlanItem> initialPlans,
  VoidCallback? onPlansChanged,
}) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => StudentMembershipPlansScreen(
        initialPlans: initialPlans,
        onPlansChanged: onPlansChanged,
      ),
    ),
  );
}

class StudentMembershipPlansScreen extends StatefulWidget {
  final List<LibraryPlanItem> initialPlans;
  final VoidCallback? onPlansChanged;

  const StudentMembershipPlansScreen({
    super.key,
    required this.initialPlans,
    this.onPlansChanged,
  });

  @override
  State<StudentMembershipPlansScreen> createState() => _StudentMembershipPlansScreenState();
}

class _StudentMembershipPlansScreenState extends State<StudentMembershipPlansScreen> {
  late List<LibraryPlanItem> _plans;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _plans = widget.initialPlans.where((p) => p.isActive).toList();
    _refreshPlans();
  }

  Future<void> _refreshPlans() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final res = await ApiService.getOwnerPlans();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.success && res.data != null) {
        _plans = res.data!.map(LibraryPlanItem.fromJson).where((p) => p.isActive).toList();
      }
    });
  }

  Future<void> _onAddPlan() async {
    await showOwnerPlanEditorModal(
      context,
      existingActivePlans: _plans,
      onSaved: () async {
        await _refreshPlans();
        widget.onPlansChanged?.call();
      },
    );
  }

  Future<void> _onEditPlan(LibraryPlanItem plan) async {
    await showOwnerPlanEditorModal(
      context,
      existing: plan,
      existingActivePlans: _plans,
      onSaved: () async {
        await _refreshPlans();
        widget.onPlansChanged?.call();
      },
    );
  }

  Future<void> _onDeletePlan(LibraryPlanItem plan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Plan', style: TextStyle(fontWeight: FontWeight.w700)),
        content: Text('Are you sure you want to delete "${plan.name}"? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: AppColors.slate600)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.rose600),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final res = await ApiService.deleteOwnerPlan(plan.id);
    if (!mounted) return;
    if (res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Plan deleted successfully'),
          backgroundColor: AppColors.emerald600,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _refreshPlans();
      widget.onPlansChanged?.call();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message ?? 'Could not delete plan'),
          backgroundColor: AppColors.rose600,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _plans.where((p) => p.isActive).length;
    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.slate900,
        elevation: 0,
        surfaceTintColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Student Membership Seat Fee',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: AppColors.slate900),
            ),
            Text(
              '$activeCount shift fee plan${activeCount == 1 ? '' : 's'}',
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: AppColors.slate500),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _onAddPlan,
              icon: const Icon(Icons.add_rounded, size: 18, color: AppColors.primary),
              label: const Text(
                'Add Plan',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshPlans,
        color: AppColors.primary,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.indigo200),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: AppColors.primary),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Choose Day or Night shift, hours (3–24 hrs), monthly fee, and optional 3-month or 6-month % discounts.',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.slate700, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            OwnerPlansCard(
              plans: _plans,
              loading: _loading,
              onAddPlan: _onAddPlan,
              onEditPlan: _onEditPlan,
              onDeletePlan: _onDeletePlan,
              showHeader: false,
            ),
          ],
        ),
      ),
    );
  }
}

class OwnerPlansCard extends StatelessWidget {
  final List<LibraryPlanItem> plans;
  final bool loading;
  final VoidCallback onAddPlan;
  final void Function(LibraryPlanItem plan) onEditPlan;
  final Future<void> Function(LibraryPlanItem plan)? onToggleActive;
  final Future<void> Function(LibraryPlanItem plan)? onDeletePlan;
  final bool showHeader;

  const OwnerPlansCard({
    super.key,
    required this.plans,
    required this.loading,
    required this.onAddPlan,
    required this.onEditPlan,
    this.onToggleActive,
    this.onDeletePlan,
    this.showHeader = true,
  });

  @override
  Widget build(BuildContext context) {
    final activePlans = plans.where((p) => p.isActive).toList();
    final activeCount = activePlans.length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showHeader) ...[
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.layers_rounded, color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'STUDENT MEMBERSHIP SEAT FEE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate500,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$activeCount Shift Plan${activeCount == 1 ? '' : 's'} Configured',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate900,
                        ),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: onAddPlan,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_rounded, size: 16, color: Colors.white),
                        SizedBox(width: 4),
                        Text(
                          'Add Plan',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (loading && activePlans.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
            )
          else if (activePlans.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.slate50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'No shift or fee plans created yet.',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.slate800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Add shift plans (Day / Night, 3–24 hrs) with monthly rates and optional 3M/6M % offers.',
                    style: TextStyle(fontSize: 11.5, color: AppColors.slate500, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  CustomButton(
                    label: 'Create Shift Plans',
                    onPressed: onAddPlan,
                  ),
                ],
              ),
            )
          else
            Column(
              children: activePlans.map((plan) {
                final d3 = plan.discountPercentFor('3m');
                final d6 = plan.discountPercentFor('6m');
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.slate50,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  plan.name,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.slate900,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (plan.shiftTiming.trim().isNotEmpty &&
                                    plan.shiftTiming.trim() != plan.name.trim()) ...[
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      const Icon(Icons.schedule_rounded, size: 12.5, color: AppColors.primary),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          plan.shiftTiming,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primary,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => onEditPlan(plan),
                            tooltip: 'Edit plan',
                            icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.slate700),
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            padding: EdgeInsets.zero,
                          ),
                          if (onDeletePlan != null)
                            IconButton(
                              onPressed: () => onDeletePlan!(plan),
                              tooltip: 'Delete plan',
                              icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.rose600),
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              padding: EdgeInsets.zero,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _PlanPriceChip(
                            label: '1 Month',
                            rateText: '${LibraryPlanItem.formatInr(plan.price1m)}/mo',
                          ),
                          if (plan.has3mPlan)
                            _PlanPriceChip(
                              label: '3 Months',
                              rateText: '${LibraryPlanItem.formatInr(plan.effectiveMonthlyFor('3m'))}/mo',
                              badge: d3 > 0 ? '$d3% off' : null,
                            ),
                          if (plan.has6mPlan)
                            _PlanPriceChip(
                              label: '6 Months',
                              rateText: '${LibraryPlanItem.formatInr(plan.effectiveMonthlyFor('6m'))}/mo',
                              badge: d6 > 0 ? '$d6% off' : null,
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

class _PlanPriceChip extends StatelessWidget {
  final String label;
  final String rateText;
  final String? badge;

  const _PlanPriceChip({
    required this.label,
    required this.rateText,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.slate500),
          ),
          Text(
            rateText,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: AppColors.slate900),
          ),
          if (badge != null) ...[
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.emerald50,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                badge!,
                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: AppColors.emerald700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ShiftPlanDraft {
  String? shiftType;
  String? durationHours;
  final TextEditingController priceCtrl;
  bool enable3m;
  int discount3m;
  bool enable6m;
  int discount6m;

  _ShiftPlanDraft({
    this.shiftType,
    this.durationHours,
    String initialPrice = '',
    this.enable3m = false,
    this.discount3m = 10,
    this.enable6m = false,
    this.discount6m = 20,
  }) : priceCtrl = TextEditingController(text: initialPrice);

  double get monthlyBase => double.tryParse(priceCtrl.text.trim()) ?? 0.0;

  double discountedMonthly(int discountPercent) {
    if (monthlyBase <= 0) return 0.0;
    return ((monthlyBase * (100 - discountPercent) / 100) * 100).roundToDouble() / 100;
  }

  double get monthly3m => discountedMonthly(discount3m);
  double get total3m => enable3m ? ((monthly3m * 3) * 100).roundToDouble() / 100 : 0.0;

  double get monthly6m => discountedMonthly(discount6m);
  double get total6m => enable6m ? ((monthly6m * 6) * 100).roundToDouble() / 100 : 0.0;

  void dispose() => priceCtrl.dispose();
}

String? _inferShiftType(LibraryPlanItem plan) {
  final text = '${plan.name} ${plan.shiftTiming}'.toLowerCase();
  if (text.contains('night')) return 'Night Shift';
  if (text.contains('day') || text.contains('morning') || text.contains('evening')) return 'Day Shift';
  return null;
}

String? _inferDurationHours(LibraryPlanItem plan) {
  final text = '${plan.name} ${plan.shiftTiming}';
  final match = RegExp(r'\b(3|6|8|12|24)\s*hrs?\b', caseSensitive: false).firstMatch(text);
  if (match != null) {
    return '${match.group(1)} hrs';
  }
  return null;
}

Future<void> showOwnerPlanEditorModal(
  BuildContext context, {
  LibraryPlanItem? existing,
  List<LibraryPlanItem> existingActivePlans = const [],
  required Future<void> Function() onSaved,
}) async {
  final isEditing = existing != null;
  final drafts = <_ShiftPlanDraft>[
    if (isEditing)
      _ShiftPlanDraft(
        shiftType: _inferShiftType(existing),
        durationHours: _inferDurationHours(existing),
        initialPrice: existing.price1m > 0 ? existing.price1m.toInt().toString() : '',
        enable3m: existing.has3mPlan,
        discount3m: existing.has3mPlan ? existing.discountPercentFor('3m') : 10,
        enable6m: existing.has6mPlan,
        discount6m: existing.has6mPlan ? existing.discountPercentFor('6m') : 20,
      )
    else
      _ShiftPlanDraft(),
  ];

  bool saving = false;
  String? errorMsg;

  try {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          Future<void> submit() async {
            final seenKeys = <String>{};
            final existingNames = existingActivePlans
                .where((p) => p.isActive && (!isEditing || p.id != existing.id))
                .map((p) => p.name.trim().toLowerCase())
                .toSet();

            final payloads = <({
              String name,
              String shiftTiming,
              double p1,
              double p3,
              double p6,
            })>[];

            for (int i = 0; i < drafts.length; i++) {
              final d = drafts[i];
              final rowNum = i + 1;
              if (d.shiftType == null || d.shiftType!.isEmpty) {
                setModalState(() => errorMsg = 'Row $rowNum: Please select Day Shift or Night Shift.');
                return;
              }
              if (d.durationHours == null || d.durationHours!.isEmpty) {
                setModalState(() => errorMsg = 'Row $rowNum: Please select shift hours (3–24 hrs).');
                return;
              }
              final p1 = d.monthlyBase;
              if (p1 <= 0) {
                setModalState(() => errorMsg = 'Row $rowNum: Enter a valid monthly fee in ₹.');
                return;
              }

              final planName = '${d.shiftType} · ${d.durationHours}';
              final shiftTiming = '${d.durationHours} · Monthly';
              final key = planName.toLowerCase();

              if (!seenKeys.add(key)) {
                setModalState(() => errorMsg = 'Duplicate entry for "$planName" in this list.');
                return;
              }
              if (existingNames.contains(key)) {
                setModalState(() => errorMsg = '"$planName" already exists. Edit or remove it first.');
                return;
              }

              payloads.add((
                name: planName,
                shiftTiming: shiftTiming,
                p1: p1,
                p3: d.total3m,
                p6: d.total6m,
              ));
            }

            setModalState(() {
              saving = true;
              errorMsg = null;
            });

            if (isEditing) {
              final item = payloads.first;
              final res = await ApiService.updateOwnerPlan(
                existing.id,
                name: item.name,
                shiftTiming: item.shiftTiming,
                price1m: item.p1,
                price3m: item.p3,
                price6m: item.p6,
                hasLocker: false,
                hasReservedSeat: true,
              );
              if (!ctx.mounted) return;
              if (!res.success) {
                setModalState(() {
                  saving = false;
                  errorMsg = res.message ?? 'Could not save plan.';
                });
                return;
              }
            } else {
              for (int i = 0; i < payloads.length; i++) {
                final item = payloads[i];
                final res = await ApiService.createOwnerPlan(
                  name: item.name,
                  shiftTiming: item.shiftTiming,
                  price1m: item.p1,
                  price3m: item.p3,
                  price6m: item.p6,
                  hasLocker: false,
                  hasReservedSeat: true,
                );
                if (!ctx.mounted) return;
                if (!res.success) {
                  setModalState(() {
                    saving = false;
                    errorMsg = res.message ?? 'Failed while saving "${item.name}".';
                  });
                  if (i > 0) {
                    await onSaved();
                  }
                  return;
                }
              }
            }

            if (!ctx.mounted) return;
            Navigator.of(ctx).pop();
            await onSaved();
          }

          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          isEditing ? 'Edit Shift Plan' : 'Create Shift Plans',
                          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: AppColors.slate900),
                        ),
                      ),
                      IconButton(
                        onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, color: AppColors.slate500),
                      ),
                    ],
                  ),
                  const Text(
                    'Select Shift, Hours, Monthly Fee, and optionally enable 3-Month or 6-Month % discounts.',
                    style: TextStyle(fontSize: 11.5, color: AppColors.slate500, height: 1.35),
                  ),
                  const SizedBox(height: 14),
                  for (int i = 0; i < drafts.length; i++) ...[
                    _ShiftDraftCard(
                      index: i,
                      draft: drafts[i],
                      canRemove: !isEditing && drafts.length > 1,
                      enabled: !saving,
                      onShiftChanged: (val) => setModalState(() {
                        drafts[i].shiftType = val;
                        errorMsg = null;
                      }),
                      onHoursChanged: (val) => setModalState(() {
                        drafts[i].durationHours = val;
                        errorMsg = null;
                      }),
                      onPriceChanged: () => setModalState(() => errorMsg = null),
                      onToggle3m: (v) => setModalState(() {
                        drafts[i].enable3m = v;
                        errorMsg = null;
                      }),
                      onDiscount3mChanged: (pct) => setModalState(() {
                        if (pct != null) drafts[i].discount3m = pct;
                        errorMsg = null;
                      }),
                      onToggle6m: (v) => setModalState(() {
                        drafts[i].enable6m = v;
                        errorMsg = null;
                      }),
                      onDiscount6mChanged: (pct) => setModalState(() {
                        if (pct != null) drafts[i].discount6m = pct;
                        errorMsg = null;
                      }),
                      onRemove: () => setModalState(() {
                        final removed = drafts.removeAt(i);
                        removed.dispose();
                        errorMsg = null;
                      }),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (!isEditing) ...[
                    OutlinedButton.icon(
                      onPressed: saving
                          ? null
                          : () => setModalState(() {
                                drafts.add(_ShiftPlanDraft());
                                errorMsg = null;
                              }),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text(
                        'Add More',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.indigo200, width: 1.3),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (errorMsg != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.rose50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.rose100),
                      ),
                      child: Text(
                        errorMsg!,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.rose600),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  CustomButton(
                    label: saving
                        ? 'Saving...'
                        : (isEditing
                            ? 'Save Changes'
                            : (drafts.length > 1 ? 'Save ${drafts.length} Shift Plans' : 'Create Shift Plan')),
                    onPressed: saving ? null : submit,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  } finally {
    for (final d in drafts) {
      d.dispose();
    }
  }
}

class _ShiftDraftCard extends StatelessWidget {
  final int index;
  final _ShiftPlanDraft draft;
  final bool canRemove;
  final bool enabled;
  final ValueChanged<String?> onShiftChanged;
  final ValueChanged<String?> onHoursChanged;
  final VoidCallback onPriceChanged;
  final ValueChanged<bool> onToggle3m;
  final ValueChanged<int?> onDiscount3mChanged;
  final ValueChanged<bool> onToggle6m;
  final ValueChanged<int?> onDiscount6mChanged;
  final VoidCallback onRemove;

  const _ShiftDraftCard({
    required this.index,
    required this.draft,
    required this.canRemove,
    required this.enabled,
    required this.onShiftChanged,
    required this.onHoursChanged,
    required this.onPriceChanged,
    required this.onToggle3m,
    required this.onDiscount3mChanged,
    required this.onToggle6m,
    required this.onDiscount6mChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final p1 = draft.monthlyBase;

    return Container(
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
            children: [
              Text(
                'PLAN #${index + 1}',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: AppColors.slate500,
                  letterSpacing: 0.7,
                ),
              ),
              if (canRemove)
                InkWell(
                  onTap: enabled ? onRemove : null,
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 15, color: AppColors.rose600),
                        SizedBox(width: 3),
                        Text(
                          'Remove',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.rose600),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _CompactDropdown(
                  label: 'SHIFT',
                  hint: 'Day / Night',
                  value: draft.shiftType,
                  items: ownerShiftTypeOptions,
                  enabled: enabled,
                  onChanged: onShiftChanged,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _CompactDropdown(
                  label: 'HOURS',
                  hint: '3–24 hrs',
                  value: draft.durationHours,
                  items: ownerShiftHourOptions,
                  enabled: enabled,
                  onChanged: onHoursChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'MONTHLY FEE (₹)',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: AppColors.slate600,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 5),
          TextField(
            controller: draft.priceCtrl,
            enabled: enabled,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => onPriceChanged(),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.slate900),
            decoration: InputDecoration(
              hintText: 'e.g. 500',
              hintStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: AppColors.slate400),
              prefixText: '₹ ',
              prefixStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.slate700),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.slate200),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.slate200),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _DurationDiscountRow(
            label: '3 Month Plan',
            checked: draft.enable3m,
            discountPercent: draft.discount3m,
            monthlyBase: p1,
            months: 3,
            enabled: enabled,
            onChecked: onToggle3m,
            onDiscountChanged: onDiscount3mChanged,
          ),
          const SizedBox(height: 8),
          _DurationDiscountRow(
            label: '6 Month Plan',
            checked: draft.enable6m,
            discountPercent: draft.discount6m,
            monthlyBase: p1,
            months: 6,
            enabled: enabled,
            onChecked: onToggle6m,
            onDiscountChanged: onDiscount6mChanged,
          ),
          if (p1 > 0) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.indigo50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.indigo200),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _PreviewRateBadge(
                    title: '1 Month',
                    value: '${LibraryPlanItem.formatInr(p1)}/mo',
                  ),
                  if (draft.enable3m)
                    _PreviewRateBadge(
                      title: '3 Month (${draft.discount3m}% off)',
                      value: '${LibraryPlanItem.formatInr(draft.monthly3m)}/mo · Total ${LibraryPlanItem.formatInr(draft.total3m)}',
                      highlight: true,
                    ),
                  if (draft.enable6m)
                    _PreviewRateBadge(
                      title: '6 Month (${draft.discount6m}% off)',
                      value: '${LibraryPlanItem.formatInr(draft.monthly6m)}/mo · Total ${LibraryPlanItem.formatInr(draft.total6m)}',
                      highlight: true,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DurationDiscountRow extends StatelessWidget {
  final String label;
  final bool checked;
  final int discountPercent;
  final double monthlyBase;
  final int months;
  final bool enabled;
  final ValueChanged<bool> onChecked;
  final ValueChanged<int?> onDiscountChanged;

  const _DurationDiscountRow({
    required this.label,
    required this.checked,
    required this.discountPercent,
    required this.monthlyBase,
    required this.months,
    required this.enabled,
    required this.onChecked,
    required this.onDiscountChanged,
  });

  @override
  Widget build(BuildContext context) {
    final options = <int>{...ownerPlanDiscountOptions, discountPercent}.toList()..sort();
    final discountedMonthly =
        monthlyBase > 0 ? ((monthlyBase * (100 - discountPercent) / 100) * 100).roundToDouble() / 100 : 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: checked ? AppColors.primary : AppColors.slate200),
      ),
      child: Row(
        children: [
          Checkbox(
            value: checked,
            onChanged: enabled ? (v) => onChecked(v == true) : null,
            activeColor: AppColors.primary,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          Expanded(
            child: InkWell(
              onTap: enabled ? () => onChecked(!checked) : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: checked ? AppColors.slate900 : AppColors.slate600,
                    ),
                  ),
                  if (checked && monthlyBase > 0)
                    Text(
                      '${LibraryPlanItem.formatInr(discountedMonthly)}/mo (Total ${LibraryPlanItem.formatInr(discountedMonthly * months)})',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.emerald700,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: checked ? AppColors.primaryLight : AppColors.slate100,
              borderRadius: BorderRadius.circular(9),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: discountPercent,
                isDense: true,
                icon: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: checked ? AppColors.primary : AppColors.slate400,
                ),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: checked ? AppColors.primary : AppColors.slate500,
                ),
                items: options
                    .map((pct) => DropdownMenuItem<int>(
                          value: pct,
                          child: Text('$pct% off'),
                        ))
                    .toList(),
                onChanged: (enabled && checked) ? onDiscountChanged : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewRateBadge extends StatelessWidget {
  final String title;
  final String value;
  final bool highlight;

  const _PreviewRateBadge({
    required this.title,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: highlight ? AppColors.emerald200 : AppColors.indigo200),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$title: ',
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.slate600),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: highlight ? AppColors.emerald700 : AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactDropdown extends StatelessWidget {
  final String label;
  final String hint;
  final String? value;
  final List<String> items;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  const _CompactDropdown({
    required this.label,
    required this.hint,
    required this.value,
    required this.items,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: AppColors.slate600,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 5),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.slate200),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: (value != null && items.contains(value)) ? value : null,
              isExpanded: true,
              hint: Text(
                hint,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.slate400),
                overflow: TextOverflow.ellipsis,
              ),
              icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.slate600),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.slate900),
              items: items
                  .map((item) => DropdownMenuItem<String>(
                        value: item,
                        child: Text(item, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: enabled ? onChanged : null,
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/library_plan.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';
import 'custom_button.dart';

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
    _plans = List<LibraryPlanItem>.from(widget.initialPlans);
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
        _plans = res.data!.map(LibraryPlanItem.fromJson).toList();
      }
    });
  }

  Future<void> _onAddPlan() async {
    await showOwnerPlanEditorModal(
      context,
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
      onSaved: () async {
        await _refreshPlans();
        widget.onPlansChanged?.call();
      },
    );
  }

  Future<void> _onToggleActive(LibraryPlanItem plan) async {
    final res = await ApiService.updateOwnerPlan(plan.id, isActive: !plan.isActive);
    if (!mounted) return;
    if (res.success) {
      await _refreshPlans();
      widget.onPlansChanged?.call();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message ?? 'Could not update plan status'),
          backgroundColor: AppColors.rose600,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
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
              '$activeCount active student fee plan${activeCount == 1 ? '' : 's'}',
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
                      'Configure the shift timings and monthly/quarterly seat fees your students pay when joining your library.',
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
              onToggleActive: _onToggleActive,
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
  final Future<void> Function(LibraryPlanItem plan) onToggleActive;
  final Future<void> Function(LibraryPlanItem plan)? onDeletePlan;
  final bool showHeader;

  const OwnerPlansCard({
    super.key,
    required this.plans,
    required this.loading,
    required this.onAddPlan,
    required this.onEditPlan,
    required this.onToggleActive,
    this.onDeletePlan,
    this.showHeader = true,
  });

  @override
  Widget build(BuildContext context) {
    final activeCount = plans.where((p) => p.isActive).length;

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
                    color: AppColors.primary.withOpacity(0.1),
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
                        '$activeCount Active Plan${activeCount == 1 ? '' : 's'} Configured',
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
          if (loading && plans.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
            )
          else if (plans.isEmpty)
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
                    'Add custom shift timings, monthly fees, and 3M/6M discounts used across member admission and student renewals.',
                    style: TextStyle(fontSize: 11.5, color: AppColors.slate500, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  CustomButton(
                    label: 'Create First Shift Plan',
                    onPressed: onAddPlan,
                  ),
                ],
              ),
            )
          else
            Column(
              children: plans.map((plan) {
                final d3 = plan.discountPercentFor('3m');
                final d6 = plan.discountPercentFor('6m');
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: plan.isActive ? AppColors.slate50 : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: plan.isActive ? AppColors.slate200 : AppColors.slate200.withOpacity(0.6),
                    ),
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
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        plan.name,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: plan.isActive ? AppColors.slate900 : AppColors.slate400,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: plan.isActive ? AppColors.emerald50 : AppColors.slate100,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        plan.isActive ? 'ACTIVE' : 'PAUSED',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w900,
                                          color: plan.isActive ? AppColors.emerald700 : AppColors.slate500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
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
                            ),
                          ),
                          IconButton(
                            onPressed: () => onEditPlan(plan),
                            tooltip: 'Edit plan',
                            icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.slate700),
                            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                            padding: EdgeInsets.zero,
                          ),
                          if (onDeletePlan != null)
                            IconButton(
                              onPressed: () => onDeletePlan!(plan),
                              tooltip: 'Delete plan',
                              icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.rose600),
                              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                              padding: EdgeInsets.zero,
                            ),
                          Switch.adaptive(
                            value: plan.isActive,
                            activeThumbColor: AppColors.emerald600,
                            onChanged: (_) => onToggleActive(plan),
                          ),
                        ],
                      ),
                      if (plan.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          plan.description.trim(),
                          style: const TextStyle(fontSize: 11, color: AppColors.slate500, height: 1.35),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _RatePill(label: '1M', amount: LibraryPlanItem.formatInr(plan.price1m)),
                          const SizedBox(width: 6),
                          _RatePill(
                            label: '3M',
                            amount: LibraryPlanItem.formatInr(plan.price3m),
                            badge: d3 > 0 ? '-$d3%' : null,
                          ),
                          const SizedBox(width: 6),
                          _RatePill(
                            label: '6M',
                            amount: LibraryPlanItem.formatInr(plan.price6m),
                            badge: d6 > 0 ? '-$d6%' : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _FeatureTag(
                            icon: plan.hasReservedSeat ? Icons.event_seat_rounded : Icons.airline_seat_recline_normal_rounded,
                            label: plan.hasReservedSeat ? 'Fixed Dedicated Seat' : 'Floating / Unreserved',
                          ),
                          if (plan.hasLocker)
                            const _FeatureTag(icon: Icons.lock_outline_rounded, label: 'Locker Included'),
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

class _RatePill extends StatelessWidget {
  final String label;
  final String amount;
  final String? badge;

  const _RatePill({required this.label, required this.amount, this.badge});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.slate200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppColors.slate500),
                ),
                if (badge != null)
                  Text(
                    badge!,
                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: AppColors.emerald600),
                  ),
              ],
            ),
            const SizedBox(height: 1),
            Text(
              amount,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.slate900),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureTag extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FeatureTag({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.indigo50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11.5, color: AppColors.indigo800),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.indigo800),
          ),
        ],
      ),
    );
  }
}

Future<void> showOwnerPlanEditorModal(
  BuildContext context, {
  LibraryPlanItem? existing,
  required Future<void> Function() onSaved,
}) async {
  final isEditing = existing != null;
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final shiftCtrl = TextEditingController(text: existing?.shiftTiming ?? '06:00 - 14:00');
  final descCtrl = TextEditingController(text: existing?.description ?? '');
  final price1mCtrl = TextEditingController(
    text: existing != null && existing.price1m > 0 ? existing.price1m.toInt().toString() : '',
  );
  final price3mCtrl = TextEditingController(
    text: existing != null && existing.price3m > 0 ? existing.price3m.toInt().toString() : '',
  );
  final price6mCtrl = TextEditingController(
    text: existing != null && existing.price6m > 0 ? existing.price6m.toInt().toString() : '',
  );

  bool custom3mEdited = existing != null;
  bool custom6mEdited = existing != null;
  bool hasLocker = existing?.hasLocker ?? false;
  bool hasReservedSeat = existing?.hasReservedSeat ?? true;
  bool saving = false;
  String? errorMsg;

  const shiftPresets = [
    '06:00 - 14:00',
    '14:00 - 22:00',
    '08:00 - 22:00',
    '22:00 - 06:00',
    '24 Hours Open',
  ];

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final p1Val = double.tryParse(price1mCtrl.text.trim()) ?? 0;
        final p3Val = double.tryParse(price3mCtrl.text.trim()) ?? 0;
        final p6Val = double.tryParse(price6mCtrl.text.trim()) ?? 0;
        final pct3 = (p1Val > 0 && p3Val > 0 && p3Val < p1Val * 3)
            ? (((p1Val * 3 - p3Val) / (p1Val * 3)) * 100).round()
            : 0;
        final pct6 = (p1Val > 0 && p6Val > 0 && p6Val < p1Val * 6)
            ? (((p1Val * 6 - p6Val) / (p1Val * 6)) * 100).round()
            : 0;

        Future<void> submit() async {
          final name = nameCtrl.text.trim();
          final shift = shiftCtrl.text.trim();
          final p1 = double.tryParse(price1mCtrl.text.trim());
          final p3 = double.tryParse(price3mCtrl.text.trim());
          final p6 = double.tryParse(price6mCtrl.text.trim());

          if (name.isEmpty) {
            setModalState(() => errorMsg = 'Enter a plan name (e.g. Morning Shift Focus).');
            return;
          }
          if (shift.isEmpty) {
            setModalState(() => errorMsg = 'Enter or select a shift timing.');
            return;
          }
          if (p1 == null || p1 <= 0) {
            setModalState(() => errorMsg = 'Enter a valid 1-month fee in ₹.');
            return;
          }

          setModalState(() {
            saving = true;
            errorMsg = null;
          });

          final res = isEditing
              ? await ApiService.updateOwnerPlan(
                  existing.id,
                  name: name,
                  description: descCtrl.text.trim(),
                  shiftTiming: shift,
                  price1m: p1,
                  price3m: p3,
                  price6m: p6,
                  hasLocker: hasLocker,
                  hasReservedSeat: hasReservedSeat,
                )
              : await ApiService.createOwnerPlan(
                  name: name,
                  description: descCtrl.text.trim(),
                  shiftTiming: shift,
                  price1m: p1,
                  price3m: p3,
                  price6m: p6,
                  hasLocker: hasLocker,
                  hasReservedSeat: hasReservedSeat,
                );

          if (!ctx.mounted) return;
          if (!res.success) {
            setModalState(() {
              saving = false;
              errorMsg = res.message ?? 'Could not save plan.';
            });
            return;
          }

          Navigator.of(ctx).pop();
          await onSaved();
        }

        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isEditing ? 'Edit Shift / Plan' : 'Add Custom Shift Plan',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.slate900),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FormFieldWidget(
                  label: 'PLAN NAME',
                  placeholder: 'e.g. Morning Shift Focus',
                  controller: nameCtrl,
                ),
                const SizedBox(height: 10),
                const Text(
                  'QUICK SHIFT TIMING',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppColors.slate500, letterSpacing: 0.7),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: shiftPresets.map((preset) {
                    final selected = shiftCtrl.text.trim() == preset;
                    return InkWell(
                      onTap: () => setModalState(() => shiftCtrl.text = preset),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: selected ? AppColors.primary : AppColors.slate50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: selected ? AppColors.primary : AppColors.slate200),
                        ),
                        child: Text(
                          preset,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : AppColors.slate700,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                FormFieldWidget(
                  label: 'SHIFT TIMING',
                  placeholder: 'e.g. 06:00 AM - 02:00 PM',
                  controller: shiftCtrl,
                  onChanged: (_) => setModalState(() {}),
                ),
                const SizedBox(height: 10),
                FormFieldWidget(
                  label: 'DESCRIPTION (OPTIONAL)',
                  placeholder: 'e.g. AC reading hall with Wi-Fi and locker',
                  controller: descCtrl,
                ),
                const SizedBox(height: 10),
                FormFieldWidget(
                  label: '1 MONTH FEE (₹)',
                  placeholder: 'e.g. 1000',
                  prefix: '₹',
                  controller: price1mCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (val) {
                    final p1 = double.tryParse(val.trim());
                    setModalState(() {
                      if (p1 != null && p1 > 0) {
                        if (!custom3mEdited) {
                          price3mCtrl.text = (p1 * 3 * 0.95).round().toString();
                        }
                        if (!custom6mEdited) {
                          price6mCtrl.text = (p1 * 6 * 0.90).round().toString();
                        }
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FormFieldWidget(
                        label: pct3 > 0 ? '3M TOTAL (-$pct3%)' : '3 MONTHS TOTAL (₹)',
                        placeholder: 'Optional',
                        prefix: '₹',
                        controller: price3mCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        onChanged: (_) => setModalState(() => custom3mEdited = true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FormFieldWidget(
                        label: pct6 > 0 ? '6M TOTAL (-$pct6%)' : '6 MONTHS TOTAL (₹)',
                        placeholder: 'Optional',
                        prefix: '₹',
                        controller: price6mCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        onChanged: (_) => setModalState(() => custom6mEdited = true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Fixed Dedicated Seat',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.slate800),
                  ),
                  subtitle: const Text(
                    'Allot a numbered seat exclusively for this plan',
                    style: TextStyle(fontSize: 11, color: AppColors.slate500),
                  ),
                  value: hasReservedSeat,
                  activeThumbColor: AppColors.primary,
                  onChanged: (v) => setModalState(() => hasReservedSeat = v),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Personal Locker Included',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.slate800),
                  ),
                  subtitle: const Text(
                    'Show locker perk badge on member plans',
                    style: TextStyle(fontSize: 11, color: AppColors.slate500),
                  ),
                  value: hasLocker,
                  activeThumbColor: AppColors.primary,
                  onChanged: (v) => setModalState(() => hasLocker = v),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    errorMsg!,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.rose600),
                  ),
                ],
                const SizedBox(height: 14),
                CustomButton(
                  label: saving ? 'Saving Plan...' : (isEditing ? 'Save Changes' : 'Create Plan'),
                  onPressed: saving ? null : submit,
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

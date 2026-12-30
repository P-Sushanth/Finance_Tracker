import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/currency_formatter.dart';
import '../../shared/models/category_model.dart';
import '../budget/budget_controller.dart';
import 'edit_budget_dialog.dart';

class CategoryLimitsScreen extends StatefulWidget {
  final BudgetController controller;

  const CategoryLimitsScreen({
    super.key,
    required this.controller,
  });

  @override
  State<CategoryLimitsScreen> createState() => _CategoryLimitsScreenState();
}

class _CategoryLimitsScreenState extends State<CategoryLimitsScreen> {
  final Map<int, TextEditingController> _limitControllers = {};
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  void _syncControllers() {
    final activeIds = <int>{};
    for (final cat in widget.controller.categories) {
      if (cat.id == null) continue;
      activeIds.add(cat.id!);
      final formatted = cat.budgetLimit > 0
          ? CurrencyFormatter.formatNumberString(
              cat.budgetLimit.truncateToDouble() == cat.budgetLimit
                  ? cat.budgetLimit.toStringAsFixed(0)
                  : cat.budgetLimit.toStringAsFixed(2),
            )
          : '';
      if (_limitControllers.containsKey(cat.id!)) {
        _limitControllers[cat.id!]!.text = formatted;
      } else {
        _limitControllers[cat.id!] = TextEditingController(text: formatted);
      }
    }
    final staleIds = _limitControllers.keys.where((id) => !activeIds.contains(id)).toList();
    for (final id in staleIds) {
      _limitControllers.remove(id)?.dispose();
    }
  }

  @override
  void dispose() {
    for (final c in _limitControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveAllLimits() async {
    setState(() => _isSaving = true);
    try {
      for (final cat in widget.controller.categories) {
        if (cat.id == null) continue;
        final raw = _limitControllers[cat.id!]?.text.replaceAll(',', '').trim() ?? '';
        final parsed = double.tryParse(raw) ?? 0.0;
        if (parsed != cat.budgetLimit && parsed >= 0) {
          await widget.controller.updateCategoryBudget(cat.id!, parsed);
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Category limits updated.'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _openAddCategory(CategoryType type) {
    showDialog(
      context: context,
      builder: (_) => EditBudgetDialog(
        controller: widget.controller,
        initialType: type,
      ),
    ).then((_) {
      if (mounted) {
        setState(() => _syncControllers());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final expenses = widget.controller.expenseCategories;
    final growth = widget.controller.investmentCategories;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Category Limits'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: _isSaving ? null : _saveAllLimits,
              child: Text(
                _isSaving ? 'Saving...' : 'Save',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: isDark ? const Color(0xFF68B29A) : AppColors.sage,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              children: [
                Text(
                  'Adjust the monthly spending limit or target for each category below.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 16),

                _buildSection(
                  context,
                  title: 'EXPENSE BUDGETS',
                  categories: expenses,
                  isInvestment: false,
                  isDark: isDark,
                ),
                const SizedBox(height: 20),

                _buildSection(
                  context,
                  title: 'GROWTH TARGETS',
                  categories: growth,
                  isInvestment: true,
                  isDark: isDark,
                ),
                const SizedBox(height: 24),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDark ? AppColors.sage : AppColors.charcoal,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _isSaving ? null : _saveAllLimits,
                    child: const Text(
                      'Save All Limits',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required List<CategoryModel> categories,
    required bool isInvestment,
    required bool isDark,
  }) {
    final inputFill = isDark ? const Color(0xFF262A2E) : const Color(0xFFF3F1EC);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.labelSmall,
            ),
            TextButton.icon(
              onPressed: () => _openAddCategory(
                isInvestment ? CategoryType.investment : CategoryType.expense,
              ),
              icon: Icon(
                Icons.add_rounded,
                size: 16,
                color: isDark ? const Color(0xFF68B29A) : AppColors.sage,
              ),
              label: Text(
                'Add',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (categories.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                isInvestment
                    ? 'No growth categories yet.'
                    : 'No expense categories yet.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                children: List.generate(categories.length, (index) {
                  final cat = categories[index];
                  final textController = _limitControllers[cat.id];
                  return Column(
                    children: [
                      if (index > 0)
                        Divider(
                          height: 16,
                          color: isDark ? AppColors.cardBorderDark : const Color(0xFFEAE8E0),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cat.name,
                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                  Text(
                                    isInvestment ? 'Monthly target' : 'Monthly budget',
                                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                          fontSize: 10,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 130,
                              child: TextField(
                                controller: textController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                                ),
                                decoration: InputDecoration(
                                  prefixText: '${widget.controller.currencySymbol} ',
                                  prefixStyle: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white70 : AppColors.textSecondaryLight,
                                  ),
                                  hintText: '0',
                                  filled: true,
                                  fillColor: inputFill,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
      ],
    );
  }
}

import 'package:finance_tracker/core/database/database_helper.dart';
import 'package:finance_tracker/features/budget/budget_controller.dart';
import 'package:finance_tracker/features/budget/budget_repository.dart';
import 'package:finance_tracker/features/categories/category_limits_screen.dart';
import 'package:finance_tracker/features/categories/edit_budget_dialog.dart';
import 'package:finance_tracker/shared/models/category_model.dart';
import 'package:finance_tracker/shared/widgets/envelope_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late DatabaseHelper dbHelper;
  late BudgetController controller;

  setUp(() async {
    sqfliteFfiInit();
    dbHelper = DatabaseHelper.withFactory(
      factory: databaseFactoryFfi,
      customPath: inMemoryDatabasePath,
    );
    await dbHelper.database;
    controller = BudgetController(BudgetRepository(dbHelper));
    await controller.loadBudgetData('2026-12');
  });

  tearDown(() async {
    await dbHelper.close();
  });

  testWidgets('EnvelopeCard shows tune icon and updates category limit via EditBudgetDialog', (tester) async {
    await tester.runAsync(() async {
      await controller.createCategory(
        name: 'Food',
        budgetLimit: 10000,
        type: CategoryType.expense,
      );
    });

    final category = controller.categories.first;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => EnvelopeCard(
              category: category,
              spent: 2500,
              onTap: () => showDialog(
                context: context,
                builder: (_) => EditBudgetDialog(
                  controller: controller,
                  categoryToEdit: category,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    await tester.tap(find.byType(EnvelopeCard));
    await tester.pumpAndSettle();

    expect(find.text('Edit Envelope'), findsOneWidget);
    expect(find.text('10,000'), findsOneWidget);

    final budgetField = find.byType(TextField).at(1);
    await tester.enterText(budgetField, '15,000');
    await tester.runAsync(() async {
      await tester.tap(find.text('Update Envelope'));
      await tester.pump();
      for (int i = 0; i < 20 && controller.categories.first.budgetLimit != 15000; i++) {
        await Future.delayed(const Duration(milliseconds: 50));
      }
    });

    expect(controller.categories.first.budgetLimit, 15000);
  });

  testWidgets('CategoryLimitsScreen updates multiple category limits in bulk', (tester) async {
    await tester.runAsync(() async {
      await controller.createCategory(
        name: 'Rent',
        budgetLimit: 20000,
        type: CategoryType.expense,
      );
      await controller.createCategory(
        name: 'SIP',
        budgetLimit: 12000,
        type: CategoryType.investment,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: CategoryLimitsScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rent'), findsOneWidget);
    expect(find.text('SIP'), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '22,000');
    await tester.enterText(fields.at(1), '18,000');

    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      await tester.pump();
      for (int i = 0; i < 20 && controller.expenseCategories.first.budgetLimit != 22000; i++) {
        await Future.delayed(const Duration(milliseconds: 50));
      }
      for (int i = 0; i < 20 && controller.investmentCategories.first.budgetLimit != 18000; i++) {
        await Future.delayed(const Duration(milliseconds: 50));
      }
    });

    expect(controller.expenseCategories.first.budgetLimit, 22000);
    expect(controller.investmentCategories.first.budgetLimit, 18000);
  });
}

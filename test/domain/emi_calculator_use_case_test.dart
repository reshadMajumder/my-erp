import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/core/config/env_config.dart';
import 'package:my_erp/domain/models/app_settings.dart';
import 'package:my_erp/domain/models/client.dart';
import 'package:my_erp/domain/models/emi_asset.dart';
import 'package:my_erp/domain/models/expense.dart';
import 'package:my_erp/domain/models/payment.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/use_cases/emi_calculator_use_case.dart';
import 'package:my_erp/ui/core/erp_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const calc = EmiCalculatorUseCase();

  test('addCalendarMonths clamps month-end dates and handles leap years', () {
    expect(calc.addCalendarMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
    expect(calc.addCalendarMonths(DateTime(2024, 1, 31), 1), DateTime(2024, 2, 29));
    expect(calc.addCalendarMonths(DateTime(2026, 1, 31), 2), DateTime(2026, 3, 31));
    expect(calc.addCalendarMonths(DateTime(2026, 12, 15), 1), DateTime(2027, 1, 15));
  });

  test('generateSchedule produces 12 EMIs with first 4 marked paid', () {
    final drafts = calc.generateSchedule(
      firstEmiDate: DateTime(2026, 1, 15),
      totalInstallments: 12,
      monthlyEmi: 100,
      alreadyPaidCount: 4,
    );

    expect(drafts.length, 12);
    expect(drafts.where((d) => d.status == EmiInstallmentStatus.paid).length, 4);
    expect(
      drafts.where((d) => d.status == EmiInstallmentStatus.pending).length,
      8,
    );
    expect(drafts.first.installmentNumber, 1);
    expect(drafts.first.dueDate, DateTime(2026, 1, 15));
    expect(drafts.first.paidAt, DateTime(2026, 1, 15));
    expect(drafts.last.installmentNumber, 12);
    expect(drafts.last.dueDate, DateTime(2026, 12, 15));
    expect(drafts.last.paidAt, isNull);
  });

  test('summarizeAsset and summarizePortfolio track paid, remaining, overdue & paid off',
      () {
    final now = DateTime(2026, 5, 20);
    final laptop = EmiAsset(
      id: 'e1',
      name: 'MacBook Air M3',
      category: EmiAssetCategory.laptop,
      vendorOrLender: 'City Bank',
      purchaseDate: DateTime(2025, 12, 15),
      totalPrice: 1200,
      downPayment: 0,
      totalInstallments: 12,
      monthlyEmi: 100,
      currency: 'USD',
      firstEmiDate: DateTime(2026, 1, 15),
      createdAt: now,
      updatedAt: now,
    );
    final laptopInsts = [
      for (var i = 1; i <= 12; i++)
        EmiInstallment(
          id: 'e1-$i',
          emiAssetId: 'e1',
          installmentNumber: i,
          dueDate: DateTime(2026, i, 15),
          amount: 100,
          status: i <= 4
              ? EmiInstallmentStatus.paid
              : EmiInstallmentStatus.pending,
          paidAt: i <= 4 ? DateTime(2026, i, 15) : null,
          createdAt: now,
        ),
    ];

    final phone = EmiAsset(
      id: 'e2',
      name: 'iPhone 16',
      category: EmiAssetCategory.phone,
      purchaseDate: DateTime(2025, 6, 1),
      totalPrice: 900,
      downPayment: 300,
      totalInstallments: 6,
      monthlyEmi: 100,
      currency: 'USD',
      firstEmiDate: DateTime(2025, 7, 1),
      createdAt: now,
      updatedAt: now,
    );
    final phoneInsts = [
      for (var i = 1; i <= 6; i++)
        EmiInstallment(
          id: 'e2-$i',
          emiAssetId: 'e2',
          installmentNumber: i,
          dueDate: DateTime(2025, 6 + i, 1),
          amount: 100,
          status: EmiInstallmentStatus.paid,
          paidAt: DateTime(2025, 6 + i, 1),
          createdAt: now,
        ),
    ];

    final s1 = calc.summarizeAsset(laptop, laptopInsts, now: now);
    final s2 = calc.summarizeAsset(phone, phoneInsts, now: now);

    expect(s1.paidCount, 4);
    expect(s1.remainingCount, 8);
    expect(s1.paidEmiAmount, 400);
    expect(s1.remainingEmiAmount, 800);
    expect(s1.overdueCount, 1); // May 15 is before May 20
    expect(s1.nextDueInstallment?.installmentNumber, 5);
    expect(s1.isCompleted, isFalse);
    expect(s1.estimatedPayoffDate, DateTime(2026, 12, 15));

    expect(s2.isCompleted, isTrue);
    expect(s2.remainingCount, 0);
    expect(s2.totalPaidWithDownPayment, 900);

    final portfolio = calc.summarizePortfolio([s1, s2], defaultCurrency: 'USD');
    expect(portfolio.activeAssetsCount, 1);
    expect(portfolio.completedAssetsCount, 1);
    expect(portfolio.totalAssetsCount, 2);
    expect(portfolio.monthlyCommitment, 100);
    expect(portfolio.totalPaidEmiAmount, 1000);
    expect(portfolio.totalRemainingAmount, 800);
    expect(portfolio.totalAssetValue, 2100);
    expect(portfolio.totalInstallmentsPaid, 10);
    expect(portfolio.totalInstallmentsRemaining, 8);
    expect(portfolio.overdueInstallmentsCount, 1);
  });

  test('EMI assets & installments are strictly isolated from all main ERP calculations',
      () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final store = ErpStore(
      envConfig: EnvConfig(databaseUrl: null, source: EnvUrlSource.none),
    );
    store.settings = const AppSettings(agencyName: 'Isolation Test', defaultCurrency: 'USD');
    store.clients = [
      ClientWithStats(
        client: Client(
          id: 'c1',
          name: 'Client A',
          createdAt: now,
          updatedAt: now,
        ),
        projectCount: 1,
        activeProjectCount: 1,
        totalBilled: 5000,
        totalCollected: 3000,
      ),
    ];
    store.projects = [
      Project(
        id: 'p1',
        clientId: 'c1',
        clientName: 'Client A',
        title: 'Web Portal',
        projectType: ProjectType.webApp,
        status: ProjectStatus.active,
        agreedBudget: 5000,
        currency: 'USD',
        startDate: today,
        originalEndDate: today.add(const Duration(days: 30)),
        currentEndDate: today.add(const Duration(days: 30)),
        createdAt: now,
        updatedAt: now,
      ),
    ];
    store.payments = [
      ClientPayment(
        id: 'pay1',
        projectId: 'p1',
        label: 'Advance',
        amount: 3000,
        currency: 'USD',
        status: PaymentStatus.received,
        paidAt: now,
        createdAt: now,
      ),
    ];
    store.expenses = [
      ExpenseEntry(
        id: 'ex1',
        scope: ExpenseScope.businessTool,
        title: 'IDE Subscription',
        category: ExpenseCategory.softwareTool,
        amount: 100,
        currency: 'USD',
        expenseDate: today,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    // Snapshot BEFORE adding any EMI data
    store.recomputeDerivedForTest();
    final baseRevenue = store.totalCollectedAll;
    final baseCash = store.analytics.netCashOnHand;
    final baseSafe = store.analytics.safeToWithdraw;
    final baseMonthSpend = store.analytics.thisMonthBurn;
    final baseTotalGlobalExpenses = store.analytics.totalGlobalExpenses;
    final baseTotalProjectExpenses = store.analytics.totalProjectExpenses;
    final baseSalaryReceived = store.analytics.totalSalaryReceived;
    final baseProjectProfit = store.projectFinancials['p1']!.actualNetProfit;
    final baseAlerts = store.alerts.length;

    // Now add 2 active EMI assets and 18 installments (including overdue ones)
    final a1 = EmiAsset(
      id: 'emi1',
      name: 'MacBook Pro',
      category: EmiAssetCategory.laptop,
      purchaseDate: DateTime(today.year, today.month - 4, 1),
      totalPrice: 2400,
      downPayment: 0,
      totalInstallments: 12,
      monthlyEmi: 200,
      currency: 'USD',
      firstEmiDate: DateTime(today.year, today.month - 3, 1),
      createdAt: now,
      updatedAt: now,
    );
    final a2 = EmiAsset(
      id: 'emi2',
      name: 'Studio Monitor',
      category: EmiAssetCategory.electronics,
      purchaseDate: DateTime(today.year, today.month - 2, 1),
      totalPrice: 600,
      downPayment: 0,
      totalInstallments: 6,
      monthlyEmi: 100,
      currency: 'USD',
      firstEmiDate: DateTime(today.year, today.month - 1, 1),
      createdAt: now,
      updatedAt: now,
    );
    store.emiAssets = [a1, a2];
    store.emiInstallments = [
      for (var i = 1; i <= 12; i++)
        EmiInstallment(
          id: 'emi1-$i',
          emiAssetId: 'emi1',
          installmentNumber: i,
          dueDate: calc.addCalendarMonths(a1.firstEmiDate, i - 1),
          amount: 200,
          status: i <= 2
              ? EmiInstallmentStatus.paid
              : EmiInstallmentStatus.pending,
          paidAt: i <= 2 ? today : null,
          createdAt: now,
        ),
      for (var i = 1; i <= 6; i++)
        EmiInstallment(
          id: 'emi2-$i',
          emiAssetId: 'emi2',
          installmentNumber: i,
          dueDate: calc.addCalendarMonths(a2.firstEmiDate, i - 1),
          amount: 100,
          status: i == 1
              ? EmiInstallmentStatus.paid
              : EmiInstallmentStatus.pending,
          paidAt: i == 1 ? today : null,
          createdAt: now,
        ),
    ];

    store.recomputeDerivedForTest();

    // EMI tracker reflects real independent totals
    expect(store.emiPortfolio.activeAssetsCount, 2);
    expect(store.emiPortfolio.monthlyCommitment, 300);
    expect(store.emiPortfolio.totalPaidEmiAmount, 500);
    expect(store.emiPortfolio.totalRemainingAmount, 2500);

    // Every single main ERP calculation is 100% UNCHANGED
    expect(store.totalCollectedAll, baseRevenue);
    expect(store.analytics.netCashOnHand, baseCash);
    expect(store.analytics.safeToWithdraw, baseSafe);
    expect(store.analytics.thisMonthBurn, baseMonthSpend);
    expect(store.analytics.totalGlobalExpenses, baseTotalGlobalExpenses);
    expect(store.analytics.totalProjectExpenses, baseTotalProjectExpenses);
    expect(store.analytics.totalSalaryReceived, baseSalaryReceived);
    expect(store.projectFinancials['p1']!.actualNetProfit, baseProjectProfit);
    expect(store.alerts.length, baseAlerts);

    store.dispose();
  });
}

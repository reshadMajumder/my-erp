import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/core/config/env_config.dart';
import 'package:my_erp/domain/models/app_settings.dart';
import 'package:my_erp/domain/models/client.dart';
import 'package:my_erp/domain/models/emi_asset.dart';
import 'package:my_erp/domain/models/expense.dart';
import 'package:my_erp/domain/models/infra_asset.dart';
import 'package:my_erp/domain/models/payment.dart';
import 'package:my_erp/domain/models/project.dart';
import 'package:my_erp/domain/models/reminder.dart';
import 'package:my_erp/domain/models/sprint.dart';
import 'package:my_erp/domain/models/team.dart';
import 'package:my_erp/domain/models/user_note.dart';
import 'package:my_erp/ui/core/erp_store.dart';
import 'package:my_erp/ui/core/routing/app_router.dart';
import 'package:my_erp/ui/core/theme/app_theme.dart';
import 'package:my_erp/ui/core/widgets/animated_splash_view.dart';
import 'package:my_erp/ui/core/widgets/brand_logo.dart';
import 'package:my_erp/ui/features/auth/login_view.dart';
import 'package:my_erp/ui/features/auth/super_user_setup_view.dart';
import 'package:my_erp/ui/features/emi/emi_assets_view.dart';
import 'package:my_erp/ui/features/finance/finance_view.dart';
import 'package:my_erp/ui/features/notes/notes_view.dart';
import 'package:my_erp/ui/features/projects/project_detail_view.dart';
import 'package:my_erp/ui/features/projects/projects_view.dart';
import 'package:my_erp/ui/features/reminders/reminders_view.dart';
import 'package:my_erp/ui/features/settings/settings_view.dart';
import 'package:my_erp/ui/features/team/team_view.dart';

ErpStore _makePopulatedStore() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final store = ErpStore(
    envConfig: EnvConfig(databaseUrl: null, source: EnvUrlSource.none),
  );
  store.settings = const AppSettings(agencyName: 'Test Agency', defaultCurrency: 'USD');
  final client = Client(
    id: 'c1',
    name: 'Sarah Rahman',
    company: 'Acme Co',
    createdAt: now,
    updatedAt: now,
  );
  store.clients = [
    ClientWithStats(
      client: client,
      projectCount: 1,
      activeProjectCount: 1,
      totalBilled: 5000,
      totalCollected: 2000,
    ),
  ];
  store.projects = [
    Project(
      id: 'p1',
      clientId: 'c1',
      clientName: 'Sarah Rahman',
      title: 'Acme Commerce Platform',
      projectType: ProjectType.webApp,
      status: ProjectStatus.active,
      agreedBudget: 5000,
      currency: 'USD',
      startDate: DateTime(today.year, today.month, today.day - 15),
      originalEndDate: DateTime(today.year, today.month, today.day + 40),
      currentEndDate: DateTime(today.year, today.month, today.day + 45),
      totalDelayDays: 5,
      createdAt: now,
      updatedAt: now,
    ),
  ];
  store.extraCosts = [
    ProjectExtraCost(
      id: 'ec1',
      projectId: 'p1',
      projectTitle: 'Acme Commerce Platform',
      title: 'Custom Payment Gateway Add-on',
      category: ExtraCostCategory.featureRequest,
      amount: 2000,
      currency: 'USD',
      incurredDate: today,
      notes: 'Requested after Sprint 1 demo',
      createdAt: now,
      updatedAt: now,
    ),
  ];
  store.sprints = [
    Sprint(
      id: 's1',
      projectId: 'p1',
      projectTitle: 'Acme Commerce Platform',
      sprintNumber: 1,
      title: 'Sprint 1: Core Auth',
      status: SprintStatus.delayed,
      startDate: DateTime(today.year, today.month, today.day - 15),
      originalEndDate: DateTime(today.year, today.month, today.day - 2),
      currentEndDate: DateTime(today.year, today.month, today.day + 3),
      totalDelayDays: 5,
      totalGoals: 4,
      completedGoals: 3,
      createdAt: now,
      updatedAt: now,
    ),
  ];
  store.payments = [
    ClientPayment(
      id: 'pay1',
      projectId: 'p1',
      projectTitle: 'Acme Commerce Platform',
      clientName: 'Sarah Rahman',
      label: 'Advance',
      amount: 2000,
      currency: 'USD',
      status: PaymentStatus.received,
      paidAt: now,
      createdAt: now,
    ),
    ClientPayment(
      id: 'pay2',
      projectId: 'p1',
      projectTitle: 'Acme Commerce Platform',
      clientName: 'Sarah Rahman',
      label: 'Mid chunk',
      amount: 1500,
      currency: 'USD',
      status: PaymentStatus.planned,
      dueDate: DateTime(today.year, today.month, today.day + 2),
      createdAt: now,
    ),
  ];
  store.teamMembers = [
    TeamMember(
      id: 'm1',
      name: 'Nabil',
      primaryRole: MemberRole.developer,
      createdAt: now,
      updatedAt: now,
    ),
  ];
  store.assignments = [
    ProjectAssignment(
      id: 'a1',
      projectId: 'p1',
      projectTitle: 'Acme Commerce Platform',
      teamMemberId: 'm1',
      teamMemberName: 'Nabil',
      assignmentRole: AssignmentRole.developer,
      compensationType: CompensationType.fixed,
      fixedAmount: 1200,
      createdAt: now,
      updatedAt: now,
    ),
  ];
  store.payouts = [
    MemberPayout(
      id: 'po1',
      assignmentId: 'a1',
      projectId: 'p1',
      projectTitle: 'Acme Commerce Platform',
      teamMemberId: 'm1',
      teamMemberName: 'Nabil',
      amount: 500,
      currency: 'USD',
      status: PayoutStatus.paid,
      paidAt: now,
      createdAt: now,
    ),
  ];
  store.infraAssets = [
    InfraAsset(
      id: 'i1',
      projectId: 'p1',
      projectTitle: 'Acme Commerce Platform',
      assetType: InfraAssetType.domain,
      name: 'acme.shop',
      provider: 'Cloudflare',
      renewalDate: DateTime(today.year, today.month, today.day + 5),
      billingCycle: BillingCycle.yearly,
      cost: 18,
      currency: 'USD',
      paidBy: PaidBy.agency,
      createdAt: now,
      updatedAt: now,
    ),
  ];
  store.expenses = [
    ExpenseEntry(
      id: 'ex1',
      projectId: 'p1',
      projectTitle: 'Acme Commerce Platform',
      scope: ExpenseScope.project,
      title: 'Domain acme.shop',
      category: ExpenseCategory.domainHosting,
      amount: 18,
      currency: 'USD',
      expenseDate: today,
      vendor: 'Cloudflare',
      createdAt: now,
      updatedAt: now,
    ),
    ExpenseEntry(
      id: 'ex2',
      scope: ExpenseScope.ownerWithdrawal,
      title: 'Owner Draw',
      category: ExpenseCategory.ownerWithdrawal,
      amount: 300,
      currency: 'USD',
      expenseDate: today,
      createdAt: now,
      updatedAt: now,
    ),
    ExpenseEntry(
      id: 'ex3',
      scope: ExpenseScope.salaryExpense,
      title: 'Part-time commute',
      category: ExpenseCategory.jobExpense,
      amount: 60,
      currency: 'USD',
      expenseDate: today,
      createdAt: now,
      updatedAt: now,
    ),
  ];
  store.incomes = [
    IncomeEntry(
      id: 'inc1',
      sourceType: IncomeSourceType.partTimeSalary,
      title: 'Dec Part-Time Salary',
      employerOrSource: 'Studio X',
      amount: 1200,
      currency: 'USD',
      status: IncomeStatus.received,
      receivedDate: today,
      createdAt: now,
      updatedAt: now,
    ),
    IncomeEntry(
      id: 'inc2',
      sourceType: IncomeSourceType.partTimeSalary,
      title: 'Jan Part-Time Salary',
      employerOrSource: 'Studio X',
      amount: 1200,
      currency: 'USD',
      status: IncomeStatus.expected,
      receivedDate: DateTime(today.year, today.month, today.day + 15),
      createdAt: now,
      updatedAt: now,
    ),
  ];
  store.reminderStates = {
    'hidden:test': ReminderState(
      reminderKey: 'hidden:test',
      status: ReminderStateStatus.snoozed,
      snoozedUntil: now.add(const Duration(days: 2)),
      updatedAt: now,
    ),
  };
  final laptopFirstEmi = DateTime(today.year, today.month - 4, 15);
  store.emiAssets = [
    EmiAsset(
      id: 'emi-1',
      name: 'MacBook Air M3',
      category: EmiAssetCategory.laptop,
      vendorOrLender: 'City Bank',
      purchaseDate: DateTime(today.year, today.month - 5, 15),
      totalPrice: 1200,
      downPayment: 0,
      totalInstallments: 12,
      monthlyEmi: 100,
      currency: 'USD',
      firstEmiDate: laptopFirstEmi,
      createdAt: now,
      updatedAt: now,
    ),
  ];
  store.emiInstallments = [
    for (var i = 1; i <= 12; i++)
      EmiInstallment(
        id: 'emi-1-$i',
        emiAssetId: 'emi-1',
        installmentNumber: i,
        dueDate: DateTime(laptopFirstEmi.year, laptopFirstEmi.month + (i - 1), 15),
        amount: 100,
        status: i <= 4
            ? EmiInstallmentStatus.paid
            : EmiInstallmentStatus.pending,
        paidAt: i <= 4
            ? DateTime(laptopFirstEmi.year, laptopFirstEmi.month + (i - 1), 15)
            : null,
        createdAt: now,
      ),
  ];
  store.noteFolders = [
    NoteFolder(id: 'nf1', name: 'Clients', createdAt: now),
    NoteFolder(id: 'nf2', name: 'Personal', createdAt: now),
  ];
  store.notes = [
    UserNote(
      id: 'n1',
      folderId: 'nf1',
      folderName: 'Clients',
      title: 'Acme Launch Checklist',
      content: 'Double-check Stripe webhook keys and DNS records.',
      checklist: const [
        NoteChecklistItem(id: 'nc1', text: 'Verify SSL', isChecked: true),
        NoteChecklistItem(id: 'nc2', text: 'Send handover doc', isChecked: false),
      ],
      tags: const ['acme', 'launch'],
      colorKey: NoteColorKey.cream,
      isPinned: true,
      isFavorite: true,
      reminderAt: now.add(const Duration(days: 2)),
      createdAt: now,
      updatedAt: now,
    ),
    UserNote(
      id: 'n2',
      folderId: 'nf2',
      folderName: 'Personal',
      title: 'Q1 Learning Plan',
      content: 'Review Postgres indexing and SwiftUI basics.',
      tags: const ['growth'],
      colorKey: NoteColorKey.mint,
      createdAt: now,
      updatedAt: now,
    ),
  ];
  store.recomputeDerivedForTest();
  return store;
}

void main() {
  testWidgets('Populated primary tabs render with zero overflows on desktop & mobile', (
    tester,
  ) async {
    final store = _makePopulatedStore();
    final router = buildAppRouter(store);

    for (final size in const [Size(1280, 800), Size(390, 844)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
      );
      await tester.pump(const Duration(milliseconds: 250));

      for (final route in const [
        '/dashboard',
        '/projects',
        '/clients',
        '/finance',
        '/team',
        '/infra',
        '/notes',
        '/emi',
      ]) {
        router.go(route);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull, reason: 'Failed on $route at $size');
      }
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    router.dispose();
    store.dispose();
  });

  testWidgets('RemindersView shows active alerts and Hidden (snoozed) toggle', (
    tester,
  ) async {
    final store = _makePopulatedStore();
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: RemindersView(store: store),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('acme.shop'), findsOneWidget);
    expect(find.text('Hidden (1)'), findsOneWidget);

    await tester.tap(find.text('Hidden (1)'));
    await tester.pumpAndSettle();
    expect(find.text('hidden:test'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    store.dispose();
  });

  testWidgets('SettingsView renders notification controls and Neon card cleanly', (
    tester,
  ) async {
    final store = _makePopulatedStore();
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SettingsView(store: store),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('General'), findsOneWidget);
    expect(find.text('AI & Voice'), findsOneWidget);
    expect(find.text('Bubble & Notifications'), findsOneWidget);
    expect(find.text('Send Test Notification'), findsOneWidget);
    expect(find.text('Security & Cloud'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    store.dispose();
  });

  testWidgets('SuperUserSetupView validates required inputs and renders cleanly', (
    tester,
  ) async {
    final store = ErpStore(
      envConfig: EnvConfig(databaseUrl: null, source: EnvUrlSource.none),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SuperUserSetupView(store: store),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Create Super Admin'), findsOneWidget);
    await tester.tap(find.text('Create Super Admin Account'));
    await tester.pumpAndSettle();
    expect(find.text('Name is required.'), findsOneWidget);
    expect(find.text('Email is required.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    store.dispose();
  });

  testWidgets('LoginView displays biometric unlock button when enabled', (
    tester,
  ) async {
    final store = ErpStore(
      envConfig: EnvConfig(databaseUrl: null, source: EnvUrlSource.none),
    )
      ..biometricHardwareAvailable = true
      ..biometricEnabled = true
      ..biometricLabel = 'Fingerprint';

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: LoginView(store: store),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unlock with Fingerprint'), findsOneWidget);
    expect(find.text('OR SIGN IN WITH EMAIL'), findsOneWidget);
    expect(tester.takeException(), isNull);
    store.dispose();
  });

  testWidgets('AnimatedSplashView renders cleanly on mobile & desktop', (
    tester,
  ) async {
    for (final size in const [Size(390, 844), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const AnimatedSplashView(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('ShipSprint'), findsOneWidget);
      expect(find.byType(BrandLogo), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('Projects, Finance (audit cards & table), and Team render cleanly across all breakpoints', (
    tester,
  ) async {
    final store = _makePopulatedStore();
    for (final size in const [
      Size(360, 800), // Small phone
      Size(390, 844), // Standard phone
      Size(768, 1024), // Tablet
      Size(1280, 800), // Desktop
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      // ProjectsView shows +$2K extra badge cleanly
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: ProjectsView(store: store)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('extra'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'ProjectsView at $size');

      // FinanceView across all 5 tabs: Payments, Expenses, Salary, Payouts, Profit
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: FinanceView(store: store)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
      expect(find.text('Total Spent'), findsOneWidget);
      await tester.tap(find.text('Salary'));
      await tester.pumpAndSettle();
      expect(find.text('Net Salary'), findsOneWidget);
      await tester.tap(find.text('Payouts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profit'));
      await tester.pumpAndSettle();
      if (size.width < 800) {
        expect(find.text('Portfolio Audit Total'), findsOneWidget);
      } else {
        expect(find.byType(DataTable), findsOneWidget);
      }
      expect(tester.takeException(), isNull, reason: 'FinanceView at $size');

      // TeamView shows summary card + member earned/paid/owed
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: TeamView(store: store)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Members'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'TeamView at $size');
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    store.dispose();
  });

  testWidgets(
      'AdaptiveShellScaffold desktop renders BrandLogo and AI button without overflow',
      (tester) async {
    final store = _makePopulatedStore();
    final router = buildAppRouter(store);

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(BrandLogo), findsWidgets);
    expect(find.text('AI'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    router.dispose();
    store.dispose();
  });

  testWidgets(
      'ProjectsView renders quick-jump chips and 2-column desktop layout cleanly',
      (tester) async {
    final store = _makePopulatedStore();
    final baseProject = store.projects.first;
    final now = DateTime.now();
    store.projects = [
      baseProject,
      Project(
        id: 'p2',
        clientId: 'c1',
        clientName: 'Sarah Rahman',
        title: 'Mobile Companion App',
        projectType: ProjectType.mobileApp,
        status: ProjectStatus.active,
        agreedBudget: 3200,
        currency: 'USD',
        startDate: DateTime(now.year, now.month, now.day - 5),
        originalEndDate: DateTime(now.year, now.month, now.day + 25),
        currentEndDate: DateTime(now.year, now.month, now.day + 25),
        createdAt: now,
        updatedAt: now,
      ),
    ];
    store.recomputeDerivedForTest();

    for (final size in const [
      Size(360, 800),
      Size(1280, 800),
      Size(1440, 900),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: ProjectsView(store: store)),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Sprints'), findsNWidgets(2));
      expect(find.text('Ledger'), findsNWidgets(2));
      expect(find.text('Team'), findsNWidgets(2));
      if (size.width >= 760) {
        expect(find.text('New Project'), findsOneWidget);
      }
      expect(tester.takeException(), isNull, reason: 'ProjectsView at $size');
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    store.dispose();
  });

  testWidgets(
      'ProjectDetailView Sprints tab renders command header, status chips, and inline goal bar across breakpoints',
      (tester) async {
    final store = _makePopulatedStore();
    for (final size in const [
      Size(360, 800),
      Size(390, 844),
      Size(1280, 800),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: ProjectDetailView(
            store: store,
            projectId: 'p1',
            initialTab: 1,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Auto-Split'), findsOneWidget);
      expect(find.text('Add Sprint'), findsWidgets);
      expect(find.text('Planned'), findsOneWidget);
      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Add a goal & press Enter...'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Sprints tab at $size');
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    store.dispose();
  });

  testWidgets(
      'EmiAssetsView renders independent banner, summary tiles, Pay EMI action, and schedule across breakpoints',
      (tester) async {
    final store = _makePopulatedStore();
    for (final size in const [
      Size(360, 800),
      Size(390, 844),
      Size(1280, 800),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: EmiAssetsView(key: ValueKey(size), store: store),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.textContaining('Independent EMI Tracker'),
        findsOneWidget,
      );
      expect(find.text('Monthly EMI'), findsOneWidget);
      expect(find.text('Total Paid'), findsOneWidget);
      expect(find.text('Total Remaining'), findsOneWidget);
      expect(find.text('Asset Value'), findsOneWidget);
      expect(find.text('MacBook Air M3'), findsOneWidget);
      expect(find.text('Pay EMI #5'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'EmiAssetsView at $size');

      // Expand schedule and ensure zero overflow
      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Schedule (4/12)'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.textContaining('EMI #12'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Expanded schedule at $size');
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    store.dispose();
  });

  testWidgets(
      'NotesView renders Samsung Notes layout, folders, pinned section & grid/list toggle across breakpoints',
      (tester) async {
    final store = _makePopulatedStore();
    for (final size in const [
      Size(360, 800),
      Size(390, 844),
      Size(1280, 800),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: NotesView(key: ValueKey(size), store: store),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('All notes'), findsWidgets);
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.text('Acme Launch Checklist'), findsOneWidget);
      expect(find.text('Q1 Learning Plan'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'NotesView grid at $size');

      await tester.tap(find.byTooltip('List view'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull, reason: 'NotesView list at $size');
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    store.dispose();
  });
}

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/config/env_config.dart';
import '../../core/utils/db_parsers.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/client_repository.dart';
import '../../data/repositories/emi_repository.dart';
import '../../data/repositories/expense_repository.dart';
import '../../data/repositories/infra_repository.dart';
import '../../data/repositories/note_repository.dart';
import '../../data/repositories/payment_repository.dart';
import '../../data/repositories/project_repository.dart';
import '../../data/repositories/reminder_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/sprint_repository.dart';
import '../../data/repositories/team_repository.dart';
import '../../data/services/biometric_auth_service.dart';
import '../../data/services/database_service.dart';
import '../../data/services/database_service_factory.dart';
import '../../data/services/notification_service.dart';
import '../../data/services/schema_migration_service.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/client.dart';
import '../../domain/models/emi_asset.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/infra_asset.dart';
import '../../domain/models/payment.dart';
import '../../domain/models/project.dart';
import '../../domain/models/reminder.dart';
import '../../domain/models/sprint.dart';
import '../../domain/models/team.dart';
import '../../domain/models/user_note.dart';
import '../../domain/use_cases/commission_calculator_use_case.dart';
import '../../domain/use_cases/dashboard_analytics_use_case.dart';
import '../../domain/use_cases/emi_calculator_use_case.dart';
import '../../domain/use_cases/reminder_engine_use_case.dart';
import '../../domain/use_cases/sprint_delay_use_case.dart';
import 'ai_manager_store.dart';

enum ConnectionStatus { initializing, needsSetup, connecting, ready, error }

enum AuthStatus { unknown, needsSuperUserSetup, locked, authenticated }

class ErpStore extends ChangeNotifier {
  ErpStore({
    required this.envConfig,
    AppNotificationService? notificationService,
    BiometricAuthService? biometricService,
    AiManagerStore? aiManager,
  })  : notificationService = notificationService ?? NoOpNotificationService(),
        biometricService = biometricService ?? NoOpBiometricAuthService(),
        aiManager = aiManager ?? AiManagerStore();

  final EnvConfig envConfig;
  final AppNotificationService notificationService;
  final BiometricAuthService biometricService;
  final AiManagerStore aiManager;
  Timer? _autoRefreshTimer;

  final SprintDelayUseCase delayUseCase = const SprintDelayUseCase();
  final CommissionCalculatorUseCase commissionUseCase =
      const CommissionCalculatorUseCase();
  final ReminderEngineUseCase reminderUseCase = const ReminderEngineUseCase();
  final DashboardAnalyticsUseCase analyticsUseCase =
      const DashboardAnalyticsUseCase();
  final EmiCalculatorUseCase emiUseCase = const EmiCalculatorUseCase();

  ConnectionStatus _status = ConnectionStatus.initializing;
  ConnectionStatus get status => _status;

  AuthStatus _authStatus = AuthStatus.unknown;
  AuthStatus get authStatus => _authStatus;

  AppUser? _currentUser;
  AppUser? get currentUser => _currentUser;

  bool biometricHardwareAvailable = false;
  bool biometricEnabled = false;
  String biometricLabel = 'Biometrics';
  String? savedBiometricEmail;

  String? _connectionError;
  String? get connectionError => _connectionError;

  Duration? _lastLatency;
  Duration? get lastLatency => _lastLatency;

  List<String> _appliedMigrations = const [];
  List<String> get appliedMigrations => _appliedMigrations;

  bool _isRefreshing = false;
  bool get isRefreshing => _isRefreshing;

  String? _dataError;
  String? get dataError => _dataError;

  DatabaseService? _db;
  SchemaMigrationService? _migrationService;

  late AuthRepository authRepo;
  late SettingsRepository settingsRepo;
  late ClientRepository clientRepo;
  late ProjectRepository projectRepo;
  late SprintRepository sprintRepo;
  late PaymentRepository paymentRepo;
  late TeamRepository teamRepo;
  late InfraRepository infraRepo;
  late ExpenseRepository expenseRepo;
  late EmiRepository emiRepo;
  late NoteRepository noteRepo;
  late ReminderRepository reminderRepo;

  // Cached agency snapshot
  AppSettings settings = const AppSettings();
  List<ClientWithStats> clients = const [];
  List<Project> projects = const [];
  List<ProjectExtraCost> extraCosts = const [];
  List<Sprint> sprints = const [];
  List<ClientPayment> payments = const [];
  List<TeamMember> teamMembers = const [];
  List<ProjectAssignment> assignments = const [];
  List<MemberPayout> payouts = const [];
  List<InfraAsset> infraAssets = const [];
  List<ExpenseEntry> expenses = const [];
  List<IncomeEntry> incomes = const [];
  Map<String, ReminderState> reminderStates = const {};

  // Independent EMI Tracker snapshot (strictly isolated from main ERP calculations)
  List<EmiAsset> emiAssets = const [];
  List<EmiInstallment> emiInstallments = const [];
  List<EmiAssetSummary> emiSummaries = const [];
  EmiPortfolioSummary emiPortfolio = EmiPortfolioSummary.empty;

  // Samsung Notes–style user notes (available to AI context, isolated from financials)
  List<NoteFolder> noteFolders = const [];
  List<UserNote> notes = const [];

  // Derived computations
  Map<String, ProjectFinancials> projectFinancials = const {};
  List<AssignmentFinancials> assignmentFinancials = const [];
  List<AlertItem> alerts = const [];
  DashboardAnalytics analytics = DashboardAnalytics.empty;

  int get urgentAlertCount => alerts
      .where((a) =>
          a.severity == AlertSeverity.critical ||
          a.severity == AlertSeverity.urgent)
      .length;

  Future<void> initialize() async {
    if (kIsWeb) {
      _status = ConnectionStatus.needsSetup;
      _connectionError =
          'Flutter Web browsers cannot open raw PostgreSQL TCP sockets. '
          'Run on macOS, Windows, Android, or iOS for direct Neon connection, '
          'or plug in an HTTP adapter (Neon Data API / backend proxy) for Web.';
      notifyListeners();
      return;
    }

    if (!envConfig.hasUrl) {
      _status = ConnectionStatus.needsSetup;
      _connectionError = null;
      notifyListeners();
      return;
    }

    await connectWithUrl(envConfig.databaseUrl!, persist: false);
  }

  Future<bool> connectWithUrl(String rawUrl, {bool persist = true}) async {
    final validationError = EnvConfig.validateUrl(rawUrl);
    if (validationError != null) {
      _connectionError = validationError;
      _status = ConnectionStatus.needsSetup;
      notifyListeners();
      return false;
    }

    _status = ConnectionStatus.connecting;
    _connectionError = null;
    notifyListeners();

    final previousDb = _db;
    DatabaseService? nextDb;
    try {
      final cleaned = rawUrl.trim();
      final uri = Uri.tryParse(cleaned);
      final isPooler =
          uri?.host.contains('-pooler.') ?? cleaned.contains('-pooler.');

      nextDb = createDatabaseService(
        connectionUrl: cleaned,
        isPooler: isPooler,
      );

      final latency = await nextDb.ping();
      final migrationSvc = SchemaMigrationService(nextDb);
      await migrationSvc.ensureMigrated();
      final versions = await migrationSvc.getAppliedVersions();

      if (persist) {
        await envConfig.saveUrl(cleaned);
      }

      _db = nextDb;
      _migrationService = migrationSvc;
      _lastLatency = latency;
      _appliedMigrations = versions;

      authRepo = AuthRepository(nextDb);
      settingsRepo = SettingsRepository(nextDb);
      clientRepo = ClientRepository(nextDb);
      projectRepo = ProjectRepository(nextDb);
      sprintRepo = SprintRepository(nextDb);
      paymentRepo = PaymentRepository(nextDb);
      teamRepo = TeamRepository(nextDb);
      infraRepo = InfraRepository(nextDb);
      expenseRepo = ExpenseRepository(nextDb);
      emiRepo = EmiRepository(nextDb);
      noteRepo = NoteRepository(nextDb);
      reminderRepo = ReminderRepository(nextDb);

      await previousDb?.close();
      await notificationService.initialize();

      // Check biometric support & saved preference
      biometricHardwareAvailable = await biometricService.isHardwareAvailable();
      biometricLabel = await biometricService.getBiometricLabel();
      biometricEnabled =
          biometricHardwareAvailable && await biometricService.isEnabled();
      savedBiometricEmail = await biometricService.savedEmail();

      // Require first-user super admin setup OR login on every launch
      final hasUser = await authRepo.hasAnySuperUser();
      _currentUser = null;
      _authStatus =
          hasUser ? AuthStatus.locked : AuthStatus.needsSuperUserSetup;

      _status = ConnectionStatus.ready;
      notifyListeners();
      return true;
    } catch (e) {
      await nextDb?.close();
      _connectionError = e.toString();
      _status = ConnectionStatus.needsSetup;
      notifyListeners();
      return false;
    }
  }

  Future<String?> registerSuperUser({
    required String fullName,
    required String email,
    required String password,
    bool enableBiometric = false,
  }) async {
    try {
      final user = await authRepo.createSuperUser(
        fullName: fullName,
        email: email,
        password: password,
      );
      if (enableBiometric && biometricHardwareAvailable) {
        await biometricService.enableForUser(user);
        biometricEnabled = true;
        savedBiometricEmail = user.email;
      }
      _currentUser = user;
      _authStatus = AuthStatus.authenticated;
      notifyListeners();
      await refreshAll(silent: true);
      if (_db != null) {
        await aiManager.attach(db: _db!, erpStore: this);
      }
      _startAutoRefreshTimer();
      return null;
    } catch (e) {
      return _cleanError(e);
    }
  }

  Future<String?> loginWithPassword({
    required String email,
    required String password,
    bool enableBiometric = false,
  }) async {
    try {
      final user = await authRepo.authenticate(
        email: email,
        password: password,
      );
      if (user == null) {
        return 'Invalid email or password.';
      }
      if (enableBiometric && biometricHardwareAvailable) {
        await biometricService.enableForUser(user);
        biometricEnabled = true;
        savedBiometricEmail = user.email;
      }
      _currentUser = user;
      _authStatus = AuthStatus.authenticated;
      notifyListeners();
      await refreshAll(silent: true);
      if (_db != null) {
        await aiManager.attach(db: _db!, erpStore: this);
      }
      _startAutoRefreshTimer();
      return null;
    } catch (e) {
      return _cleanError(e);
    }
  }

  Future<String?> loginWithBiometrics() async {
    if (!biometricHardwareAvailable || !biometricEnabled) {
      return 'Biometric login is not enabled on this device.';
    }
    try {
      final savedId = await biometricService.savedUserId();
      if (savedId == null) {
        await biometricService.disable();
        biometricEnabled = false;
        savedBiometricEmail = null;
        notifyListeners();
        return 'Please sign in with your password once to re-enable $biometricLabel.';
      }
      final verified = await biometricService.authenticate(
        reason: 'Unlock ${settings.agencyName} ERP',
      );
      if (!verified) {
        return 'Biometric verification was cancelled or failed.';
      }
      final user = await authRepo.findActiveUserById(savedId);
      if (user == null) {
        await biometricService.disable();
        biometricEnabled = false;
        savedBiometricEmail = null;
        notifyListeners();
        return 'Account not found or inactive. Sign in with email and password.';
      }
      _currentUser = user;
      _authStatus = AuthStatus.authenticated;
      notifyListeners();
      await refreshAll(silent: true);
      if (_db != null) {
        await aiManager.attach(db: _db!, erpStore: this);
      }
      _startAutoRefreshTimer();
      return null;
    } catch (e) {
      return _cleanError(e);
    }
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    if (!enabled) {
      await biometricService.disable();
      biometricEnabled = false;
      savedBiometricEmail = null;
      notifyListeners();
      return;
    }
    final user = _currentUser;
    if (user == null || !biometricHardwareAvailable) return;
    final verified = await biometricService.authenticate(
      reason: 'Confirm your identity to enable $biometricLabel login',
    );
    if (!verified) return;
    await biometricService.enableForUser(user);
    biometricEnabled = true;
    savedBiometricEmail = user.email;
    notifyListeners();
  }

  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _currentUser;
    if (user == null) return 'Not signed in.';
    try {
      await authRepo.changePassword(
        userId: user.id,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      return null;
    } catch (e) {
      return _cleanError(e);
    }
  }

  void lockAndLogout() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
    aiManager.detach();
    _currentUser = null;
    _authStatus = AuthStatus.locked;
    notifyListeners();
  }

  String _cleanError(Object e) {
    final msg = e.toString();
    if (msg.startsWith('Invalid argument(s): ')) {
      return msg.replaceFirst('Invalid argument(s): ', '');
    }
    if (msg.startsWith('Bad state: ')) {
      return msg.replaceFirst('Bad state: ', '');
    }
    return msg;
  }

  Future<Duration> testCurrentConnection() async {
    final db = _db;
    if (db == null) {
      throw StateError('No active database connection.');
    }
    final latency = await db.ping();
    _lastLatency = latency;
    notifyListeners();
    return latency;
  }

  Future<void> seedDemoData() async {
    final svc = _migrationService;
    if (svc == null) return;
    await svc.seedDemoData();
    await refreshAll();
  }

  Future<void> refreshAll({bool silent = false}) async {
    if (_db == null) return;
    if (!silent) {
      _isRefreshing = true;
      _dataError = null;
      notifyListeners();
    }

    try {
      final results = await Future.wait([
        settingsRepo.getSettings(),
        clientRepo.getClientsWithStats(),
        projectRepo.getAllProjects(),
        projectRepo.getAllExtraCosts(),
        sprintRepo.getAllSprints(),
        paymentRepo.getAllPayments(),
        teamRepo.getMembers(),
        teamRepo.getAllAssignments(),
        teamRepo.getAllPayouts(),
        infraRepo.getAllAssets(),
        expenseRepo.getAllExpenses(),
        expenseRepo.getAllIncomes(),
        reminderRepo.getReminderStates(),
        emiRepo.getAllAssets(),
        emiRepo.getAllInstallments(),
        noteRepo.getFolders(),
        noteRepo.getAllNotes(),
      ]);

      settings = results[0] as AppSettings;
      clients = results[1] as List<ClientWithStats>;
      projects = results[2] as List<Project>;
      extraCosts = results[3] as List<ProjectExtraCost>;
      sprints = results[4] as List<Sprint>;
      payments = results[5] as List<ClientPayment>;
      teamMembers = results[6] as List<TeamMember>;
      assignments = results[7] as List<ProjectAssignment>;
      payouts = results[8] as List<MemberPayout>;
      infraAssets = results[9] as List<InfraAsset>;
      expenses = results[10] as List<ExpenseEntry>;
      incomes = results[11] as List<IncomeEntry>;
      reminderStates = results[12] as Map<String, ReminderState>;
      emiAssets = results[13] as List<EmiAsset>;
      emiInstallments = results[14] as List<EmiInstallment>;
      noteFolders = results[15] as List<NoteFolder>;
      notes = results[16] as List<UserNote>;

      _recomputeDerived();
      _dataError = null;
      await notificationService.syncAlertsAndSchedules(
        alerts: alerts,
        projects: projects,
        sprints: sprints,
        payments: payments,
        infraAssets: infraAssets,
      );
      await aiManager.runProactiveCheckin();
    } catch (e) {
      _dataError = e.toString();
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
  }

  void _recomputeDerived() {
    final pf = <String, ProjectFinancials>{};
    final allAf = <AssignmentFinancials>[];

    for (final project in projects) {
      final fin = commissionUseCase.calculateProjectFinancials(
        project: project,
        payments: payments,
        assignments: assignments,
        payouts: payouts,
        infraAssets: infraAssets,
        extraCosts: extraCosts,
        expenses: expenses,
      );
      pf[project.id] = fin;

      final afList = commissionUseCase.calculateProjectAssignments(
        project: project,
        totalCollected: fin.totalReceived,
        agencyInfraExpenses: fin.agencyInfraCost,
        assignments: assignments,
        payouts: payouts,
        extraCosts: extraCosts,
        expenses: expenses,
      );
      allAf.addAll(afList);
    }

    final now = DateTime.now();
    projectFinancials = pf;
    assignmentFinancials = allAf;
    alerts = reminderUseCase.buildAlerts(
      now: now,
      settings: settings,
      projects: projects,
      sprints: sprints,
      payments: payments,
      assignments: allAf,
      payouts: payouts,
      infraAssets: infraAssets,
      states: reminderStates,
    );
    analytics = analyticsUseCase.compute(
      now: now,
      projects: projects,
      projectFinancials: pf,
      payments: payments,
      payouts: payouts,
      infraAssets: infraAssets,
      alerts: alerts,
      expenses: expenses,
      incomes: incomes,
    );

    // Strictly independent EMI calculations — never feed into ERP KPIs, cash flow, or alerts.
    final computedEmi = emiAssets
        .map((a) => emiUseCase.summarizeAsset(a, emiInstallments, now: now))
        .toList();
    emiSummaries = computedEmi;
    emiPortfolio = emiUseCase.summarizePortfolio(
      computedEmi,
      defaultCurrency: settings.defaultCurrency,
    );
  }

  List<ProjectOverview> get projectOverviews {
    final today = dateOnly(DateTime.now());
    return projects.map((p) {
      final ps = sprints.where((s) => s.projectId == p.id).toList()
        ..sort((a, b) => a.sprintNumber.compareTo(b.sprintNumber));
      final completed = ps.where((s) => s.isCompleted).length;
      final active = ps.where((s) => !s.isCompleted).toList();
      final next = active.isEmpty ? null : active.first;
      final fin = projectFinancials[p.id] ??
          commissionUseCase.calculateProjectFinancials(
            project: p,
            payments: payments,
            assignments: assignments,
            payouts: payouts,
            infraAssets: infraAssets,
            extraCosts: extraCosts,
            expenses: expenses,
          );

      assert(today.year > 2000);
      return ProjectOverview(
        project: p,
        financials: fin,
        totalSprints: ps.length,
        completedSprints: completed,
        nextActiveSprintTitle: next?.title,
        nextActiveSprintEndDate: next?.currentEndDate,
        nextActiveSprintStatus: next?.status.label,
      );
    }).toList();
  }

  List<TeamMemberSummary> get teamMemberSummaries {
    return teamMembers.map((member) {
      final memberAssignments = assignmentFinancials
          .where((af) => af.assignment.teamMemberId == member.id)
          .toList();
      final earned = memberAssignments.fold<double>(
        0.0,
        (sum, af) => sum + af.accruedAmount,
      );
      final paid = memberAssignments.fold<double>(
        0.0,
        (sum, af) => sum + af.paidAmount,
      );
      final owed = memberAssignments.fold<double>(
        0.0,
        (sum, af) => sum + af.remainingPayable,
      );
      return TeamMemberSummary(
        member: member,
        assignmentCount: memberAssignments.length,
        totalEarned: earned,
        totalPaid: paid,
        totalOwed: owed,
      );
    }).toList();
  }

  double get totalCollectedAll => projectFinancials.values
      .fold<double>(0.0, (sum, f) => sum + f.totalReceived);

  double get totalReceivableAll => projectFinancials.values
      .fold<double>(0.0, (sum, f) => sum + f.remainingFromClient);

  double get totalOwedToTeamAll => projectFinancials.values
      .fold<double>(0.0, (sum, f) => sum + f.totalOwedTeamCost);

  double get totalActualProfitAll => projectFinancials.values
      .fold<double>(0.0, (sum, f) => sum + f.actualNetProfit);

  double get totalProjectExpensesAll => expenses
      .where((e) => e.isProjectExpense)
      .fold<double>(0.0, (sum, e) => sum + e.amount);

  double get totalGlobalExpensesAll => expenses
      .where((e) => e.isGlobalExpense)
      .fold<double>(0.0, (sum, e) => sum + e.amount);

  double get totalSalaryReceivedAll => incomes
      .where((i) => i.isReceived)
      .fold<double>(0.0, (sum, i) => sum + i.amount);

  double get netCashOnHand => analytics.netCashOnHand;

  int get activeProjectCount => projects.where((p) => !p.isFinished).length;

  int get delayedProjectCount =>
      projects.where((p) => !p.isFinished && p.isDelayed).length;

  /// Public hook for tests that populate in-memory snapshots directly.
  void recomputeDerivedForTest() {
    _recomputeDerived();
    notifyListeners();
  }

  void _startAutoRefreshTimer() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = Timer.periodic(
      const Duration(minutes: 15),
      (_) {
        if (_db != null &&
            _authStatus == AuthStatus.authenticated &&
            !_isRefreshing) {
          refreshAll(silent: true);
        }
      },
    );
  }

  Future<void> disconnectAndClearSavedUrl() async {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
    await envConfig.clearSavedUrl();
    await _db?.close();
    _db = null;
    _currentUser = null;
    _authStatus = AuthStatus.unknown;
    _status = ConnectionStatus.needsSetup;
    notifyListeners();
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    aiManager.dispose();
    _db?.close();
    super.dispose();
  }
}

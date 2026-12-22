import 'package:flutter/services.dart' show rootBundle;

import '../../core/utils/db_parsers.dart';
import 'database_service.dart';

class SchemaMigrationService {
  const SchemaMigrationService(this._db);

  final DatabaseService _db;
  static const String initialVersion = '001_initial_schema';
  static const List<(String, String)> _migrations = [
    ('001_initial_schema', 'assets/migrations/001_initial_schema.sql'),
    ('002_auth_users', 'assets/migrations/002_auth_users.sql'),
    ('003_ai_manager', 'assets/migrations/003_ai_manager.sql'),
    ('004_ai_proposals', 'assets/migrations/004_ai_proposals.sql'),
    ('005_ai_memories', 'assets/migrations/005_ai_memories.sql'),
    ('006_project_extra_costs', 'assets/migrations/006_project_extra_costs.sql'),
    ('007_expenses_and_salary', 'assets/migrations/007_expenses_and_salary.sql'),
    ('008_emi_assets', 'assets/migrations/008_emi_assets.sql'),
    ('009_notes', 'assets/migrations/009_notes.sql'),
  ];

  Future<List<String>> ensureMigrated() async {
    await _db.execute('''
      CREATE TABLE IF NOT EXISTS schema_migrations (
        version    TEXT PRIMARY KEY,
        applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');

    final appliedRows = await _db.query('SELECT version FROM schema_migrations');
    final applied = appliedRows.map((r) => parseDbString(r['version'])).toSet();

    final newlyApplied = <String>[];
    for (final (version, assetPath) in _migrations) {
      if (applied.contains(version)) continue;
      final sql = await rootBundle.loadString(assetPath);
      final statements = splitSqlStatements(sql);
      await _db.runTx((tx) async {
        for (final stmt in statements) {
          await tx.execute(stmt);
        }
        await tx.execute(
          'INSERT INTO schema_migrations (version) VALUES (@version) ON CONFLICT (version) DO NOTHING',
          params: {'version': version},
        );
      });
      newlyApplied.add(version);
    }

    return newlyApplied;
  }

  Future<List<String>> getAppliedVersions() async {
    final rows = await _db.query(
      'SELECT version FROM schema_migrations ORDER BY version ASC',
    );
    return rows.map((r) => parseDbString(r['version'])).toList();
  }

  static List<String> splitSqlStatements(String rawSql) {
    final cleanedLines = rawSql
        .split('\n')
        .map((line) {
          final trimmed = line.trim();
          if (trimmed.startsWith('--')) return '';
          return line;
        })
        .join('\n');

    return cleanedLines
        .split(';')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  /// Inserts realistic agency sample records (only when triggered by user from Settings).
  Future<void> seedDemoData() async {
    final existing = await _db.query('SELECT COUNT(*)::int AS cnt FROM clients');
    if (parseDbInt(existing.firstOrNull?['cnt']) > 0) {
      return;
    }

    final today = dateOnly(DateTime.now());
    String d(int offset) => formatSqlDate(addCalendarDays(today, offset));

    await _db.runTx((tx) async {
      // Clients
      final c1Rows = await tx.query(
        '''
        INSERT INTO clients (name, company, email, phone, contact_channel, notes)
        VALUES (@name, @company, @email, @phone, @channel, @notes)
        RETURNING id
        ''',
        params: {
          'name': 'Sarah Rahman',
          'company': 'Acme Commerce',
          'email': 'sarah@acmecommerce.example',
          'phone': '+1 555-0142',
          'channel': 'WhatsApp',
          'notes': 'Prefers weekly Friday sprint demos.',
        },
      );
      final c1 = parseDbString(c1Rows.first['id']);

      final c2Rows = await tx.query(
        '''
        INSERT INTO clients (name, company, email, phone, contact_channel, notes)
        VALUES (@name, @company, @email, @phone, @channel, @notes)
        RETURNING id
        ''',
        params: {
          'name': 'David Chen',
          'company': 'Orbit Logistics',
          'email': 'david@orbitlogistics.example',
          'phone': '+1 555-0198',
          'channel': 'Slack',
          'notes': 'Automation workflow client referred by Alex.',
        },
      );
      final c2 = parseDbString(c2Rows.first['id']);

      // Team Members
      final m1Rows = await tx.query(
        '''
        INSERT INTO team_members (name, primary_role, email, payout_details)
        VALUES (@name, @role, @email, @payout)
        RETURNING id
        ''',
        params: {
          'name': 'Nabil Hossain',
          'role': 'developer',
          'email': 'nabil@devstudio.example',
          'payout': 'Wise / Bank Transfer',
        },
      );
      final m1 = parseDbString(m1Rows.first['id']);

      final m2Rows = await tx.query(
        '''
        INSERT INTO team_members (name, primary_role, email, payout_details)
        VALUES (@name, @role, @email, @payout)
        RETURNING id
        ''',
        params: {
          'name': 'Alex Rivera',
          'role': 'commission_partner',
          'email': 'alex@referrals.example',
          'payout': 'PayPal / Bank',
        },
      );
      final m2 = parseDbString(m2Rows.first['id']);

      // Projects
      final p1Rows = await tx.query(
        '''
        INSERT INTO projects (
          client_id, title, project_type, requirements, status,
          agreed_budget, currency, start_date, original_end_date, current_end_date, total_delay_days
        )
        VALUES (
          @cid, @title, @type, @req, 'active',
          5000, 'USD', @start, @origEnd, @currEnd, 3
        )
        RETURNING id
        ''',
        params: {
          'cid': c1,
          'title': 'Acme E-Commerce Platform',
          'type': 'web_app',
          'req': 'Multi-vendor storefront, Stripe checkout, admin order analytics, inventory sync.',
          'start': d(-25),
          'origEnd': d(35),
          'currEnd': d(38),
        },
      );
      final p1 = parseDbString(p1Rows.first['id']);

      final p2Rows = await tx.query(
        '''
        INSERT INTO projects (
          client_id, title, project_type, requirements, status,
          agreed_budget, currency, start_date, original_end_date, current_end_date, total_delay_days
        )
        VALUES (
          @cid, @title, @type, @req, 'active',
          3200, 'USD', @start, @origEnd, @currEnd, 0
        )
        RETURNING id
        ''',
        params: {
          'cid': c2,
          'title': 'Orbit Invoice Automation',
          'type': 'automation',
          'req': 'Automated PDF invoice parsing, webhook dispatch, Slack alerts, nightly reconciliation.',
          'start': d(-10),
          'origEnd': d(28),
          'currEnd': d(28),
        },
      );
      final p2 = parseDbString(p2Rows.first['id']);

      // Sprints for Project 1
      final s1Rows = await tx.query(
        '''
        INSERT INTO sprints (
          project_id, sprint_number, title, summary, status,
          start_date, original_end_date, current_end_date, total_delay_days
        )
        VALUES (@pid, 1, 'Sprint 1: Core Auth & Catalog', 'Authentication, DB schema, product catalog UI', 'delayed', @s, @oe, @ce, 3)
        RETURNING id
        ''',
        params: {'pid': p1, 's': d(-25), 'oe': d(-1), 'ce': d(2)},
      );
      final s1 = parseDbString(s1Rows.first['id']);

      final s2Rows = await tx.query(
        '''
        INSERT INTO sprints (
          project_id, sprint_number, title, summary, status,
          start_date, original_end_date, current_end_date, total_delay_days
        )
        VALUES (@pid, 2, 'Sprint 2: Cart & Checkout', 'Shopping cart state, Stripe payments, email receipts', 'planned', @s, @oe, @ce, 3)
        RETURNING id
        ''',
        params: {'pid': p1, 's': d(3), 'oe': d(18), 'ce': d(21)},
      );
      final s2 = parseDbString(s2Rows.first['id']);

      final s3Rows = await tx.query(
        '''
        INSERT INTO sprints (
          project_id, sprint_number, title, summary, status,
          start_date, original_end_date, current_end_date, total_delay_days
        )
        VALUES (@pid, 3, 'Sprint 3: Admin Analytics & Launch', 'Dashboard reports, QA polish, production deploy', 'planned', @s, @oe, @ce, 3)
        RETURNING id
        ''',
        params: {'pid': p1, 's': d(22), 'oe': d(35), 'ce': d(38)},
      );
      final s3 = parseDbString(s3Rows.first['id']);

      // Sprints for Project 2
      final s4Rows = await tx.query(
        '''
        INSERT INTO sprints (
          project_id, sprint_number, title, summary, status,
          start_date, original_end_date, current_end_date, total_delay_days
        )
        VALUES (@pid, 1, 'Sprint 1: Parser & Queue Pipeline', 'OCR extraction + webhook retry queue', 'in_progress', @s, @oe, @ce, 0)
        RETURNING id
        ''',
        params: {'pid': p2, 's': d(-10), 'oe': d(4), 'ce': d(4)},
      );
      final s4 = parseDbString(s4Rows.first['id']);

      await tx.execute(
        '''
        INSERT INTO sprints (
          project_id, sprint_number, title, summary, status,
          start_date, original_end_date, current_end_date, total_delay_days
        )
        VALUES (@pid, 2, 'Sprint 2: Alerts & Handover', 'Slack integration, monitoring, documentation', 'planned', @s, @oe, @ce, 0)
        ''',
        params: {'pid': p2, 's': d(5), 'oe': d(28), 'ce': d(28)},
      );

      // Delay log for Sprint 1
      await tx.execute(
        '''
        INSERT INTO delay_logs (project_id, sprint_id, extra_days, reason, caused_by, cascaded_to_future)
        VALUES (@pid, @sid, 3, 'Waiting on client Stripe sandbox credentials and brand assets', 'client', TRUE)
        ''',
        params: {'pid': p1, 'sid': s1},
      );

      // Goals
      await tx.execute(
        '''
        INSERT INTO sprint_goals (sprint_id, title, assigned_member_id, is_completed, completed_at, sort_order)
        VALUES
          (@s1, 'PostgreSQL schema & Neon setup', @m1, TRUE, NOW(), 0),
          (@s1, 'JWT Auth & role permissions', @m1, TRUE, NOW(), 1),
          (@s1, 'Product catalog & category filters', @m1, FALSE, NULL, 2),
          (@s2, 'Persistent shopping cart', @m1, FALSE, NULL, 0),
          (@s2, 'Stripe checkout webhook handler', @m1, FALSE, NULL, 1),
          (@s3, 'Revenue & orders dashboard', @m1, FALSE, NULL, 0),
          (@s4, 'PDF text extraction worker', @m1, TRUE, NOW(), 0),
          (@s4, 'Slack webhook notification trigger', @m1, FALSE, NULL, 1)
        ''',
        params: {'s1': s1, 's2': s2, 's3': s3, 's4': s4, 'm1': m1},
      );

      // Client payments (decoupled chunks!)
      await tx.execute(
        '''
        INSERT INTO client_payments (project_id, label, amount, currency, status, paid_at, payment_method, reference_no)
        VALUES
          (@p1, 'Advance Payment', 1500, 'USD', 'received', NOW() - INTERVAL '24 days', 'Wise', 'WS-90412'),
          (@p1, 'Mid-Project Chunk', 1000, 'USD', 'received', NOW() - INTERVAL '7 days', 'Wire', 'TR-44810'),
          (@p2, 'Kickoff Advance', 1200, 'USD', 'received', NOW() - INTERVAL '9 days', 'Stripe', 'CH-8821')
        ''',
        params: {'p1': p1, 'p2': p2},
      );
      await tx.execute(
        '''
        INSERT INTO client_payments (project_id, label, amount, currency, status, due_date, notes)
        VALUES (@p1, 'Next Partial Milestone', 1250, 'USD', 'planned', @due, 'Flexible payment after Sprint 2 demo')
        ''',
        params: {'p1': p1, 'due': d(3)},
      );

      // Team Assignments
      final a1Rows = await tx.query(
        '''
        INSERT INTO project_assignments (project_id, team_member_id, assignment_role, compensation_type, fixed_amount, percentage_rate, notes)
        VALUES (@pid, @mid, 'developer', 'fixed', 1400, 0, 'Backend & Flutter storefront modules')
        RETURNING id
        ''',
        params: {'pid': p1, 'mid': m1},
      );
      final a1 = parseDbString(a1Rows.first['id']);

      await tx.execute(
        '''
        INSERT INTO project_assignments (project_id, team_member_id, assignment_role, compensation_type, fixed_amount, percentage_rate, notes)
        VALUES (@pid, @mid, 'lead_referrer', 'percent_of_collected', 0, 10, '10% referral commission as payments arrive')
        ''',
        params: {'pid': p2, 'mid': m2},
      );

      // Partial Payout to Nabil
      await tx.execute(
        '''
        INSERT INTO member_payouts (assignment_id, project_id, team_member_id, amount, currency, status, paid_at, payment_method, notes)
        VALUES (@aid, @pid, @mid, 600, 'USD', 'paid', NOW() - INTERVAL '10 days', 'Wise', 'First payout chunk')
        ''',
        params: {'aid': a1, 'pid': p1, 'mid': m1},
      );

      // Domains & Hosting
      await tx.execute(
        '''
        INSERT INTO infra_assets (
          project_id, client_id, asset_type, name, provider, renewal_date,
          billing_cycle, cost, currency, paid_by, auto_renew, reminder_days_before, account_hint
        )
        VALUES
          (@p1, @c1, 'domain', 'acmecommerce.shop', 'Cloudflare', @r1, 'yearly', 18, 'USD', 'client', FALSE, 30, 'client-cf-account'),
          (@p1, @c1, 'vps', 'Acme Production VPS', 'DigitalOcean', @r2, 'monthly', 24, 'USD', 'agency', TRUE, 15, 'agency-do-team'),
          (@p2, @c2, 'domain', 'orbit-hooks.io', 'Namecheap', @r3, 'yearly', 42, 'USD', 'client', FALSE, 30, 'orbit-admin')
        ''',
        params: {
          'p1': p1,
          'c1': c1,
          'p2': p2,
          'c2': c2,
          'r1': d(6),
          'r2': d(19),
          'r3': d(55),
        },
      );
    });
  }
}

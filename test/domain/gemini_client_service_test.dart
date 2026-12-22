import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:my_erp/data/services/gemini_client_service.dart';
import 'package:my_erp/domain/models/ai_models.dart';

void main() {
  test('parses text and multiple functionCalls into proposed actions', () async {
    final mockClient = MockClient((req) async {
      expect(req.headers['x-goog-api-key'], 'test-key');
      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Got it Boss! Here is the plan for your approval.'},
                {
                  'functionCall': {
                    'name': 'propose_rebalance_sprint_timeline',
                    'args': {
                      'sprint_id': 's1',
                      'sprint_title': 'Sprint 1',
                      'extra_days': 2,
                      'mode': 'borrow_from_next',
                      'reason': 'Finishing auth module',
                    },
                  },
                },
                {
                  'functionCall': {
                    'name': 'propose_delete_project',
                    'args': {
                      'project_id': 'p_old',
                      'project_title': 'Legacy Site',
                    },
                  },
                },
              ],
            },
          },
        ],
      };
      return http.Response(jsonEncode(payload), 200);
    });

    final service = GeminiClientService(httpClient: mockClient);
    final res = await service.sendTurn(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      erpContext: 'TODAY: 2026-12-22',
      history: const [],
      userMessage: 'Add 2 days to Sprint 1 and delete Legacy Site',
    );

    expect(res.text, contains('Boss'));
    expect(res.proposedActions.length, 2);
    expect(res.proposedActions[0].type, AiActionType.rebalanceSprintTimeline);
    expect(res.proposedActions[0].isDestructive, isFalse);
    expect(res.proposedActions[1].type, AiActionType.deleteProject);
    expect(res.proposedActions[1].isDestructive, isTrue);
  });

  test('sanitizes markdown stars and parses draft_project_proposal tool call', () async {
    final mockClient = MockClient((_) async {
      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': '### Here you go **Boss**!\n* Clean *human* proposal ready.'},
                {
                  'functionCall': {
                    'name': 'draft_project_proposal',
                    'args': {
                      'title': '**Acme** Redesign',
                      'client_name': 'Acme Co',
                      'summary': 'Modern *Flutter* web & mobile rebuild.',
                      'deliverables': ['* Admin panel', 'Mobile app'],
                      'sprint_outline': ['Sprint 1: Core UI', 'Sprint 2: Launch'],
                      'timeline': '4 weeks',
                      'budget': 4500,
                      'currency': 'USD',
                      'payment_terms': '40% advance, 30% mid, 30% final',
                      'next_steps': 'Confirm scope to kick off Monday.',
                    },
                  },
                },
              ],
            },
          },
        ],
      };
      return http.Response(jsonEncode(payload), 200);
    });

    final service = GeminiClientService(httpClient: mockClient);
    final res = await service.sendTurn(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      erpContext: '',
      history: const [],
      userMessage: 'Draft a proposal for Acme',
    );

    expect(res.text.contains('*'), isFalse);
    expect(res.text.contains('#'), isFalse);
    expect(res.text, contains('• Clean human proposal ready.'));
    expect(res.proposal, isNotNull);
    expect(res.proposal!.title, 'Acme Redesign');
    expect(res.proposal!.budget, 4500);
    expect(res.proposal!.deliverables.first, '• Admin panel');
    expect(res.proposal!.toPlainText().contains('*'), isFalse);
  });

  test('throws GeminiApiException with server error message on 401', () async {
    final mockClient = MockClient((_) async {
      return http.Response(
        jsonEncode({
          'error': {'message': 'API key not valid'},
        }),
        401,
      );
    });

    final service = GeminiClientService(httpClient: mockClient);
    expect(
      () => service.sendTurn(
        apiKey: 'bad-key',
        model: 'gemini-2.5-flash',
        erpContext: '',
        history: const [],
        userMessage: 'hi',
      ),
      throwsA(
        isA<GeminiApiException>().having(
          (e) => e.message,
          'message',
          'API key not valid',
        ),
      ),
    );
  });

  test('routes remember_about_boss and forget_memory to memoryUpdates without polluting proposedActions', () async {
    final mockClient = MockClient((_) async {
      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Got it Boss, keeping replies crisp.'},
                {
                  'functionCall': {
                    'name': 'remember_about_boss',
                    'args': {
                      'category': 'communication_style',
                      'memory_key': 'prefers_short_replies',
                      'content': 'Boss prefers **short** plain-text replies.',
                      'confidence': 0.9,
                    },
                  },
                },
                {
                  'functionCall': {
                    'name': 'forget_memory',
                    'args': {
                      'memory_key': 'old_pricing_rule',
                    },
                  },
                },
              ],
            },
          },
        ],
      };
      return http.Response(jsonEncode(payload), 200);
    });

    final service = GeminiClientService(httpClient: mockClient);
    final res = await service.sendTurn(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      erpContext: '',
      history: const [],
      userMessage: 'Keep replies short and drop the old pricing rule.',
    );

    expect(res.proposedActions, isEmpty);
    expect(res.memoryUpdates.length, 2);
    expect(res.memoryUpdates[0].isForget, isFalse);
    expect(res.memoryUpdates[0].category, AiMemoryCategory.communicationStyle);
    expect(res.memoryUpdates[0].memoryKey, 'prefers_short_replies');
    expect(res.memoryUpdates[0].content, 'Boss prefers short plain-text replies.');
    expect(res.memoryUpdates[0].confidence, 0.9);
    expect(res.memoryUpdates[1].isForget, isTrue);
    expect(res.memoryUpdates[1].memoryKey, 'old_pricing_rule');
  });

  test('reflectOnConversation extracts durable memories from recent transcript', () async {
    final mockClient = MockClient((req) async {
      final decoded = jsonDecode(req.body) as Map<String, dynamic>;
      final tools = decoded['tools'] as List;
      final declarations =
          ((tools.first as Map)['functionDeclarations'] as List)
              .map((d) => (d as Map)['name'])
              .toList();
      expect(declarations, containsAll(['remember_about_boss', 'forget_memory']));

      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'functionCall': {
                    'name': 'remember_about_boss',
                    'args': {
                      'category': 'pricing_style',
                      'memory_key': 'default_payment_split',
                      'content': 'Usually bills 40% advance, 30% mid, 30% final.',
                      'confidence': 0.85,
                    },
                  },
                },
              ],
            },
          },
        ],
      };
      return http.Response(jsonEncode(payload), 200);
    });

    final service = GeminiClientService(httpClient: mockClient);
    final updates = await service.reflectOnConversation(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      history: [
        AiChatMessage(
          id: 'u1',
          role: 'user',
          content: 'Use 40/30/30 on all proposals.',
          createdAt: DateTime(2026, 12, 22),
        ),
        AiChatMessage(
          id: 'a1',
          role: 'assistant',
          content: 'On it Boss.',
          createdAt: DateTime(2026, 12, 22),
        ),
      ],
      existingMemories: const [],
    );

    expect(updates.length, 1);
    expect(updates.first.category, AiMemoryCategory.pricingStyle);
    expect(updates.first.memoryKey, 'default_payment_split');
    expect(updates.first.isForget, isFalse);
  });

  test('parses request_project_intake_form without polluting proposedActions', () async {
    final mockClient = MockClient((_) async {
      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'functionCall': {
                    'name': 'request_project_intake_form',
                    'args': {
                      'title': 'Nova Booking App',
                      'client_name': 'Nova Travel',
                      'project_type': 'mobile_app',
                      'budget': 6000,
                      'currency': 'usd',
                      'sprint_count': 4,
                      'requirements': 'iOS & Android booking flow',
                    },
                  },
                },
              ],
            },
          },
        ],
      };
      return http.Response(jsonEncode(payload), 200);
    });

    final service = GeminiClientService(httpClient: mockClient);
    final res = await service.sendTurn(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      erpContext: '',
      history: const [],
      userMessage: 'Create a booking app project for Nova Travel',
    );

    expect(res.proposedActions, isEmpty);
    expect(res.projectIntakeForm, isNotNull);
    expect(res.projectIntakeForm!.title, 'Nova Booking App');
    expect(res.projectIntakeForm!.clientName, 'Nova Travel');
    expect(res.projectIntakeForm!.projectType, 'mobile_app');
    expect(res.projectIntakeForm!.budget, 6000);
    expect(res.projectIntakeForm!.currency, 'USD');
    expect(res.projectIntakeForm!.sprintCount, 4);
    expect(res.text, contains('form below'));
  });

  test('selectThinkingBudget disables thinking for normal Flash turns and caps complex/Pro turns', () {
    expect(
      GeminiClientService.selectThinkingBudget(
        model: 'gemini-2.5-flash',
        userMessage: 'Hey, how are we doing today?',
      ),
      0,
    );
    expect(
      GeminiClientService.selectThinkingBudget(
        model: 'gemini-2.5-flash',
        userMessage: 'Rebalance Sprint 2 timeline by adding 3 days',
      ),
      384,
    );
    expect(
      GeminiClientService.selectThinkingBudget(
        model: 'gemini-2.5-pro',
        userMessage: 'Thanks!',
      ),
      128,
    );
    expect(
      GeminiClientService.selectThinkingBudget(
        model: 'gemini-2.5-pro',
        userMessage: 'Draft a full project proposal for Acme',
      ),
      512,
    );
  });

  test('sendTurn sends thinkingConfig and voiceMode instruction', () async {
    int? sentBudget;
    String? systemText;
    final mockClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      final genConfig = body['generationConfig'] as Map<String, dynamic>;
      final thinkingConfig = genConfig['thinkingConfig'] as Map<String, dynamic>;
      sentBudget = thinkingConfig['thinkingBudget'] as int;
      final sys = body['systemInstruction'] as Map<String, dynamic>;
      systemText = ((sys['parts'] as List).first as Map)['text'] as String;
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'All good, Boss.'},
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final service = GeminiClientService(httpClient: mockClient);
    final res = await service.sendTurn(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      erpContext: '',
      history: const [],
      userMessage: 'Status?',
      voiceMode: true,
    );

    expect(res.text, 'All good, Boss.');
    expect(sentBudget, 0);
    expect(systemText, contains('VOICE MODE:'));
  });

  test('sendTurn retries once with zero thinkingBudget when complex turn times out', () async {
    final seenBudgets = <int>[];
    final mockClient = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      final budget = ((body['generationConfig'] as Map)['thinkingConfig']
          as Map)['thinkingBudget'] as int;
      seenBudgets.add(budget);
      if (budget > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'Recovered fast, Boss.'},
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final service = GeminiClientService(
      httpClient: mockClient,
      complexTimeout: const Duration(milliseconds: 40),
      fastTimeout: const Duration(seconds: 2),
    );
    final res = await service.sendTurn(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      erpContext: '',
      history: const [],
      userMessage: 'Create a detailed sprint timeline rebalance plan',
    );

    expect(seenBudgets, [384, 0]);
    expect(res.text, 'Recovered fast, Boss.');
  });

  test('maps propose_manage_project_extra_cost for add and destructive delete', () async {
    final mockClient = MockClient((_) async {
      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Ready below for your approval, Boss.'},
                {
                  'functionCall': {
                    'name': 'propose_manage_project_extra_cost',
                    'args': {
                      'operation': 'add',
                      'project_id': 'p1',
                      'project_title': 'Acme Store',
                      'title': 'Extra mobile module',
                      'category': 'feature_request',
                      'amount': 2000,
                      'currency': 'USD',
                    },
                  },
                },
                {
                  'functionCall': {
                    'name': 'propose_manage_project_extra_cost',
                    'args': {
                      'operation': 'delete',
                      'extra_cost_id': 'ec-old',
                      'title': 'Old add-on',
                    },
                  },
                },
              ],
            },
          },
        ],
      };
      return http.Response(jsonEncode(payload), 200);
    });

    final service = GeminiClientService(httpClient: mockClient);
    final res = await service.sendTurn(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      erpContext: '',
      history: const [],
      userMessage: 'Add extra cost 2000 for Extra mobile module and delete Old add-on',
    );

    expect(res.proposedActions.length, 2);
    expect(res.proposedActions[0].type, AiActionType.manageProjectExtraCost);
    expect(res.proposedActions[0].isDestructive, isFalse);
    expect(res.proposedActions[1].type, AiActionType.manageProjectExtraCost);
    expect(res.proposedActions[1].isDestructive, isTrue);
  });

  test('maps propose_record_expense and propose_record_income cleanly', () async {
    final mockClient = MockClient((_) async {
      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Logged both below for your approval, Boss.'},
                {
                  'functionCall': {
                    'name': 'propose_record_expense',
                    'args': {
                      'operation': 'add',
                      'project_id': 'p1',
                      'scope': 'project',
                      'title': 'acme.com domain',
                      'category': 'domain_hosting',
                      'amount': 12,
                      'bill_client_amount': 20,
                      'currency': 'USD',
                    },
                  },
                },
                {
                  'functionCall': {
                    'name': 'propose_record_income',
                    'args': {
                      'operation': 'add',
                      'source_type': 'part_time_salary',
                      'title': 'December Salary',
                      'employer_or_source': 'Tech Co',
                      'amount': 1500,
                      'status': 'received',
                    },
                  },
                },
              ],
            },
          },
        ],
      };
      return http.Response(jsonEncode(payload), 200);
    });

    final service = GeminiClientService(httpClient: mockClient);
    final res = await service.sendTurn(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      erpContext: '',
      history: const [],
      userMessage: 'Record 12 domain expense billed at 20 and my 1500 salary',
    );

    expect(res.proposedActions.length, 2);
    expect(res.proposedActions[0].type, AiActionType.recordExpense);
    expect(res.proposedActions[0].summary, contains('bill client 20'));
    expect(res.proposedActions[1].type, AiActionType.recordIncome);
  });

  test('maps propose_manage_note to AiActionType.manageNote', () async {
    final mockClient = MockClient((_) async {
      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Ready to save that note for you, Boss.'},
                {
                  'functionCall': {
                    'name': 'propose_manage_note',
                    'args': {
                      'operation': 'create',
                      'title': 'Server Renewal Reminder',
                      'content': 'Check DigitalOcean droplet quota before Friday.',
                      'folder_name': 'Infra',
                      'tags': 'server, reminder',
                      'checklist_items': ['Check CPU', 'Verify backup'],
                      'is_pinned': true,
                    },
                  },
                },
              ],
            },
          },
        ],
      };
      return http.Response(jsonEncode(payload), 200);
    });

    final service = GeminiClientService(httpClient: mockClient);
    final res = await service.sendTurn(
      apiKey: 'test-key',
      model: 'gemini-2.5-flash',
      erpContext: '',
      history: const [],
      userMessage: 'Save a note about checking server quota',
    );

    expect(res.proposedActions.length, 1);
    expect(res.proposedActions.first.type, AiActionType.manageNote);
    expect(res.proposedActions.first.title, contains('Server Renewal Reminder'));
    expect(res.proposedActions.first.summary, 'Folder: Infra');
  });
}

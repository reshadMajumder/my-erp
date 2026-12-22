import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/core/utils/voice_approval_parser.dart';

void main() {
  test('detects clear voice approval phrases', () {
    for (final phrase in const [
      'Yes, approve',
      'Yes approve!',
      'Approve',
      'Approve it.',
      'Go ahead',
      'Confirm',
      'Apply it',
      'Yes, do it',
      'Okay approve',
      'Sounds good',
      'Proceed',
    ]) {
      expect(
        detectVoiceApprovalCommand(phrase),
        VoiceApprovalCommand.approve,
        reason: 'Expected approve for "$phrase"',
      );
    }
  });

  test('detects clear voice rejection phrases', () {
    for (final phrase in const [
      'No, cancel',
      'Cancel',
      'Reject',
      'Reject it',
      "Don't do it",
      'Do not apply',
      'Never mind',
      'No thanks',
      'Stop',
      'Skip it',
    ]) {
      expect(
        detectVoiceApprovalCommand(phrase),
        VoiceApprovalCommand.reject,
        reason: 'Expected reject for "$phrase"',
      );
    }
  });

  test('returns none for non-approval or mixed task sentences', () {
    for (final phrase in const [
      '',
      'Add 2 days to Sprint 1',
      'Yes, also create a new client for Acme and add 5 sprints',
      'Approve but change the budget to 5000',
      'How much revenue did we make this month?',
      'Wait, can we reschedule Sprint 2 instead?',
    ]) {
      expect(
        detectVoiceApprovalCommand(phrase),
        VoiceApprovalCommand.none,
        reason: 'Expected none for "$phrase"',
      );
    }
  });
}

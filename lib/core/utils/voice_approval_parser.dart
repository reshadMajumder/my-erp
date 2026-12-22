enum VoiceApprovalCommand { none, approve, reject }

const Set<String> _rejectExactPhrases = {
  'no',
  'nope',
  'cancel',
  'cancel it',
  'reject',
  'reject it',
  'no cancel',
  'no cancel it',
  'no reject',
  'no reject it',
  'no thanks',
  "don't",
  'dont',
  "don't do it",
  'dont do it',
  'do not',
  'do not do it',
  'do not apply',
  'do not apply it',
  "don't apply",
  'dont apply',
  "don't apply it",
  'dont apply it',
  'stop',
  'never mind',
  'nevermind',
  'decline',
  'decline it',
  'abort',
  'skip',
  'skip it',
  'no stop',
  'no skip',
};

const Set<String> _approveExactPhrases = {
  'yes',
  'yeah',
  'yep',
  'yup',
  'approve',
  'approved',
  'approve it',
  'yes approve',
  'yes approve it',
  'yes approved',
  'yes please',
  'yes please approve',
  'please approve',
  'please approve it',
  'go ahead',
  'yes go ahead',
  'go ahead and apply',
  'go ahead and approve',
  'confirm',
  'confirmed',
  'confirm it',
  'yes confirm',
  'yes confirm it',
  'apply',
  'apply it',
  'yes apply',
  'yes apply it',
  'do it',
  'yes do it',
  'ok',
  'okay',
  'ok approve',
  'okay approve',
  'ok approve it',
  'okay approve it',
  'sure approve',
  'sure approve it',
  'sure go ahead',
  'ok go ahead',
  'okay go ahead',
  'ok apply',
  'okay apply',
  'ok apply it',
  'okay apply it',
  'ok do it',
  'okay do it',
  'sounds good',
  'looks good',
  'looks good approve',
  'sounds good approve',
  'proceed',
  'yes proceed',
  'approved go ahead',
};

const Set<String> _negativeWords = {
  'no',
  'nope',
  'not',
  "don't",
  'dont',
  'never',
  'nevermind',
  'cancel',
  'reject',
  'stop',
  'decline',
  'abort',
  'skip',
};

const Set<String> _rejectStarters = {
  'no',
  'nope',
  'cancel',
  'reject',
  'decline',
  'abort',
  'stop',
  'never',
  'nevermind',
  "don't",
  'dont',
  'skip',
};

/// Detects short, unambiguous voice approval or rejection commands for a
/// pending AI action plan without requiring an extra LLM round-trip.
VoiceApprovalCommand detectVoiceApprovalCommand(String rawTranscript) {
  final normalized = rawTranscript
      .toLowerCase()
      .replaceAll(RegExp(r"[^a-z0-9'\s]"), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  if (normalized.isEmpty) return VoiceApprovalCommand.none;

  final words = normalized.split(' ');
  if (words.length > 7) return VoiceApprovalCommand.none;

  // Check rejections first so "no, don't approve" never triggers approve.
  if (_rejectExactPhrases.contains(normalized)) {
    return VoiceApprovalCommand.reject;
  }
  if (words.length <= 6 &&
      _rejectStarters.contains(words.first) &&
      (words.contains('cancel') ||
          words.contains('reject') ||
          words.contains('decline') ||
          words.contains('abort') ||
          words.contains('stop') ||
          words.contains('skip') ||
          words.contains('approve') ||
          words.contains('apply') ||
          words.contains('mind') ||
          words.contains('thanks') ||
          (words.length <= 3 && words.contains('it')))) {
    return VoiceApprovalCommand.reject;
  }

  // Block approvals if any negative token appears anywhere in the phrase.
  if (words.any(_negativeWords.contains)) {
    return VoiceApprovalCommand.none;
  }

  if (_approveExactPhrases.contains(normalized)) {
    return VoiceApprovalCommand.approve;
  }

  if (words.length <= 6 &&
      (words.contains('approve') ||
          words.contains('approved') ||
          words.contains('confirm') ||
          words.contains('confirmed') ||
          words.contains('apply') ||
          words.contains('proceed'))) {
    // Guard against mixed task requests like "yes also add 2 sprints".
    final hasTaskNoise = words.any((w) => const {
          'add',
          'create',
          'delete',
          'remove',
          'change',
          'edit',
          'update',
          'sprint',
          'sprints',
          'client',
          'project',
          'budget',
          'payment',
          'days',
          'tomorrow',
          'instead',
          'but',
          'also',
        }.contains(w));
    if (!hasTaskNoise) return VoiceApprovalCommand.approve;
  }

  return VoiceApprovalCommand.none;
}

import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/core/utils/ai_text_formatter.dart';

void main() {
  test('cleanAiReplyText removes stars, bold, italic, headers, backticks, and normalizes bullets', () {
    const messy = '''
### Sprint Status
Hey **Boss**, here is the *real* deal:
* `web_app` is 80% done
- Finish **payment_gateway** tests
_Quick joke:_ you said 3 sprints tonight, right?
---
Check stray * star here!
''';

    final cleaned = cleanAiReplyText(messy);
    expect(cleaned.contains('*'), isFalse);
    expect(cleaned.contains('#'), isFalse);
    expect(cleaned.contains('`'), isFalse);
    expect(cleaned, contains('Sprint Status'));
    expect(cleaned, contains('Hey Boss, here is the real deal:'));
    expect(cleaned, contains('• web_app is 80% done'));
    expect(cleaned, contains('• Finish payment_gateway tests'));
    expect(cleaned, contains('Quick joke: you said 3 sprints tonight, right?'));
  });
}

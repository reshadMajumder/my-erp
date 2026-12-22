import '../../core/utils/formatters.dart';
import '../models/project.dart';
import '../models/sprint.dart';

class SprintUpdateFormatter {
  const SprintUpdateFormatter();

  String formatForClient({
    required Project project,
    required Sprint sprint,
    required List<SprintGoal> goals,
    String? demoUrl,
    String? extraNote,
  }) {
    final completed = goals.where((g) => g.isCompleted).toList();
    final pending = goals.where((g) => !g.isCompleted).toList();

    final buffer = StringBuffer();
    buffer.writeln('Project Update: ${project.title}');
    buffer.writeln('${sprint.title} (${sprint.status.label})');
    buffer.writeln(
      'Timeline: ${formatDate(sprint.startDate)} → ${formatDate(sprint.currentEndDate)}'
      '${sprint.totalDelayDays > 0 ? ' (extended +${sprint.totalDelayDays}d)' : ''}',
    );
    buffer.writeln('Progress: ${completed.length}/${goals.length} goals completed');
    buffer.writeln();

    if (completed.isNotEmpty) {
      buffer.writeln('Completed:');
      for (final g in completed) {
        buffer.writeln('  ✅ ${g.title}');
      }
      buffer.writeln();
    }

    if (pending.isNotEmpty) {
      buffer.writeln('In Progress / Upcoming:');
      for (final g in pending) {
        buffer.writeln('  ⏳ ${g.title}');
      }
      buffer.writeln();
    }

    if (demoUrl != null && demoUrl.trim().isNotEmpty) {
      buffer.writeln('Demo / Preview Link: ${demoUrl.trim()}');
    }

    if (extraNote != null && extraNote.trim().isNotEmpty) {
      buffer.writeln('Note: ${extraNote.trim()}');
    }

    return buffer.toString().trimRight();
  }
}

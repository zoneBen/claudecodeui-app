import 'package:cloudcli_mobile/core/format.dart';

class ProjectSession {
  const ProjectSession({
    required this.id,
    required this.provider,
    required this.summary,
    required this.messageCount,
    this.lastActivity,
    this.forkedFromSessionId,
  });

  factory ProjectSession.fromJson(Map<String, dynamic> json) {
    final rawActivity = json['lastActivity']?.toString();
    return ProjectSession(
      id: json['id']?.toString() ?? '',
      provider: json['provider']?.toString() ?? 'claude',
      summary: json['summary']?.toString() ?? '',
      messageCount: _asInt(json['messageCount']),
      lastActivity: rawActivity == null || rawActivity.isEmpty
          ? null
          : DateTime.tryParse(rawActivity)?.toLocal(),
      forkedFromSessionId: json['forkedFromSessionId']?.toString(),
    );
  }

  final String id;
  final String provider;
  final String summary;
  final int messageCount;
  final DateTime? lastActivity;
  final String? forkedFromSessionId;

  String get title {
    final trimmed = summary.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    return '会话 ${shortSessionId(id)}';
  }
}

class Project {
  const Project({
    required this.projectId,
    required this.displayName,
    required this.fullPath,
    required this.isStarred,
    required this.sessions,
    required this.sessionTotal,
  });

  factory Project.fromJson(Map<String, dynamic> json) {
    final rawSessions = json['sessions'];
    final sessions = rawSessions is List
        ? rawSessions
              .whereType<Map>()
              .map(
                (entry) =>
                    ProjectSession.fromJson(Map<String, dynamic>.from(entry)),
              )
              .where((session) => session.id.isNotEmpty)
              .toList()
        : <ProjectSession>[];

    final meta = json['sessionMeta'];
    final sessionTotal = meta is Map ? _asInt(meta['total']) : sessions.length;
    final fullPath = (json['fullPath'] ?? json['path'] ?? '').toString();

    // Most recent first, so the project opens on the last conversation even
    // if a server ever returns the list in another order.
    sessions.sort((a, b) {
      final aActivity = a.lastActivity;
      final bActivity = b.lastActivity;
      if (aActivity == null && bActivity == null) {
        return b.id.compareTo(a.id);
      }
      if (aActivity == null) {
        return 1;
      }
      if (bActivity == null) {
        return -1;
      }
      return bActivity.compareTo(aActivity);
    });

    return Project(
      projectId: json['projectId']?.toString() ?? fullPath,
      displayName: (json['displayName'] ?? fullPath).toString(),
      fullPath: fullPath,
      isStarred: json['isStarred'] == true,
      sessions: List.unmodifiable(sessions),
      sessionTotal: sessionTotal,
    );
  }

  final String projectId;
  final String displayName;
  final String fullPath;
  final bool isStarred;
  final List<ProjectSession> sessions;
  final int sessionTotal;

  DateTime? get lastActivity {
    DateTime? latest;
    for (final session in sessions) {
      final value = session.lastActivity;
      if (value != null && (latest == null || value.isAfter(latest))) {
        latest = value;
      }
    }
    return latest;
  }
}

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

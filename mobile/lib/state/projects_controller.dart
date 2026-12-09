import 'package:cloudcli_mobile/core/api_client.dart';
import 'package:cloudcli_mobile/models/project.dart';
import 'package:flutter/foundation.dart';

class ProjectsController extends ChangeNotifier {
  ProjectsController(this._api, {this.onAuthExpired});

  final ApiClient _api;
  final void Function()? onAuthExpired;

  List<Project> _projects = const [];
  bool _loading = false;
  bool _hasLoaded = false;
  bool _disposed = false;
  String? _error;

  List<Project> get projects => _projects;
  bool get loading => _loading;
  bool get hasLoaded => _hasLoaded;
  String? get error => _error;

  Future<void> load() async {
    if (_loading) {
      return;
    }
    _loading = true;
    _error = null;
    _notify();

    try {
      dynamic response;
      try {
        // Let the server discover projects from provider transcripts. The
        // scan is incremental, so repeat loads stay cheap.
        response = await _api.getJson(
          '/api/projects',
          query: const {'sessionsLimit': '20'},
        );
      } on ApiException catch (error) {
        if (error.code != 'TIMEOUT') {
          rethrow;
        }
        // A very large workspace can outlast the HTTP timeout; the cached
        // project list is still useful while the next scan catches up.
        response = await _api.getJson(
          '/api/projects',
          query: const {'skipSynchronization': '1', 'sessionsLimit': '20'},
        );
      }
      final rawProjects = response is List ? response : const <dynamic>[];
      final projects =
          rawProjects
              .whereType<Map>()
              .map(
                (entry) => Project.fromJson(Map<String, dynamic>.from(entry)),
              )
              .toList()
            ..sort(_compareProjects);

      _projects = List.unmodifiable(projects);
      _hasLoaded = true;
    } on ApiException catch (error) {
      if (error.isAuthError) {
        onAuthExpired?.call();
      }
      _error = error.message;
    } finally {
      _loading = false;
      _notify();
    }
  }

  void clearError() {
    _error = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (_disposed) {
      return;
    }
    notifyListeners();
  }

  int _compareProjects(Project a, Project b) {
    if (a.isStarred != b.isStarred) {
      return a.isStarred ? -1 : 1;
    }
    final aActivity = a.lastActivity;
    final bActivity = b.lastActivity;
    if (aActivity != null && bActivity != null && aActivity != bActivity) {
      return bActivity.compareTo(aActivity);
    }
    if (aActivity != null && bActivity == null) {
      return -1;
    }
    if (aActivity == null && bActivity != null) {
      return 1;
    }
    return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
  }
}

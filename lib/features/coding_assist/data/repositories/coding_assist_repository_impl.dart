import '../../domain/coding_workspace_session.dart';
import '../../domain/entities/coding_assist_entities.dart';
import '../../domain/repositories/coding_assist_repository.dart';
import '../datasources/coding_assist_local_datasource.dart';

class CodingAssistRepositoryImpl implements CodingAssistRepository {
  CodingAssistRepositoryImpl({
    required CodingAssistLocalDataSource localDataSource,
  }) : _local = localDataSource;

  final CodingAssistLocalDataSource _local;

  @override
  Future<List<CodingThreadSummary>> listSummaries() {
    return _local.listSummaries();
  }

  @override
  Future<List<CodingRecentWorkspace>> listRecentWorkspaces() {
    return _local.listRecentWorkspaces();
  }

  @override
  Future<CodingThread?> loadThread(String id) {
    return _local.loadThread(id);
  }

  @override
  Future<void> saveThread(CodingThread thread) {
    return _local.saveThread(thread);
  }

  @override
  Future<void> deleteThread(String id) {
    return _local.deleteThread(id);
  }

  @override
  Future<void> rememberWorkspace(String rootPath) {
    return _local.rememberWorkspace(rootPath);
  }

  @override
  Future<void> rememberWorkspaceRoots(List<String> roots) {
    return _local.rememberWorkspaceRoots(roots);
  }

  @override
  Future<void> removeRecentWorkspace(String rootPath) {
    return _local.removeRecentWorkspace(rootPath);
  }

  @override
  Future<Map<String, bool>?> loadFolderExpansion(String workspaceRoot) {
    return _local.loadFolderExpansion(workspaceRoot);
  }

  @override
  Future<void> saveFolderExpansion(
    String workspaceRoot,
    Map<String, bool> expandedByPath,
  ) {
    return _local.saveFolderExpansion(workspaceRoot, expandedByPath);
  }
}

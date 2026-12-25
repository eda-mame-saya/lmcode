import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../domain/coding_flow_file.dart';
import '../../../domain/entities/coding_assist_entities.dart';

/// 開いているフロー図タブ 1 件分のコントローラ・履歴状態。
class CodingFlowTabSession {
  CodingFlowTabSession._({
    required this.controller,
    required this.editing,
    required this.lastSyncedContent,
    required this.reloadEpoch,
    required this.loadError,
  }) : needsInitialFit = loadError == null;

  factory CodingFlowTabSession.fromContent({
    required String content,
    required int reloadEpoch,
  }) {
    final controller = CodingFlowFile.createController();
    final result = CodingFlowFile.loadIntoController(content, controller);
    final editing = CodingFlowEditing(
      controller,
      historyLimit: result.isOk ? CodingFlowFile.undoHistoryLimit : 0,
    );
    return CodingFlowTabSession._(
      controller: controller,
      editing: editing,
      lastSyncedContent: result.isOk ? CodingFlowFile.encode(controller) : content,
      reloadEpoch: reloadEpoch,
      loadError: result.errorMessage,
    );
  }

  CodingFlowController controller;
  CodingFlowEditing editing;
  String lastSyncedContent;
  int reloadEpoch;
  String? loadError;
  bool needsInitialFit;
  bool isApplyingExternal = false;

  bool get hasError => loadError != null;

  /// 再読込または外部からの本文差し替えでコントローラと Undo 履歴を作り直す。
  void resetFromContent({
    required String content,
    required int nextReloadEpoch,
  }) {
    final oldEditing = editing;
    final oldController = controller;
    final nextController = CodingFlowFile.createController();
    final result = CodingFlowFile.loadIntoController(content, nextController);
    final nextEditing = CodingFlowEditing(
      nextController,
      historyLimit: result.isOk ? CodingFlowFile.undoHistoryLimit : 0,
    );
    controller = nextController;
    editing = nextEditing;
    reloadEpoch = nextReloadEpoch;
    loadError = result.errorMessage;
    lastSyncedContent = result.isOk
        ? CodingFlowFile.encode(nextController)
        : content;
    needsInitialFit = result.isOk;
    oldEditing.dispose();
    oldController.dispose();
  }

  void dispose() {
    editing.dispose();
    controller.dispose();
  }
}

/// タブごとの [CodingFlowTabSession] を保持し、タブクローズ時に破棄する（基本設計 22 §5）。
class CodingFlowSessionStore {
  final Map<String, CodingFlowTabSession> _sessions = {};

  CodingFlowTabSession? peek(String? path) =>
      path == null ? null : _sessions[path];

  /// 指定タブのフロー図が読込エラー状態か（保存抑止に使う）。
  bool hasLoadError(String? path) => _sessions[path]?.hasError == true;

  /// 開いているタブ一覧に合わせて不要なセッションを破棄し、名前変更にも追従する。
  void syncOpenTabs(List<CodingOpenTab> openTabs) {
    final flowTabs = <String, CodingOpenTab>{
      for (final tab in openTabs)
        if (tab.flowDiagram) tab.relativePath: tab,
    };
    final removedPaths = _sessions.keys
        .where((path) => !flowTabs.containsKey(path))
        .toList();

    // 単一ファイルの RENAME / 移動で 1 件消えて 1 件増えたときはセッションを引き継ぐ（Undo 維持）。
    if (removedPaths.length == 1) {
      final addedPaths = flowTabs.keys
          .where((path) => !_sessions.containsKey(path))
          .toList();
      if (addedPaths.length == 1) {
        final oldPath = removedPaths.single;
        final newPath = addedPaths.single;
        final session = _sessions.remove(oldPath)!;
        _sessions[newPath] = session;
        removedPaths.clear();
      }
    }

    for (final path in removedPaths) {
      _sessions.remove(path)?.dispose();
    }

    for (final entry in flowTabs.entries) {
      final tab = entry.value;
      final existing = _sessions[entry.key];
      if (existing == null) continue;
      if (existing.reloadEpoch != tab.reloadEpoch) {
        existing.resetFromContent(
          content: tab.content,
          nextReloadEpoch: tab.reloadEpoch,
        );
      }
    }
  }

  CodingFlowTabSession sessionFor(CodingOpenTab tab) {
    final existing = _sessions[tab.relativePath];
    if (existing != null) {
      if (existing.reloadEpoch != tab.reloadEpoch) {
        existing.resetFromContent(
          content: tab.content,
          nextReloadEpoch: tab.reloadEpoch,
        );
      }
      return existing;
    }
    final created = CodingFlowTabSession.fromContent(
      content: tab.content,
      reloadEpoch: tab.reloadEpoch,
    );
    _sessions[tab.relativePath] = created;
    return created;
  }

  void dispose() {
    for (final session in _sessions.values) {
      session.dispose();
    }
    _sessions.clear();
  }
}

/// 図全体を [viewportSize] に収める（小さい図でも 100% を超えて拡大しない）。
void codingFitFlowDiagramToViewport(
  CodingFlowController controller,
  Size viewportSize, {
  double padding = 48,
  double maxScale = 1.0,
}) {
  if (!viewportSize.isFinite) return;
  final width = viewportSize.width - 2 * padding;
  final height = viewportSize.height - 2 * padding;
  if (width <= 0 || height <= 0) return;
  if (controller.components.isEmpty) {
    controller.setViewport(position: Offset.zero, scale: 1);
    return;
  }
  Rect? bounds;
  for (final component in controller.components.values) {
    final rect = component.position & component.size;
    bounds = bounds?.expandToInclude(rect) ?? rect;
  }
  var extent = bounds!;
  for (final link in controller.links.values) {
    extent = extent.expandToInclude(link.paintBounds);
  }
  final rawScale = math.min(
    width / math.max(1.0, extent.width),
    height / math.max(1.0, extent.height),
  );
  final scale = math
      .min(maxScale, rawScale)
      .clamp(controller.minScale, controller.maxScale);
  controller.setViewport(
    position: viewportSize.center(Offset.zero) - extent.center * scale,
    scale: scale,
  );
}

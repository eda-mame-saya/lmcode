import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_pattern.dart';
import 'package:lmcode/features/coding_assist/domain/coding_retrieve_policy.dart';

void main() {
  group('CodingRetrieveCapabilities', () {
    test('coding 標準: docs ON・community OFF・WS 索引', () {
      final caps = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.docs,
        ragDepth: CodingRagDepth.workspace,
        userDocsEnabled: true,
        userCommunityEnabled: true,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
      );
      expect(caps.docs, isTrue);
      expect(caps.community, isFalse);
      expect(caps.localWorkspace, isTrue);
      expect(caps.localMemos, isTrue);
      expect(caps.localDeep, isFalse);
      expect(caps.allowOutboundErrorLogs, isFalse);
    });

    test('coding 深掘り: 通常は community ユーザー ON、失敗時は自動 ON', () {
      final off = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.docsCommunity,
        ragDepth: CodingRagDepth.deep,
        userDocsEnabled: true,
        userCommunityEnabled: false,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
      );
      expect(off.community, isFalse);
      expect(off.localDeep, isTrue);

      final on = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.docsCommunity,
        ragDepth: CodingRagDepth.deep,
        userDocsEnabled: true,
        userCommunityEnabled: true,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: true,
      );
      expect(on.community, isTrue);
      expect(on.docs, isTrue);

      final fail = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.docsCommunity,
        ragDepth: CodingRagDepth.deep,
        userDocsEnabled: true,
        userCommunityEnabled: false,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
        failContext: true,
      );
      expect(fail.community, isTrue);
      expect(fail.failDrivenActive, isTrue);
    });

    test('failOnly: 通常は docs OFF、失敗時または forceDocs で ON', () {
      final normal = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.failOnly,
        ragDepth: CodingRagDepth.recent,
        userDocsEnabled: true,
        userCommunityEnabled: true,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
      );
      expect(normal.docs, isFalse);
      expect(normal.localWorkspace, isFalse);

      final fail = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.failOnly,
        ragDepth: CodingRagDepth.recent,
        userDocsEnabled: true,
        userCommunityEnabled: true,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
        failContext: true,
      );
      expect(fail.docs, isTrue);

      final forced = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.failOnly,
        ragDepth: CodingRagDepth.recent,
        userDocsEnabled: true,
        userCommunityEnabled: false,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
        forceDocs: true,
      );
      expect(forced.docs, isTrue);
    });

    test('off はユーザー ON でも docs 不可', () {
      final caps = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.off,
        ragDepth: CodingRagDepth.keyword,
        userDocsEnabled: true,
        userCommunityEnabled: true,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: true,
        forceDocs: true,
      );
      expect(caps.docs, isFalse);
      expect(caps.community, isFalse);
      expect(caps.fetchUrl, isFalse);
    });

    test('docs は userUrlFetch ON なら fetchUrl 可', () {
      final caps = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.docs,
        ragDepth: CodingRagDepth.workspace,
        userDocsEnabled: true,
        userCommunityEnabled: false,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
      );
      expect(caps.fetchUrl, isTrue);
    });

    test('onDemand／failOnly の fetchUrl は forceFetchUrl が要る', () {
      final idle = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.onDemand,
        ragDepth: CodingRagDepth.recent,
        userDocsEnabled: true,
        userCommunityEnabled: false,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
      );
      expect(idle.fetchUrl, isFalse);

      final forced = CodingRetrieveCapabilities.resolve(
        webMode: CodingWebMode.failOnly,
        ragDepth: CodingRagDepth.recent,
        userDocsEnabled: true,
        userCommunityEnabled: false,
        userUrlFetchEnabled: true,
        allowOutboundErrorLogs: false,
        forceFetchUrl: true,
      );
      expect(forced.fetchUrl, isTrue);
    });

    test('パターン定義の web_mode／rag_depth が DR-14 と一致', () {
      expect(
        CodingPatternProfiles.of(
          CodingPatternSystem.coding,
          CodingPatternLevel.light,
        ).webMode,
        CodingWebMode.failOnly,
      );
      expect(
        CodingPatternProfiles.of(
          CodingPatternSystem.coding,
          CodingPatternLevel.standard,
        ).webMode,
        CodingWebMode.docs,
      );
      expect(
        CodingPatternProfiles.of(
          CodingPatternSystem.coding,
          CodingPatternLevel.deep,
        ).webMode,
        CodingWebMode.docsCommunity,
      );
      expect(
        CodingPatternProfiles.of(
          CodingPatternSystem.writing,
          CodingPatternLevel.light,
        ).webMode,
        CodingWebMode.off,
      );
    });
  });
}

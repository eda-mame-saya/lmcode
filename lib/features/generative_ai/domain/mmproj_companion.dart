import 'gemma_mtp_draft.dart';

/// 会話用 GGUF に付ける画像投影（mmproj）。
///
/// 本体とは別ファイル。llama.cpp は `--mmproj` で同じサーバに載せる。
/// 未設定のあいだは渡さない。
class MmprojCompanion {
  const MmprojCompanion._();

  static bool isMmprojFileName(String fileName) {
    final stem = _stem(fileName);
    if (stem == null) return false;
    return stem == 'mmproj' || stem.startsWith('mmproj-');
  }

  /// 系統が一致する mmproj があればそれだけ。無ければフォルダ内の mmproj 全部。
  /// 精度は BF16、F16、Q8 の順。
  static List<String> candidates({
    required String targetFileName,
    required Iterable<String> siblingFileNames,
  }) {
    final all = <String>[];
    for (final name in siblingFileNames) {
      if (!isMmprojFileName(name)) continue;
      if (name == targetFileName) continue;
      all.add(name);
    }
    final targetKey = GemmaMtpDraft.familyKey(targetFileName);
    final matched = <String>[];
    final bare = <String>[];
    for (final name in all) {
      final key = _familyKey(name);
      if (targetKey != null && key != null && key == targetKey) {
        matched.add(name);
      } else {
        bare.add(name);
      }
    }
    final pool = matched.isNotEmpty ? matched : bare;
    pool.sort(_compare);
    return pool;
  }

  /// 覚えたファイルが残っていればそれ。候補が1つならそれ。複数で未選択なら null。
  static String? selectFileName({
    required String targetFileName,
    required Iterable<String> siblingFileNames,
    String? rememberedFileName,
  }) {
    final files = candidates(
      targetFileName: targetFileName,
      siblingFileNames: siblingFileNames,
    );
    final remembered = rememberedFileName?.trim() ?? '';
    if (remembered.isNotEmpty && files.contains(remembered)) {
      return remembered;
    }
    if (files.length == 1) return files.first;
    return null;
  }

  /// 画像入力 ON なのに `--mmproj` を付けられない理由。付けられるときは null。
  static String? unavailableReason({
    required bool enabled,
    required String? selectedFileName,
    required List<String> candidates,
  }) {
    if (!enabled || (selectedFileName != null && selectedFileName.isNotEmpty)) {
      return null;
    }
    if (candidates.isEmpty) {
      return '画像入力は ON ですが、同じフォルダに mmproj の GGUF がありません。'
          'テキストのみで起動します';
    }
    return '画像入力は ON ですが mmproj が複数あります。'
        'モデル追加画面で1つ選ぶまで、テキストのみで起動します';
  }

  static String? _familyKey(String fileName) {
    final stem = _stem(fileName);
    if (stem == null) return null;
    final body = stem.startsWith('mmproj-') ? stem.substring('mmproj-'.length) : stem;
    if (body.isEmpty || body == 'mmproj') return null;
    return GemmaMtpDraft.familyKey('$body.gguf');
  }

  static int _compare(String a, String b) {
    final byRank = _precisionRank(a).compareTo(_precisionRank(b));
    if (byRank != 0) return byRank;
    return a.toLowerCase().compareTo(b.toLowerCase());
  }

  static int _precisionRank(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('bf16')) return 0;
    if (lower.contains('f16')) return 1;
    if (lower.contains('q8')) return 2;
    if (lower.contains('f32')) return 3;
    return 4;
  }

  static String? _stem(String fileName) {
    final base = fileName.replaceAll(r'\', '/').split('/').last.trim();
    final lower = base.toLowerCase();
    if (!lower.endsWith('.gguf')) return null;
    return lower.substring(0, lower.length - 5);
  }
}

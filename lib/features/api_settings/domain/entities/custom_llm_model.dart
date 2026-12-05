/// ユーザーが取り込んだ GGUF モデルの登録情報。
class CustomLlmModel {
  const CustomLlmModel({
    required this.id,
    required this.label,
    required this.ggufFileName,
    required this.addedAtMs,
    this.imageInputEnabled = false,
    this.mmprojFileName,
  });

  final String id;
  final String label;
  final String ggufFileName;
  final int addedAtMs;

  /// この会話用 GGUF で画像を送るか。既定 OFF。
  final bool imageInputEnabled;

  /// オンのときに使う mmproj のファイル名。オフにしても覚えている。
  final String? mmprojFileName;

  CustomLlmModel copyWith({
    bool? imageInputEnabled,
    String? mmprojFileName,
    bool clearMmprojFileName = false,
  }) {
    return CustomLlmModel(
      id: id,
      label: label,
      ggufFileName: ggufFileName,
      addedAtMs: addedAtMs,
      imageInputEnabled: imageInputEnabled ?? this.imageInputEnabled,
      mmprojFileName: clearMmprojFileName
          ? null
          : (mmprojFileName ?? this.mmprojFileName),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'ggufFileName': ggufFileName,
        'addedAtMs': addedAtMs,
        if (imageInputEnabled) 'imageInputEnabled': true,
        if (mmprojFileName != null && mmprojFileName!.trim().isNotEmpty)
          'mmprojFileName': mmprojFileName,
      };

  factory CustomLlmModel.fromJson(Map<String, dynamic> json) {
    final mmproj = (json['mmprojFileName'] as String?)?.trim() ?? '';
    return CustomLlmModel(
      id: (json['id'] as String? ?? '').trim(),
      label: (json['label'] as String? ?? '').trim(),
      ggufFileName: (json['ggufFileName'] as String? ?? '').trim(),
      addedAtMs: (json['addedAtMs'] as num?)?.toInt() ?? 0,
      imageInputEnabled: json['imageInputEnabled'] == true,
      mmprojFileName: mmproj.isEmpty ? null : mmproj,
    );
  }
}

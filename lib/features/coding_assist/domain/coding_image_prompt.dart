import 'dart:convert';
import 'dart:io';

import 'entities/coding_assist_entities.dart';

/// 1送信に添付できる画像の数。
const codingMaxAttachedImages = 3;

/// 1枚の上限。超えたファイルは送らない。
const codingMaxImageBytes = 6 * 1024 * 1024;

const codingImageExtensions = <String>{'png', 'jpg', 'jpeg', 'webp', 'gif'};

bool codingIsAttachableImagePath(String path) {
  final lower = path.replaceAll(r'\', '/').toLowerCase();
  final dot = lower.lastIndexOf('.');
  if (dot < 0 || dot == lower.length - 1) return false;
  return codingImageExtensions.contains(lower.substring(dot + 1));
}

String? codingImageMimeType(String path) {
  final lower = path.toLowerCase();
  final dot = lower.lastIndexOf('.');
  if (dot < 0) return null;
  return switch (lower.substring(dot + 1)) {
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    _ => null,
  };
}

/// このターンの添付画像。
///
/// 直近の人間の送信より後にある補足 user（依頼文を持たない）は飛ばす。
/// それより新しい人間の送信に画像が無ければ、過去の画像は再送しない。
List<String> codingLatestTurnImagePaths(List<CodingChatMessage> messages) {
  for (var i = messages.length - 1; i >= 0; i--) {
    final message = messages[i];
    if (message.role != CodingMessageRole.user) continue;
    if (message.imagePaths.isNotEmpty) return message.imagePaths;
    if ((message.requestText ?? '').trim().isNotEmpty) return const [];
  }
  return const [];
}

/// llama.cpp の user content。読めた画像が無いときは null。
List<Map<String, dynamic>>? codingImageUserContent(List<String> paths) {
  final parts = <Map<String, dynamic>>[];
  final notes = <String>[];
  var attached = 0;
  for (final raw in paths) {
    if (attached >= codingMaxAttachedImages) break;
    final path = raw.trim();
    if (!codingIsAttachableImagePath(path)) {
      notes.add('対応していない形式のため送りません: $path');
      continue;
    }
    final file = File(path);
    if (!file.existsSync()) {
      notes.add('見つからないため送りません: $path');
      continue;
    }
    final length = file.lengthSync();
    if (length <= 0 || length > codingMaxImageBytes) {
      notes.add('6MB を超えるため送りません: $path');
      continue;
    }
    final mime = codingImageMimeType(path);
    if (mime == null) continue;
    final encoded = base64Encode(file.readAsBytesSync());
    parts.add({
      'type': 'image_url',
      'image_url': {'url': 'data:$mime;base64,$encoded'},
    });
    attached++;
  }
  if (parts.isEmpty) return null;
  final text = StringBuffer(
    '【添付画像】この送信に付けた画像です。依頼への回答に使ってください。',
  );
  if (notes.isNotEmpty) {
    text
      ..writeln()
      ..write(notes.join('\n'));
  }
  return [
    {'type': 'text', 'text': text.toString()},
    ...parts,
  ];
}

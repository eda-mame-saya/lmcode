import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/domain/coding_image_prompt.dart';
import 'package:lmcode/features/coding_assist/domain/entities/coding_assist_entities.dart';

CodingChatMessage _user(String text, {List<String> images = const [], String? request}) {
  return CodingChatMessage(
    role: CodingMessageRole.user,
    content: text,
    at: DateTime.utc(2026, 12, 5),
    requestText: request,
    imagePaths: images,
  );
}

void main() {
  test('補足 user のあとでも、このターンの画像を返す', () {
    final paths = codingLatestTurnImagePaths([
      _user('画面を見て', images: const ['/tmp/a.png'], request: '画面を見て'),
      CodingChatMessage(
        role: CodingMessageRole.user,
        content: '書き直してください',
        at: DateTime.utc(2026, 12, 5),
      ),
    ]);
    expect(paths, ['/tmp/a.png']);
  });

  test('次の人間の送信に画像が無ければ再送しない', () {
    final paths = codingLatestTurnImagePaths([
      _user('画面を見て', images: const ['/tmp/a.png'], request: '画面を見て'),
      _user('別の修正', request: '別の修正'),
    ]);
    expect(paths, isEmpty);
  });

  test('png を image_url にする', () {
    final dir = Directory.systemTemp.createTempSync('lmcode-image');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/dot.png');
    file.writeAsBytesSync(const [
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x00,
    ]);
    final content = codingImageUserContent([file.path, '${dir.path}/note.txt']);
    expect(content, isNotNull);
    expect(content!.first['type'], 'text');
    expect(content.last['type'], 'image_url');
    final url = (content.last['image_url'] as Map)['url'] as String;
    expect(url, startsWith('data:image/png;base64,'));
  });
}

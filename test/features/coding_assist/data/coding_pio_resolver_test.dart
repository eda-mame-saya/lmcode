import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lmcode/features/coding_assist/data/coding_pio_resolver.dart';
import 'package:path/path.dart' as p;

void main() {
  test('空なら標準の penv を使う', () async {
    final home = await Directory.systemTemp.createTemp('pio-home');
    addTearDown(() => home.delete(recursive: true));
    final pio = File(p.join(home.path, '.platformio', 'penv', 'bin', 'pio'));
    await pio.parent.create(recursive: true);
    await pio.writeAsString('#!/bin/sh\n');
    expect(
      await CodingPioResolver.resolve('', homeDirectory: home.path),
      p.normalize(pio.path),
    );
  });

  test('空で標準が無ければ null', () async {
    final home = await Directory.systemTemp.createTemp('pio-empty');
    addTearDown(() => home.delete(recursive: true));
    expect(
      await CodingPioResolver.resolve(null, homeDirectory: home.path),
      isNull,
    );
  });

  test('設定した実行ファイルを使う', () async {
    final dir = await Directory.systemTemp.createTemp('pio-bin');
    addTearDown(() => dir.delete(recursive: true));
    final pio = File(p.join(dir.path, 'pio'));
    await pio.writeAsString('#!/bin/sh\n');
    expect(
      await CodingPioResolver.resolve(pio.path, homeDirectory: '/none'),
      p.normalize(pio.path),
    );
  });

  test('フォルダなら中の pio を使う', () async {
    final root = await Directory.systemTemp.createTemp('pio-root');
    addTearDown(() => root.delete(recursive: true));
    final pio = File(p.join(root.path, 'penv', 'bin', 'pio'));
    await pio.parent.create(recursive: true);
    await pio.writeAsString('#!/bin/sh\n');
    expect(
      await CodingPioResolver.resolve(root.path, homeDirectory: '/none'),
      p.normalize(pio.path),
    );
  });

  test('チルダを展開する', () async {
    final home = await Directory.systemTemp.createTemp('pio-tilde');
    addTearDown(() => home.delete(recursive: true));
    final pio = File(p.join(home.path, '.platformio', 'penv', 'bin', 'pio'));
    await pio.parent.create(recursive: true);
    await pio.writeAsString('#!/bin/sh\n');
    expect(
      await CodingPioResolver.resolve(
        '~/.platformio/penv/bin/pio',
        homeDirectory: home.path,
      ),
      p.normalize(pio.path),
    );
  });

  test('無いパスはそのまま返す', () async {
    expect(
      await CodingPioResolver.resolve(
        '/no/such/pio',
        homeDirectory: '/none',
      ),
      '/no/such/pio',
    );
  });
}

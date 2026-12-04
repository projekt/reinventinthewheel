import 'dart:io';

import 'package:reinventing_the_wheel/reinventing_the_wheel.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('ls_test');
    for (final f in ['banana.txt', 'apple.txt', 'Cherry.md', '.hidden']) {
      File('${tmp.path}/$f').writeAsStringSync('x');
    }
    Directory('${tmp.path}/src').createSync();
    if (!Platform.isWindows) {
      final run = File('${tmp.path}/run.sh')..writeAsStringSync('#!/bin/sh\n');
      Process.runSync('chmod', ['+x', run.path]);
      Link('${tmp.path}/link').createSync('apple.txt');
    }
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  Future<(int, String, String)> ls(List<String> args, {int? width}) async {
    final out = StringBuffer(), err = StringBuffer();
    final code = await runLs(args, out: out, err: err, width: width);
    return (code, out.toString(), err.toString());
  }

  group('parseArgs', () {
    test('combined flags and paths', () {
      final o = parseArgs(['-aF', 'x', '--', '-r']);
      expect(o.all, isTrue);
      expect(o.classify, isTrue);
      expect(o.reverse, isFalse);
      expect(o.paths, ['x', '-r']);
    });

    test('default path is .', () => expect(parseArgs([]).paths, ['.']));

    test('unknown flag', () {
      expect(() => parseArgs(['-x']), throwsA(isA<UsageException>()));
    });
  });

  group('formatColumns', () {
    final names = ['a', 'bb', 'ccc', 'dddd', 'eeeee'];

    test('everything fits on one line', () {
      expect(formatColumns(names, 80), ['a  bb  ccc  dddd  eeeee']);
    });

    test('fills top to bottom when space is short', () {
      // 3 rows x 2 columns: column 1 = a, bb, ccc; column 2 = dddd, eeeee
      expect(formatColumns(names, 12), ['a    dddd', 'bb   eeeee', 'ccc']);
    });

    test('one column when nothing else fits', () {
      expect(formatColumns(names, 3), names);
    });

    test('empty list', () => expect(formatColumns([], 80), isEmpty));
  });

  group('runLs', () {
    test('hides dot files and sorts byte-wise (uppercase first)', () async {
      final (code, out, _) = await ls([tmp.path]);
      expect(code, 0);
      final expected = Platform.isWindows
          ? ['Cherry.md', 'apple.txt', 'banana.txt', 'src']
          : ['Cherry.md', 'apple.txt', 'banana.txt', 'link', 'run.sh', 'src'];
      expect(out.trim().split('\n'), expected);
    });

    test('-a shows . .. and hidden files, -A only hidden', () async {
      final (_, a, _) = await ls(['-1a', tmp.path]);
      expect(a.split('\n').take(3), ['.', '..', '.hidden']);
      final (_, aa, _) = await ls(['-1A', tmp.path]);
      expect(aa.split('\n').first, '.hidden');
    });

    test('-r reverses', () async {
      final (_, out, _) = await ls(['-r', tmp.path]);
      expect(out.split('\n').first, 'src');
    });

    test('-F marks types', () async {
      final (_, out, _) = await ls(['-F', tmp.path]);
      final lines = out.trim().split('\n');
      expect(lines, contains('src/'));
      expect(lines, contains('apple.txt'));
      if (!Platform.isWindows) {
        expect(lines, contains('run.sh*'));
        expect(lines, contains('link@'));
      }
    });

    test('columns on a terminal', () async {
      final (_, out, _) = await ls([tmp.path], width: 200);
      expect(out.trim().split('\n'), hasLength(1));
    });

    test('several paths: files first, then directories with headers', () async {
      Directory('${tmp.path}/src/inner').createSync();
      final (_, out, _) = await ls(['-1', '${tmp.path}/src', '${tmp.path}/apple.txt']);
      expect(out, '${tmp.path}/apple.txt\n\n${tmp.path}/src:\ninner\n');
    });

    test('missing path: message on stderr, exit code 1', () async {
      final (code, out, err) = await ls(['${tmp.path}/nope', tmp.path]);
      expect(code, 1);
      expect(err, contains("cannot access '${tmp.path}/nope'"));
      expect(out, contains('apple.txt'));
    });

    test('bad flag: usage, exit code 2', () async {
      final (code, _, err) = await ls(['-z']);
      expect(code, 2);
      expect(err, startsWith("ls: invalid option -- 'z'"));
    });
  });
}

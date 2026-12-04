// A small `ls` written from scratch on top of dart:io.
//
// Supported: -a, -A, -1, -C, -F, -r, --help, several paths, combined flags (-aF).
// Not (yet) supported: -l (long format) — that is the next article.
import 'dart:io';

/// Options parsed from the command line.
class LsOptions {
  bool all = false; // -a: show everything, including . and ..
  bool almostAll = false; // -A: show hidden files, but not . and ..
  bool onePerLine = false; // -1
  bool columns = false; // -C: force columns even when not writing to a terminal
  bool classify = false; // -F: append / @ * | to names
  bool reverse = false; // -r
  bool help = false;
  final List<String> paths = [];
}

/// Thrown for an unknown flag, e.g. `ls -x`.
class UsageException implements Exception {
  final String message;
  UsageException(this.message);
}

const usage = '''usage: ls [-aAC1Fr] [file ...]
  -a  include entries starting with . (also . and ..)
  -A  like -a, but without . and ..
  -1  one entry per line
  -C  list in columns (the default on a terminal)
  -F  append a type marker: / directory, @ link, * executable, | pipe
  -r  reverse the sort order''';

/// Parses arguments by hand: `-aF` is the same as `-a -F`, `--` ends the flags.
LsOptions parseArgs(List<String> args) {
  final o = LsOptions();
  var flagsDone = false;
  for (final arg in args) {
    if (flagsDone || arg == '-' || !arg.startsWith('-')) {
      o.paths.add(arg);
    } else if (arg == '--') {
      flagsDone = true;
    } else if (arg == '--help') {
      o.help = true;
    } else {
      for (final flag in arg.substring(1).split('')) {
        switch (flag) {
          case 'a':
            o.all = true;
          case 'A':
            o.almostAll = true;
          case '1':
            o.onePerLine = true;
            o.columns = false;
          case 'C':
            o.columns = true;
            o.onePerLine = false;
          case 'F':
            o.classify = true;
          case 'r':
            o.reverse = true;
          default:
            throw UsageException("invalid option -- '$flag'");
        }
      }
    }
  }
  if (o.paths.isEmpty) o.paths.add('.');
  return o;
}

/// One thing to print: its name and (for -F) its type.
class Entry {
  final String name;
  final FileSystemEntityType type;
  final bool executable;
  Entry(this.name, this.type, {this.executable = false});

  String display(bool classify) => classify ? name + marker : name;

  String get marker {
    if (type == FileSystemEntityType.directory) return '/';
    if (type == FileSystemEntityType.link) return '@';
    if (type == FileSystemEntityType.pipe) return '|';
    if (executable) return '*';
    return '';
  }
}

/// Reads the type and the "executable" bit without following symlinks.
Entry entryFor(String path, String name) {
  final type = FileSystemEntity.typeSync(path, followLinks: false);
  var executable = false;
  if (type == FileSystemEntityType.file) {
    // FileStat.mode holds the Unix permission bits; 0x49 = 0o111 = x for user, group, other.
    executable = File(path).statSync().mode & 0x49 != 0;
  }
  return Entry(name, type, executable: executable);
}

/// Lists one directory. Directory.list() is a Stream — entries arrive one by one.
Future<List<Entry>> readDirectory(String dir, LsOptions o) async {
  final entries = <Entry>[];
  if (o.all) {
    entries.add(Entry('.', FileSystemEntityType.directory));
    entries.add(Entry('..', FileSystemEntityType.directory));
  }
  await for (final e in Directory(dir).list(followLinks: false)) {
    final name = e.path.substring(e.path.lastIndexOf(Platform.pathSeparator) + 1);
    if (name.startsWith('.') && !o.all && !o.almostAll) continue;
    entries.add(entryFor(e.path, name));
  }
  return sortEntries(entries, o);
}

/// Sorts by name, byte by byte — like `LC_ALL=C ls`.
List<Entry> sortEntries(List<Entry> entries, LsOptions o) {
  entries.sort((a, b) => a.name.compareTo(b.name));
  return o.reverse ? entries.reversed.toList() : entries;
}

/// Lays names out in columns, filled top to bottom (like `ls -C`),
/// using as many columns as fit into [width] characters.
List<String> formatColumns(List<String> names, int width) {
  if (names.isEmpty) return [];
  const gap = 2;
  int len(String s) => s.runes.length; // NOTE: wide characters (emoji, CJK) count as 1

  // Try the largest number of columns first, then fewer, until a layout fits.
  for (var cols = names.length; cols >= 1; cols--) {
    final rows = (names.length / cols).ceil();
    final realCols = (names.length / rows).ceil(); // e.g. 5 names in 4 cols -> really 3 cols
    final widths = List<int>.filled(realCols, 0);
    for (var i = 0; i < names.length; i++) {
      final c = i ~/ rows;
      if (len(names[i]) > widths[c]) widths[c] = len(names[i]);
    }
    final total = widths.fold(0, (sum, w) => sum + w) + gap * (realCols - 1);
    if (total <= width || cols == 1) {
      return [
        for (var r = 0; r < rows; r++)
          [
            for (var c = 0; c < realCols; c++)
              if (c * rows + r < names.length)
                (c * rows + r + rows < names.length)
                    ? names[c * rows + r].padRight(widths[c] + gap)
                    : names[c * rows + r], // last item in a row gets no trailing spaces
          ].join(),
      ];
    }
  }
  return names; // unreachable: cols == 1 always fits
}

/// Prints a list of entries in the chosen format.
void printEntries(List<Entry> entries, LsOptions o, StringSink out, int? width) {
  final names = [for (final e in entries) e.display(o.classify)];
  final useColumns = !o.onePerLine && (o.columns || width != null);
  final lines = useColumns ? formatColumns(names, width ?? 80) : names;
  for (final line in lines) {
    out.writeln(line);
  }
}

/// The whole program. Returns the exit code (0 ok, 1 some path failed, 2 bad usage).
///
/// [width] is the terminal width, or null when output goes to a pipe or file —
/// then, like the real ls, we print one name per line unless -C is given.
Future<int> runLs(List<String> args,
    {required StringSink out, required StringSink err, int? width}) async {
  final LsOptions o;
  try {
    o = parseArgs(args);
  } on UsageException catch (e) {
    err.writeln('ls: ${e.message}');
    err.writeln(usage);
    return 2;
  }
  if (o.help) {
    out.writeln(usage);
    return 0;
  }

  var exit = 0;
  final files = <Entry>[];
  final dirs = <String>[];
  for (final p in o.paths) {
    final type = FileSystemEntity.typeSync(p, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      err.writeln("ls: cannot access '$p': No such file or directory");
      exit = 1;
    } else if (type == FileSystemEntityType.directory) {
      dirs.add(p);
    } else {
      files.add(entryFor(p, p));
    }
  }

  // Like the real ls: plain files first, then each directory under a "name:" header.
  var first = true;
  if (files.isNotEmpty) {
    printEntries(sortEntries(files, o), o, out, width);
    first = false;
  }
  dirs.sort();
  if (o.reverse) dirs.setAll(0, dirs.reversed.toList());
  final showHeaders = o.paths.length > 1;
  for (final d in dirs) {
    if (!first) out.writeln();
    first = false;
    if (showHeaders) out.writeln('$d:');
    try {
      printEntries(await readDirectory(d, o), o, out, width);
    } on FileSystemException catch (e) {
      err.writeln("ls: cannot open directory '$d': ${e.osError?.message ?? e.message}");
      exit = 1;
    }
  }
  return exit;
}

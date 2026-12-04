import 'dart:io';

import 'package:reinventing_the_wheel/reinventing_the_wheel.dart';

Future<void> main(List<String> args) async {
  exitCode = await runLs(
    args,
    out: stdout,
    err: stderr,
    // On a terminal: lay out in columns. In a pipe (ls | wc -l): one name per line.
    width: stdout.hasTerminal ? stdout.terminalColumns : null,
  );
}

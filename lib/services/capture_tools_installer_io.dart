import 'dart:io';

int currentProcessId() => pid;

Future<int> installWindowsCaptureTools() async {
  if (!Platform.isWindows) {
    throw UnsupportedError('Windows capture tool installation is unavailable.');
  }

  final process = await Process.start(
    'winget.exe',
    const [
      'install',
      '--id',
      'WiresharkFoundation.Wireshark',
      '--exact',
      '--source',
      'winget',
      '--force',
      '--interactive',
      '--accept-source-agreements',
      '--accept-package-agreements',
    ],
    runInShell: false,
  );
  final stdoutDone = process.stdout.drain<void>();
  final stderrDone = process.stderr.drain<void>();
  final exitCode = await process.exitCode;
  await Future.wait([stdoutDone, stderrDone]);
  return exitCode;
}

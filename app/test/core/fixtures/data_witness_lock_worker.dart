import 'dart:io';

Future<void> main(List<String> args) async {
  final f = await File(args.single).open(mode: FileMode.append);
  await f.lock(FileLock.exclusive);
  stdout.writeln('LOCKED');
  await stdin.drain<void>();
  await f.close();
}

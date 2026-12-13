#!/usr/bin/env bash
set -u
cd /home/user/proj/extracted/Alaber-A26.20.206-main/app || exit 1
E=/home/user/closure030/evidence
mapfile -t files < <(find test/features/auth -maxdepth 1 -name '*test.dart' | LC_ALL=C sort)
: > "$E/auth.tsv"
for ((i=0;i<${#files[@]};i+=5)); do
  name="auth-$((i/5+1))"
  batch=("${files[@]:i:5}")
  printf '%s\n' "${batch[@]}" > "$E/$name.files"
  timeout 240s /home/user/sdk/flutter/bin/flutter test --no-pub --reporter expanded "${batch[@]}" > "$E/$name.log" 2>&1
  rc=$?; printf '%s\n' "$rc" > "$E/$name.exit"
  printf '%s\t%s\n' "$name" "$rc" >> "$E/auth.tsv"
done
printf 'done\n' > "$E/auth.done"

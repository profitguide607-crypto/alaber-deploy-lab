#!/usr/bin/env bash
cd /home/user/proj/extracted/Alaber-A26.20.206-main || exit 1
E=/home/user/closure030/evidence
export WEB_ROOT="$PWD/app/build/web" BUNDLE_SOURCE_COMMIT=8846df89e9307c490a22833159d3a61d45a530a1 PLAYWRIGHT_MODULE=/home/user/browser-tools/node_modules/playwright
for pair in ${*:-ar:390 en:900}; do
  export LANG_CASE=${pair%:*} QA_WIDTH=${pair#*:}
  name="web-$LANG_CASE-$QA_WIDTH"
  export CLOSURE_EVIDENCE_DIR="$E/$name"
  timeout 155s node /home/user/closure030/matrix.cjs > "$E/$name.log" 2>&1
  echo $? > "$E/$name.exit"
done

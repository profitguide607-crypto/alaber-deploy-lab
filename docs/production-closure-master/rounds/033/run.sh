cd /home/user/proj/extracted/Alaber-A26.20.206-main || exit 1
E=/home/user/closure033/evidence
export WEB_ROOT="$PWD/app/build/web" BUNDLE_SOURCE_COMMIT=8846df89e9307c490a22833159d3a61d45a530a1 PLAYWRIGHT_MODULE=/home/user/browser-tools/node_modules/playwright
for pair in "$@"; do
 export LANG_CASE=${pair%:*} QA_WIDTH=${pair#*:} SELECT_COMPANY=${SELECT_COMPANY_OVERRIDE:-1}
 name="${CASE_PREFIX:-}$LANG_CASE-$QA_WIDTH"; export CLOSURE_EVIDENCE_DIR="$E/$name"
 timeout 140s node /home/user/closure033/matrix.cjs > "$E/$name.log" 2>&1; echo $? > "$E/$name.exit"
done

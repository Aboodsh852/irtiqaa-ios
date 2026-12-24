#!/usr/bin/env bash
# One part of the tests on one iPhone, in light and then in dark.  ci/test.sh <shard> <small|large>
set -uo pipefail
shard=$1; size=$2; mkdir -p out raw
xcrun simctl list devices available -j > devices.json
read -r ID NAME <<< "$(python3 ci/phone.py "$size")"
echo "$shard on $NAME"
run=$(ls build/Products/*.xctestrun | head -1)
only=$(python3 -c 'import json,sys; print(" ".join("-only-testing:"+t for t in json.load(open("ci/shards.json"))[sys.argv[1]]))' "$shard")
xcrun simctl boot "$ID" || true; xcrun simctl bootstatus "$ID" -b || true
looks="light dark"; { [ "$shard" = unit ] || [ "$shard" = store ]; } && looks=light
failed=0
for look in $looks; do
  xcrun simctl ui "$ID" appearance $look || true
  xcrun simctl status_bar "$ID" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 || true
  tag="$shard-$size-$look"
  # A test that fails once is tried again, so one slow moment of the machine is not a failure; both tries stay in the log.
  xcodebuild test-without-building -xctestrun "$run" -destination "platform=iOS Simulator,id=$ID" $only \
    -retry-tests-on-failure -test-iterations 2 -test-timeouts-enabled YES -default-test-execution-time-allowance 900 -maximum-test-execution-time-allowance 900 \
    -resultBundlePath "raw/$tag.xcresult" > "out/$tag.txt" 2>&1 || failed=1
  grep -E "Test Case .*(passed|failed)|error: -\[" "out/$tag.txt" | sed 's/^ *//' | tail -40
  xcrun xcresulttool get test-results summary --path "raw/$tag.xcresult" > "out/$tag.json" || true
  mkdir -p "raw/$tag"; xcrun xcresulttool export attachments --path "raw/$tag.xcresult" --output-path "raw/$tag" > /dev/null || true
  python3 ci/shots.py "$tag" "$size-$look" || true
done
exit $failed

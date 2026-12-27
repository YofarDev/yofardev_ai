#!/bin/bash
# Every run of the film, one after another (~30 min). Display 2 must be free.
cd "$(dirname "$0")/.."
for run in lamp hello weather touch_owl touch_kettle touch_curtain touch_window \
  touch_gull touch_squirrel touch_plant storm tour goodnight; do
  echo "=== $run"; film/capture.sh $run 576 1024
done
echo "=== all captures done"

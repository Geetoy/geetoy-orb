#!/bin/bash
set -euo pipefail
cd /opt/geetoy/repo-aielf
mkdir -p /opt/geetoy/py312bin
ln -sf /usr/bin/python3.12 /opt/geetoy/py312bin/python3
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export PATH=/opt/geetoy/py312bin:/opt/geetoy/node-v24.22.1-linux-x64/bin:$JAVA_HOME/bin:$PATH
export NODE=/opt/geetoy/node-v24.22.1-linux-x64/bin/node
bash tooling/ohos/check-arkts.sh \
  --sdk /opt/geetoy/ohos-sdk-26-linux \
  --work /opt/geetoy/work-check-arkts-interconnect-control-r7 \
  --full --hms-stubs \
  --aot /opt/geetoy/aot-interconnect-control \
  --native /opt/geetoy/out-native-aielf-image \
  --runtime /opt/geetoy/composed-runtime7/dsh-runtime-rawfile.zip \
  --node-headers /opt/geetoy/node-v24.22.1/src

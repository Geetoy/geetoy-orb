#!/bin/bash
set -euo pipefail
cd /opt/geetoy/repo-aielf
SIGN=/root/keys/dsh-ohos
SDK=/opt/geetoy/ohos-sdk-26-linux
HAP="$(ls -t /opt/geetoy/work-check-arkts-interconnect-control-r7/check-*/app/ohos/entry/build/default/outputs/default/entry-default-unsigned.hap | head -1)"
OUT=/opt/geetoy/ai-elf-0.2.1-ohos-interconnect-control-r7-signed.hap
DEST="/mnt/f/AI ELF/artifacts/ai-elf-0.2.1-ohos-signed-interconnect-control-r7.hap"
pass="$(<"$SIGN/password")"
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export DSH_OHOS_SIGN_KEYSTORE="$SIGN/key.p12"
export DSH_OHOS_SIGN_CERTIFICATE="$SIGN/debug.cer"
export DSH_OHOS_SIGN_PROFILE="$SIGN/debug.p7b"
export DSH_OHOS_SIGN_KEY_ALIAS=dshDebug
export DSH_OHOS_SIGN_KEY_PASSWORD="$pass"
export DSH_OHOS_SIGN_STORE_PASSWORD="$pass"
export DSH_OHOS_SIGN_TOOL="$SDK/toolchains/lib/hap-sign-tool.jar"
/usr/bin/python3.12 -I -B tooling/ohos/hap-distribution.py sign --input "$HAP" --output "$OUT"
cp "$OUT" "$DEST"
stat -c '%s %n' "$OUT" "$DEST"
sha256sum "$OUT" "$DEST"

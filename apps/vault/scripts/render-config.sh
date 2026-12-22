#!/bin/sh
set -eu

tmpl="/vault/config/vault.hcl.tmpl"
out="/vault/runtime/vault.hcl"

: "${KMS_ADDR:=https://vault-kms:8200}"
: "${KMS_MOUNT_PATH:=transit}"
: "${KMS_KEY_NAME:=autounseal}"

mkdir -p /vault/runtime

awk '
  function esc(s) {
    gsub(/\\/, "\\\\", s)
    gsub(/"/, "\\\"", s)
    return s
  }
  {
    gsub(/__KMS_ADDR__/, esc(ENVIRON["KMS_ADDR"]))
    gsub(/__KMS_MOUNT_PATH__/, esc(ENVIRON["KMS_MOUNT_PATH"]))
    gsub(/__KMS_KEY_NAME__/, esc(ENVIRON["KMS_KEY_NAME"]))
    print
  }
' "$tmpl" > "$out"
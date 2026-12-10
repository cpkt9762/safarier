#!/usr/bin/env bash
# 准备 Safarier 自带的 sing-box-extended（支持 XHTTP / VLESS Reality / Hysteria2 等）：
# 默认拉取 shtorm-7/sing-box-extended 官方发布的 darwin/arm64 和 darwin/amd64 二进制，
# 有 lipo 时合并成 Universal 后打进 Safarier.app/Contents/Helpers。
# 产物输出到 out/sing-box/（sing-box-arm64、sing-box-amd64、LICENSE、COPYING、SOURCE；
# 有 lipo 时另有合并好的 Universal sing-box）。
# 环境变量：SINGBOX_VERSION（默认 1.14.6-extended-2.7.4），
#           SINGBOX_REPO（默认 shtorm-7/sing-box-extended），
#           SINGBOX_ARCHS（默认 "arm64 amd64"）。
set -euo pipefail

VERSION="${SINGBOX_VERSION:-1.14.6-extended-2.7.4}"
REPO="${SINGBOX_REPO:-shtorm-7/sing-box-extended}"
ARCHS="${SINGBOX_ARCHS:-arm64 amd64}"
cd "$(dirname "$0")/.."
OUT="$PWD/out/sing-box"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

CURL_RETRY=(--fail --location --retry 3 --retry-all-errors --connect-timeout 20 --max-time 180)
auth=()
[ -n "${GH_TOKEN:-}" ] && auth=(-H "Authorization: Bearer $GH_TOKEN")

rm -rf "$OUT"
mkdir -p "$OUT"
for arch in $ARCHS; do
  asset="sing-box-${VERSION}-darwin-${arch}.tar.gz"
  url="https://github.com/${REPO}/releases/download/v${VERSION}/${asset}"
  echo "==> 下载 ${REPO} v${VERSION} darwin/${arch}"
  curl "${CURL_RETRY[@]}" ${auth[@]+"${auth[@]}"} "$url" -o "$WORK/$asset"
  mkdir -p "$WORK/$arch"
  tar -xzf "$WORK/$asset" -C "$WORK/$arch"
  bin="$(find "$WORK/$arch" -type f -name sing-box | head -n 1)"
  [ -n "$bin" ] || { echo "压缩包 ${asset} 中未找到 sing-box 可执行文件" >&2; exit 1; }
  cp "$bin" "$OUT/sing-box-$arch"
  chmod 755 "$OUT/sing-box-$arch"
done

if command -v lipo >/dev/null 2>&1 && [ -f "$OUT/sing-box-arm64" ] && [ -f "$OUT/sing-box-amd64" ]; then
  lipo -create -output "$OUT/sing-box" "$OUT/sing-box-arm64" "$OUT/sing-box-amd64"
  chmod 755 "$OUT/sing-box"
  echo "==> 已合并 Universal：$(lipo -archs "$OUT/sing-box")"
fi

curl "${CURL_RETRY[@]}" "https://raw.githubusercontent.com/${REPO}/v${VERSION}/LICENSE" -o "$OUT/LICENSE"
if ! curl "${CURL_RETRY[@]}" https://www.gnu.org/licenses/gpl-3.0.txt -o "$OUT/COPYING"; then
  echo "==> www.gnu.org 下载失败，改用 GitHub 许可证 API 的 GPL-3.0 全文" >&2
  curl "${CURL_RETRY[@]}" -H 'Accept: application/vnd.github+json' ${auth[@]+"${auth[@]}"} https://api.github.com/licenses/gpl-3.0 \
    | python3 -c 'import json, sys; sys.stdout.write(json.load(sys.stdin)["body"])' > "$OUT/COPYING"
fi
grep -q 'GNU GENERAL PUBLIC LICENSE' "$OUT/COPYING"
{
  echo "sing-box-extended ${VERSION}，GPL-3.0-or-later（版权声明见 LICENSE，许可证全文见 COPYING），未修改源码。"
  echo "源码：https://github.com/${REPO}/tree/v${VERSION}"
  echo "Safarier.app 里的 sing-box 是下面各官方发布切片用 lipo -create 合并的 Universal 文件："
  for arch in $ARCHS; do
    echo "  darwin/${arch}：https://github.com/${REPO}/releases/download/v${VERSION}/sing-box-${VERSION}-darwin-${arch}.tar.gz"
    echo "    sha256 $(sha256 "$OUT/sing-box-$arch")"
  done
} > "$OUT/SOURCE"
ls -la "$OUT"

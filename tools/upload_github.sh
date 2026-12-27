#!/system/bin/sh
# 手机端一键发布到 GitHub（不依赖电脑 / git）
# 用法:
#   GITHUB_TOKEN=ghp_xxx sh tools/upload_github.sh [仓库名] [private: false|true]
# 说明:
#   - 需要 Personal access token：
#     GitHub 网页 → Settings → Developer settings → Personal access tokens
#     · Classic token：勾选 repo 权限即可
#     · Fine-grained token：给 Contents 读写 + Administration 读写的仓库权限（或按提示授权）
#   - 脚本会创建（或复用同名）仓库，并上传 README.md / LICENSE / patch/ / tools/ 全部文件。
set -eu

TOKEN=${GITHUB_TOKEN:?请先设置 GITHUB_TOKEN}
REPO=${1:-bjm-hyxd-26-patch}
PRIVATE=${2:-false}
DIR=$(cd "$(dirname "$0")/.." && pwd)
API=https://api.github.com
AUTH="Authorization: Bearer $TOKEN"

api() {
  curl -sS -H "$AUTH" -H "Accept: application/vnd.github+json" \
       -H "X-GitHub-Api-Version: 2022-11-28" "$@"
}

# 1) 当前用户
LOGIN=$(api "$API/user" | grep -o '"login"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n 1 | cut -d'"' -f 4)
if [ -z "$LOGIN" ]; then
  echo "无法读取 GitHub 用户，token 可能无效或没有权限" >&2
  api "$API/user" | head -c 300 >&2
  exit 1
fi
echo "用户: $LOGIN"

# 2) 创建仓库（已存在则复用）
CREATE=$(api -X POST "$API/user/repos" \
  -d "{\"name\":\"$REPO\",\"description\":\"白小茂荒野 2.6 卡密绕过补丁 (开源)\",\"private\":$PRIVATE}")
if printf '%s' "$CREATE" | grep -q "name already exists"; then
  echo "仓库已存在，改为更新文件: $LOGIN/$REPO"
elif printf '%s' "$CREATE" | grep -q '"full_name"'; then
  echo "已创建仓库: $LOGIN/$REPO"
else
  echo "创建仓库返回:" >&2
  printf '%s' "$CREATE" | head -c 400 >&2; echo >&2
  exit 1
fi

# 3) 逐个上传文件（已存在则带 sha 覆盖）
upload() {
  SRC=$1
  DEST=$2
  B64=$(base64 "$SRC" | tr -d '\n')
  SHA=$(api "$API/repos/$LOGIN/$REPO/contents/$DEST" \
        | grep -o '"sha"[[:space:]]*:[[:space:]]*"[0-9a-f]\{40\}"' | head -n 1 | cut -d'"' -f 4 || true)
  if [ -n "$SHA" ]; then EXTRA=",\"sha\":\"$SHA\""; else EXTRA=""; fi
  TMP_JSON=/data/local/tmp/bjm-gh-$$.json
  printf '{"message":"add %s","content":"%s"%s}' "$DEST" "$B64" "$EXTRA" > "$TMP_JSON"
  RES=$(api -X PUT "$API/repos/$LOGIN/$REPO/contents/$DEST" --data-binary "@$TMP_JSON")
  rm -f "$TMP_JSON"
  if printf '%s' "$RES" | grep -q '"content"'; then
    echo "  已上传: $DEST"
  else
    echo "  上传失败: $DEST" >&2
    printf '%s' "$RES" | head -c 300 >&2; echo >&2
    exit 1
  fi
}

upload "$DIR/README.md"            "README.md"
upload "$DIR/LICENSE"              "LICENSE"
upload "$DIR/patch/auth_snapshot.s" "patch/auth_snapshot.s"
upload "$DIR/tools/build.sh"        "tools/build.sh"
upload "$DIR/tools/upload_github.sh" "tools/upload_github.sh"

echo "完成: https://github.com/$LOGIN/$REPO"

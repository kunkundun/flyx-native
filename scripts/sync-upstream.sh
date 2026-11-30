#!/usr/bin/env bash
# 同步上游 kure29/flyx 到本仓库（重定基线流程）
#
#   ./scripts/sync-upstream.sh <上游版本，如 3.11.1>
#
# 本仓库是「原生部署改造版」，与上游差异固定在这些地方，因此同步方式是：
#   1) 拉取上游目标版本，与本仓库的基线版本做 diff
#   2) 把 diff 打到当前树上（3-way），冲突按下面的清单手工处理
#
# 本仓库自有改动清单（同步时保护）：
#   go-backend/internal/webserver/            面板 web 层（内嵌前端 / 路径注入 / 同端口 TLS）
#   go-backend/internal/app/panel.go          双监听生命周期
#   go-backend/internal/app/app.go            接入 PanelServer + Reload
#   go-backend/cmd/paneld/main.go             SIGHUP 重绑 + 版本号
#   go-backend/internal/http/handler/handler.go       面板配置变更后重绑
#   go-backend/internal/http/handler/upgrade.go       githubRepo = kunkundun/flyx-native
#   go-backend/internal/http/handler/node_mutations.go 安装命令 PROXY_ENABLED=auto
#   vite-frontend/{index.html,vite.config.ts,src/main.tsx,src/vite-env.d.ts,
#                  src/utils/base.ts,src/api/*.ts,src/pages/config.tsx}
#   install.sh / install-panel.sh / deploy/ / docs/native-deploy.md
#   .github/workflows/ci-build.yml（先构建前端再 embed；无 Docker 镜像任务）
set -euo pipefail

VERSION="${1:?用法: $0 <上游版本，如 3.11.1>}"
BASE="$(cat .upstream-base 2>/dev/null || echo "")"
[ -n "$BASE" ] || { echo "缺少 .upstream-base（记录当前同步的上游版本）"; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
echo "▶ 上游基线：$BASE → 目标：$VERSION"
git clone -q --filter=blob:none --no-checkout https://github.com/kure29/flyx "$TMP/up"
(
  cd "$TMP/up"
  git fetch -q --depth 1 origin "refs/tags/$BASE:refs/tags/$BASE" || echo "⚠️ 取不到基线 tag $BASE，请手工指定"
  git fetch -q --depth 1 origin "refs/tags/$VERSION:refs/tags/$VERSION"
  git diff "$BASE..$VERSION" >"$TMP/upstream.patch"
)
echo "▶ 补丁：$TMP/upstream.patch（$(wc -l <"$TMP/upstream.patch") 行）"
git apply --3way "$TMP/upstream.patch" || {
  echo "⚠️ 有冲突：按文件头注释里的清单逐个解决，然后："
  echo "   echo $VERSION > .upstream-base && git add -A && git commit"
  exit 1
}
echo "$VERSION" >.upstream-base
echo "✅ 已应用，请检查上面清单里的自有改动是否还在，再跑："
echo "   (cd go-backend && go build ./... && go test ./...)"
echo "   (cd vite-frontend && pnpm tsc --noEmit && pnpm build)"

#!/usr/bin/env bash
# =============================================================================
# update.sh — rp-setup を GitHub の最新に更新し、コマンドを登録し直す
#
# 使い方:
#   rp-update            （bootstrap 後はこのコマンド名で呼べます）
#   rp-update --no-pull  （取り込みはせず、コマンドの登録だけやり直す）
#
# bin/ にあるファイルは、拡張子を外した名前で /usr/local/bin に登録されます。
#   bin/netmode.sh → netmode
# =============================================================================
set -euo pipefail

info() { printf '\033[1;34m[rp-update]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[rp-update]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[rp-update]\033[0m %s\n' "$*" >&2; exit 1; }

# /usr/local/bin/rp-update（シンボリックリンク）から呼ばれても、実体の場所を見つける
REPO_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
LINK_DIR="/usr/local/bin"

[[ $EUID -ne 0 ]] || die "sudo を付けずに実行してください。"

# ---------------------------------------------------------------- 取り込み
if [[ "${1:-}" != "--no-pull" ]]; then
  cd "$REPO_DIR"
  # 登録時に chmod +x するので、実行権限の違いは「書き換え」とみなさない
  git config core.fileMode false
  if ! git diff --quiet || ! git diff --cached --quiet; then
    warn "このラズパイで直接書き換えたファイルがあります:"
    git status --short >&2
    die "更新を止めました。変更を残すなら GitHub 側に反映し、捨てるなら 'git -C $REPO_DIR checkout -- .' を実行してから、もう一度 rp-update してください。"
  fi
  before="$(git rev-parse HEAD)"
  info "GitHub から最新を取り込みます"
  git pull --ff-only
  after="$(git rev-parse HEAD)"
  if [[ "$before" == "$after" ]]; then
    info "すでに最新です"
  else
    info "更新しました:"
    git --no-pager log --oneline "$before..$after"
  fi
fi

# ---------------------------------------------------------------- コマンド登録
link() {  # link <実体> <コマンド名>
  local target="$1" name="$2" dest="$LINK_DIR/$2"
  chmod +x "$target"
  if [[ -e "$dest" && ! -L "$dest" ]]; then
    warn "$dest は別のファイルなので登録をスキップしました"
    return
  fi
  if [[ "$(readlink -f "$dest" 2>/dev/null)" != "$target" ]]; then
    sudo ln -sfn "$target" "$dest"
    info "登録: $name"
  fi
}

link "$REPO_DIR/update.sh" "rp-update"

if [[ -d "$REPO_DIR/bin" ]]; then
  for f in "$REPO_DIR"/bin/*; do
    [[ -f "$f" ]] || continue
    name="$(basename "$f")"
    link "$f" "${name%.*}"
  done
fi

# リポジトリから消えたコマンドの、切れたリンクを片付ける
for l in "$LINK_DIR"/*; do
  [[ -L "$l" ]] || continue
  t="$(readlink "$l")"
  if [[ "$t" == "$REPO_DIR"/* && ! -e "$t" ]]; then
    sudo rm -f "$l"
    info "削除: $(basename "$l")（リポジトリから無くなったため）"
  fi
done

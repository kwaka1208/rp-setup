#!/usr/bin/env bash
# =============================================================================
# bootstrap.sh — Git が入っていないラズパイに rp-setup を取り込む（初回だけ実行）
#
# 使い方（ラズパイで、sudo を付けずに実行）:
#   curl -fsSL https://raw.githubusercontent.com/kwaka1208/rp-setup/main/bootstrap.sh | bash
#
# してくれること:
#   1. git が無ければ apt でインストール
#   2. このリポジトリを ~/rp-setup に clone（既にあれば更新だけ）
#   3. update.sh を実行して、bin/ のコマンドを /usr/local/bin に登録
#
# 以後の更新は `rp-update` だけで済みます。
#
# 環境変数で変えられるもの:
#   RP_SETUP_DIR=~/rp-setup   置き場所
#   RP_SETUP_REPO=https://github.com/kwaka1208/rp-setup.git
#   RP_SETUP_BRANCH=main
# =============================================================================
set -euo pipefail

REPO_URL="${RP_SETUP_REPO:-https://github.com/kwaka1208/rp-setup.git}"
BRANCH="${RP_SETUP_BRANCH:-main}"
DEST="${RP_SETUP_DIR:-$HOME/rp-setup}"

info() { printf '\033[1;34m[bootstrap]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[bootstrap]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[bootstrap]\033[0m %s\n' "$*" >&2; exit 1; }

# root で実行されると clone したファイルの持ち主が root になり、
# 以後の git pull に毎回 sudo が要るので、一般ユーザーでの実行を求める
if [[ $EUID -eq 0 ]]; then
  die "sudo を付けずに、普段のユーザーで実行してください（必要なところだけ sudo を使います）。"
fi

command -v sudo >/dev/null 2>&1 || die "sudo がありません。"

# ---------------------------------------------------------------- 1. git
if command -v git >/dev/null 2>&1; then
  info "git はインストール済みです（$(git --version)）"
else
  info "git をインストールします（パスワードを聞かれたら入力してください）"
  sudo apt-get update
  sudo apt-get install -y git
fi

# ---------------------------------------------------------------- 2. clone
if [[ -d "$DEST/.git" ]]; then
  info "$DEST は取り込み済みです。更新だけ行います。"
elif [[ -e "$DEST" ]]; then
  die "$DEST が既にあります（Git 管理ではありません）。別の名前に移してから再実行するか、RP_SETUP_DIR で置き場所を変えてください。"
else
  info "$REPO_URL を $DEST に取り込みます"
  git clone --branch "$BRANCH" "$REPO_URL" "$DEST"
fi

# ---------------------------------------------------------------- 3. 仕上げ
bash "$DEST/update.sh"

info "完了しました。以後の更新は: rp-update"

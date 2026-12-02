#!/usr/bin/env bash
# =============================================================================
# netmode.sh — Raspberry Pi のネットワークモード切り替え（NetworkManager / nmcli）
#
# 対象: Raspberry Pi OS Bookworm 以降（NetworkManager 使用）
#       Raspberry Pi 3 / 4 / 5
#
# 使い方:
#   sudo netmode setup                 有線の接続プロファイル（固定IP / DHCP）を作成
#   sudo netmode wifi-set "SSID"       Wi-Fi の接続先を登録（パスワードは対話入力）
#   sudo netmode wifi-on               Wi-Fi をオン（登録済みの接続先へつなぐ）
#   sudo netmode wifi-off              Wi-Fi をオフ
#   sudo netmode static [IP/プレフィックス]  有線LANを固定IPモードに
#   sudo netmode dhcp                  有線LANをDHCPモードに
#        netmode status                現在の状態を表示
#
# 環境変数で既定値を変えられます:
#   ETH_IF=eth0  WIFI_IF=wlan0  STATIC_ADDR=192.168.10.2/24
# =============================================================================
set -euo pipefail

ETH_IF="${ETH_IF:-eth0}"
WIFI_IF="${WIFI_IF:-wlan0}"
STATIC_ADDR="${STATIC_ADDR:-192.168.10.2/24}"

PROFILE_STATIC="eth-static"
PROFILE_DHCP="eth-dhcp"
PROFILE_WIFI="wifi"

# ---------------------------------------------------------------- 共通処理

info()  { printf '\033[1;34m[netmode]\033[0m %s\n' "$*"; }
warn()  { printf '\033[1;33m[netmode]\033[0m %s\n' "$*" >&2; }
die()   { printf '\033[1;31m[netmode]\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
  sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

require_nm() {
  command -v nmcli >/dev/null 2>&1 \
    || die "nmcli が見つかりません。NetworkManager を使っていない OS（Bullseye 以前など）では使えません。"
  systemctl is-active --quiet NetworkManager \
    || die "NetworkManager が動いていません（sudo systemctl start NetworkManager）。"
}

require_root() {
  if [[ $EUID -ne 0 ]]; then
    exec sudo -E "$0" "$@"
  fi
}

profile_exists() {
  nmcli -t -f NAME connection show | grep -Fxq "$1"
}

# 有線プロファイルのうち、選んだ方を起動時の優先にし、もう一方を自動接続しないようにする
prefer_eth_profile() {
  local use="$1" other="$2"
  nmcli connection modify "$use"   connection.autoconnect yes connection.autoconnect-priority 100
  nmcli connection modify "$other" connection.autoconnect no  connection.autoconnect-priority 0
}

ssh_warning() {
  if [[ -n "${SSH_CONNECTION:-}" ]]; then
    warn "SSH 経由で実行しています。経路が変わると、この接続はいったん切れます。"
  fi
}

# ---------------------------------------------------------------- 各コマンド

cmd_setup() {
  if profile_exists "$PROFILE_STATIC"; then
    info "$PROFILE_STATIC は作成済みです（スキップ）"
  else
    nmcli connection add type ethernet ifname "$ETH_IF" con-name "$PROFILE_STATIC" \
      ipv4.method manual ipv4.addresses "$STATIC_ADDR" ipv4.never-default yes \
      ipv6.method disabled \
      connection.autoconnect no
    info "$PROFILE_STATIC を作成しました（$ETH_IF / $STATIC_ADDR）"
  fi

  if profile_exists "$PROFILE_DHCP"; then
    info "$PROFILE_DHCP は作成済みです（スキップ）"
  else
    nmcli connection add type ethernet ifname "$ETH_IF" con-name "$PROFILE_DHCP" \
      ipv4.method auto \
      connection.autoconnect yes connection.autoconnect-priority 100
    info "$PROFILE_DHCP を作成しました（$ETH_IF / DHCP）"
  fi

  info "次は必要に応じて: sudo $0 wifi-set \"SSID\""
}

cmd_wifi_set() {
  local ssid="${1:-}"
  [[ -n "$ssid" ]] || die "SSID を指定してください: sudo $0 wifi-set \"SSID\""

  local psk
  read -r -s -p "「$ssid」のパスワード: " psk; echo
  [[ ${#psk} -ge 8 ]] || die "パスワードは 8 文字以上が必要です。"

  if profile_exists "$PROFILE_WIFI"; then
    nmcli connection modify "$PROFILE_WIFI" \
      802-11-wireless.ssid "$ssid" wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$psk"
    info "Wi-Fi の接続先を「$ssid」に変更しました"
  else
    nmcli connection add type wifi ifname "$WIFI_IF" con-name "$PROFILE_WIFI" \
      ssid "$ssid" wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$psk" \
      connection.autoconnect yes
    info "Wi-Fi の接続先「$ssid」を登録しました"
  fi
  info "つなぐには: sudo $0 wifi-on"
}

cmd_wifi_on() {
  nmcli radio wifi on
  info "Wi-Fi をオンにしました"
  if profile_exists "$PROFILE_WIFI"; then
    sleep 2
    if nmcli connection up "$PROFILE_WIFI" >/dev/null 2>&1; then
      info "「$PROFILE_WIFI」に接続しました"
    else
      warn "「$PROFILE_WIFI」に接続できませんでした（圏外・SSID/パスワード違いなど）。自動接続を待つか、status で確認してください。"
    fi
  else
    warn "Wi-Fi の接続先が未登録です: sudo $0 wifi-set \"SSID\""
  fi
}

cmd_wifi_off() {
  if [[ -n "${SSH_CONNECTION:-}" ]] && nmcli -t -f DEVICE,STATE device | grep -q "^${WIFI_IF}:connected"; then
    warn "Wi-Fi 経由の SSH なら、この操作で接続が切れます。"
  fi
  nmcli radio wifi off
  info "Wi-Fi をオフにしました"
}

cmd_static() {
  profile_exists "$PROFILE_STATIC" || die "$PROFILE_STATIC がありません。先に: sudo $0 setup"
  if [[ -n "${1:-}" ]]; then
    [[ "$1" == */* ]] || die "IP はプレフィックス付きで指定してください（例: 192.168.10.2/24）"
    nmcli connection modify "$PROFILE_STATIC" ipv4.addresses "$1"
    info "固定IPを $1 に変更しました"
  fi
  prefer_eth_profile "$PROFILE_STATIC" "$PROFILE_DHCP"
  ssh_warning
  nmcli connection up "$PROFILE_STATIC" >/dev/null
  local addr
  addr=$(nmcli -g ipv4.addresses connection show "$PROFILE_STATIC")
  info "有線LANを固定IPモードにしました（$ETH_IF / $addr）"
}

cmd_dhcp() {
  profile_exists "$PROFILE_DHCP" || die "$PROFILE_DHCP がありません。先に: sudo $0 setup"
  prefer_eth_profile "$PROFILE_DHCP" "$PROFILE_STATIC"
  ssh_warning
  if nmcli connection up "$PROFILE_DHCP" >/dev/null 2>&1; then
    info "有線LANを DHCP モードにしました"
  else
    warn "DHCP で IP を取得できませんでした。ルーターやハブにつながっているか確認してください（設定は DHCP モードのままです）。"
  fi
}

cmd_status() {
  echo "■ Wi-Fi 電源: $(nmcli radio wifi)"
  echo
  echo "■ デバイス"
  nmcli -f DEVICE,TYPE,STATE,CONNECTION device status | grep -E "DEVICE|${ETH_IF}|${WIFI_IF}" || true
  echo
  echo "■ IPv4 アドレス"
  ip -4 -brief addr show | grep -E "${ETH_IF}|${WIFI_IF}" || echo "（なし）"
  echo
  echo "■ このスクリプトのプロファイル"
  for p in "$PROFILE_STATIC" "$PROFILE_DHCP" "$PROFILE_WIFI"; do
    if profile_exists "$p"; then
      printf '  %-11s 自動接続=%s\n' "$p" "$(nmcli -g connection.autoconnect connection show "$p")"
    else
      printf '  %-11s （未作成）\n' "$p"
    fi
  done
}

# ---------------------------------------------------------------- 入口

main() {
  local cmd="${1:-}"
  [[ -n "$cmd" ]] || usage 1
  shift || true

  case "$cmd" in
    -h|--help|help) usage 0 ;;
    status)         require_nm; cmd_status ;;
    setup|wifi-set|wifi-on|wifi-off|static|dhcp)
      require_root "$cmd" "$@"
      require_nm
      case "$cmd" in
        setup)    cmd_setup ;;
        wifi-set) cmd_wifi_set "$@" ;;
        wifi-on)  cmd_wifi_on ;;
        wifi-off) cmd_wifi_off ;;
        static)   cmd_static "$@" ;;
        dhcp)     cmd_dhcp ;;
      esac
      ;;
    *) warn "不明なコマンド: $cmd"; usage 1 ;;
  esac
}

main "$@"

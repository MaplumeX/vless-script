#!/usr/bin/env bash

set -Eeuo pipefail
umask 077

readonly XRAY_INSTALL_URL_SYSTEMD="https://github.com/XTLS/Xray-install/raw/main/install-release.sh"
readonly XRAY_INSTALL_URL_OPENRC="https://github.com/XTLS/Xray-install/raw/main/alpinelinux/install-release.sh"
readonly GEOIP_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
readonly GEOSITE_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
readonly CADDY_APT_KEY_URL="https://dl.cloudsmith.io/public/caddy/stable/gpg.key"
readonly CADDY_APT_LIST_URL="https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt"
readonly CADDY_APT_KEYRING="/usr/share/keyrings/caddy-stable-archive-keyring.gpg"
readonly XRAY_BIN="/usr/local/bin/xray"
readonly CONFIG_DIR="/usr/local/etc/xray"
readonly CONFIG_FILE="${CONFIG_DIR}/config.json"
readonly ASSET_DIR="/usr/local/share/xray"
readonly CADDY_FILE="/etc/caddy/Caddyfile"
readonly CADDY_MARK="# Managed by vless-reality install.sh"
readonly HAPROXY_FILE="/etc/haproxy/haproxy.cfg"
readonly HAPROXY_MARK="# Managed by vless-reality install.sh"
readonly REALM_BIN="/usr/local/bin/realm"
readonly REALM_DIR="/etc/realm"
readonly REALM_FILE="${REALM_DIR}/config.toml"
readonly REALM_MARK="# Managed by vless-reality install.sh"
readonly STATE_FILE_XRAY="${CONFIG_DIR}/.install-state"
readonly STATE_FILE_REALM="${REALM_DIR}/.install-state"
# 客户端契约版本号：仅当修改了对应生成算法/协议字段且希望老节点在 --update 时同步切换才 +1。
readonly XHTTP_PATH_REV="1"
readonly XHTTP_OBFS_REV="1"
readonly VLESS_ENC_REV="1"
readonly REALM_RELEASE_BASE="https://github.com/zhboner/realm/releases/latest/download"
readonly SCRIPT_RAW_URL="https://raw.githubusercontent.com/MaplumeX/vless-xhttp-script/main/install.sh"
readonly SITE_ROOT="/var/www"
readonly PORT="443"
readonly XHTTP_LOCAL_PORT="30001"
readonly CADDY_LOCAL_HTTPS_PORT="8443"
readonly REALITY_LOCAL_PORT="10443"
readonly REALITY_FALLBACK_PORT="4431"
readonly UP_ORIGIN_PORT="20443"
readonly DOWN_ORIGIN_PORT="20444"
readonly VISION_FLOW="xtls-rprx-vision"
readonly DEFAULT_ECH_CONFIG="cloudflare-ech.com+https://dns.alidns.com/dns-query"
readonly FINGERPRINTS="chrome firefox safari ios android edge 360 qq random randomized randomizednoalpn unsafe"
readonly REALITY_FINGERPRINTS="chrome firefox safari ios android edge 360 qq random randomized randomizednoalpn"

mode=""
reality_domain=""
up_domain=""
down_domain=""
down_reality=""
up_relay=""
down_relay=""
origin_address=""
relay_remote=""
relay_remote_port=""
relay_domain=""
relay_no_http="false"
relay_udp="false"
server_address=""
fingerprint="chrome"
fingerprint_set="false"
alpn=""
up_alpn=""
down_alpn=""
cdn_mode=""
cdn_address=""
ech=""
ech_on_cli="false"
ech_off_cli="false"
ech_config="$DEFAULT_ECH_CONFIG"
ech_config_set="false"
site_domains=()
xpadding_obfs=""
xpadding_header=""
xsession_header=""
xseq_header=""
vless_enc=""
vless_decryption="none"
vless_encryption="none"
vless_flow=""
public_ipv6=""
detected_ipv4=""
detected_ipv6=""
public_ips_probed="false"

# CLI 显式传参标记（用于严格冲突校验与区分交互输入）
mode_cli="false"
domain_cli="false"
up_domain_cli="false"
down_domain_cli="false"
down_reality_cli="false"
up_relay_cli="false"
down_relay_cli="false"
origin_address_cli="false"
relay_remote_cli="false"
relay_remote_port_cli="false"
relay_no_http_cli="false"
relay_udp_cli="false"
address_cli="false"
cdn_mode_cli="false"
cdn_address_cli="false"
vless_enc_cli="false"
xpadding_obfs_cli="false"
alpn_cli="false"
up_alpn_cli="false"
down_alpn_cli="false"
skip_https_check_cli="false"

# 运行控制开关
force="false"
force_xray="false"
force_caddy="false"
force_haproxy="false"
force_realm="false"
non_interactive="false"
skip_https_check="false"
check_only="false"
json_output="false"
json_emitted="false"
update_mode="false"
upgrade_binaries="false"
keep_credentials="false"
keep_credentials_cli="false"
rotate_credentials="false"

# 更新模式：已保存的拓扑状态与当前 config.json 凭据快照
state_file_loaded=""
state_format=""
state_mode=""
state_reality_domain=""
state_server_address=""
state_cdn_mode=""
state_up_domain=""
state_down_domain=""
state_down_reality=""
state_up_relay=""
state_down_relay=""
state_origin_address=""
state_cdn_address=""
state_ech=""
state_ech_config=""
state_vless_enc=""
state_xpadding_obfs=""
state_alpn=""
state_up_alpn=""
state_down_alpn=""
state_fingerprint=""
state_relay_remote=""
state_relay_remote_port=""
state_relay_domain=""
state_relay_no_http=""
state_relay_udp=""
state_xhttp_path_rev=""
state_xhttp_obfs_rev=""
state_vless_enc_rev=""

cfg_inspected="false"
cfg_uuid=""
cfg_vless_flow=""
cfg_private_key=""
cfg_short_id=""
cfg_reality_sni=""
cfg_vless_decryption=""
cfg_xhttp_path=""
cfg_xpadding_obfs_mode=""
cfg_xpadding_header=""
cfg_xsession_header=""
cfg_xseq_header=""

regen_uuid="true"
regen_reality="true"
regen_xhttp_path="true"
regen_xpadding_headers="true"
regen_vless_enc="true"
client_changed="false"
client_changes=()
client_changes_planned="false"

# 预检与结果状态
apt_updated="false"
init_system=""
existing_xray="false"
existing_caddy="none"
existing_haproxy="none"
existing_realm="none"
non_empty_site_dirs=()
preflight_blockers=()
collected_warnings=()
reality_target_check="skipped"
reality_tls_ping_status="skipped"
udp_443_listening="unknown"
relay_tcp_listening="unknown"
relay_udp_listening="unknown"
relay_origin_reachable="skipped"
declare -A https_status=()

# 生成的凭据、链接与转发命令
uuid=""
private_key=""
public_key=""
short_id=""
xhttp_path=""
link_types=()
link_names=()
link_uris=()
relay_cmd_roles=()
relay_cmd_targets=()
relay_cmd_ports=()
relay_cmd_domains=()
relay_cmd_https=()
relay_cmd_udps=()
relay_cmd_strings=()

# 临时文件
installer_tmp=""
config_tmp=""
config_tmp_dir=""
asset_tmp_dir=""
caddy_tmp_dir=""
caddy_unit_tmp=""
haproxy_tmp_dir=""
realm_tmp_dir=""
state_tmp=""

cleanup() {
  [[ -z "${installer_tmp}" ]] || rm -f -- "${installer_tmp}"
  [[ -z "${config_tmp}" ]] || rm -f -- "${config_tmp}"
  [[ -z "${config_tmp_dir}" ]] || rm -rf -- "${config_tmp_dir}"
  [[ -z "${asset_tmp_dir}" ]] || rm -rf -- "${asset_tmp_dir}"
  [[ -z "${caddy_tmp_dir}" ]] || rm -rf -- "${caddy_tmp_dir}"
  [[ -z "${caddy_unit_tmp}" ]] || rm -f -- "${caddy_unit_tmp}"
  [[ -z "${haproxy_tmp_dir}" ]] || rm -rf -- "${haproxy_tmp_dir}"
  [[ -z "${realm_tmp_dir}" ]] || rm -rf -- "${realm_tmp_dir}"
  [[ -z "${state_tmp}" ]] || rm -f -- "${state_tmp}"
}
trap cleanup EXIT

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\n'/\\n}"
  printf '%s' "$s"
}

json_string() {
  printf '"%s"' "$(json_escape "$1")"
}

json_nullable_string() {
  if [[ -n "$1" ]]; then
    json_string "$1"
  else
    printf 'null'
  fi
}

json_bool() {
  if [[ "$1" == "true" ]]; then
    printf 'true'
  else
    printf 'false'
  fi
}

json_string_array() {
  local first="true" item
  printf '['
  for item in "$@"; do
    [[ "$first" == "true" ]] || printf ','
    first="false"
    json_string "$item"
  done
  printf ']'
}

current_action() {
  if [[ "$check_only" == "true" ]]; then
    printf 'check'
  elif [[ "$update_mode" == "true" ]]; then
    printf 'update'
  else
    printf 'install'
  fi
}

info() {
  if [[ "$json_output" == "true" ]]; then
    printf '[信息] %s\n' "$*" >&2
  else
    printf '\033[1;34m[信息]\033[0m %s\n' "$*"
  fi
}

warn() {
  collected_warnings+=("$*")
  if [[ "$json_output" == "true" ]]; then
    printf '[提醒] %s\n' "$*" >&2
  else
    printf '\033[1;33m[提醒]\033[0m %s\n' "$*" >&2
  fi
}

die() {
  local msg="$*"
  if [[ "$json_output" == "true" ]]; then
    printf '[错误] %s\n' "$msg" >&2
    if [[ "$json_emitted" != "true" ]]; then
      json_emitted="true"
      printf '{"action":%s,"ok":false,"error":%s}\n' \
        "$(json_string "$(current_action)")" \
        "$(json_string "$msg")"
    fi
  else
    printf '\033[1;31m[错误]\033[0m %s\n' "$msg" >&2
  fi
  exit 1
}

run_cmd() {
  if [[ "$json_output" == "true" ]]; then
    "$@" >&2
  else
    "$@"
  fi
}

usage() {
  cat <<'EOF'
用法：
  sudo bash install.sh
  sudo bash install.sh --non-interactive --mode reality --domain example.com
                       [--address 203.0.113.10] [--fingerprint chrome] [--force]
  sudo bash install.sh --non-interactive --mode xhttp --up-domain up.example.com --down-domain down.example.com
                       [--up-relay 198.51.100.10] [--down-relay 198.51.100.20] [--origin-address 203.0.113.10]
                       [--cdn up [--cdn-address 104.16.0.1] [--no-ech]] [--vless-enc on|off]
                       [--xpadding-obfs on|off] [--alpn h2|h3] [--up-alpn h2|h3] [--down-alpn h2|h3]
                       [--fingerprint chrome] [--skip-https-check] [--force]
  sudo bash install.sh --non-interactive --mode xhttp --up-domain up.example.com --down-reality www.example.com
                       [--up-relay 198.51.100.10] [--down-relay 198.51.100.20] [--origin-address 203.0.113.10]
                       [--cdn up [--cdn-address 104.16.0.1] [--no-ech]] [--address 203.0.113.10]
                       [--vless-enc on|off] [--xpadding-obfs on|off] [--up-alpn h2|h3] [--fingerprint chrome]
                       [--skip-https-check] [--force]
  sudo bash install.sh --non-interactive --mode xhttp --cdn full --domain cdn.example.com
                       [--up-relay 198.51.100.10] [--origin-address 203.0.113.10]
                       [--cdn-address 104.16.0.1] [--no-ech] [--vless-enc on|off]
                       [--xpadding-obfs on|off] [--alpn h2|h3] [--skip-https-check] [--force]
  sudo bash install.sh --non-interactive --mode hybrid --up-domain up.example.com --down-domain down.example.com
                       [--cdn-address 104.16.0.1] [--alpn h2|h3] [--up-alpn h2|h3] [--down-alpn h2|h3]
                       [--skip-https-check] [--force]
  sudo bash install.sh --non-interactive --mode relay --remote 203.0.113.10 --remote-port 20443
                       [--domain up.example.com] [--udp] [--skip-https-check] [--force-realm]
  sudo bash install.sh --non-interactive --mode relay --remote 203.0.113.10 --remote-port 10443
                       --no-http [--force-realm]
  sudo bash install.sh --update [--upgrade] [--rotate] [--check] [--json] [覆盖参数...]
  sudo bash install.sh --check --non-interactive [--json] --mode <reality|xhttp|hybrid|relay> ...

参数：
  -m, --mode           安装方案：reality（VLESS + REALITY + Vision）、
                       xhttp（VLESS + XHTTP + TLS，Caddy 前置；下行可选 REALITY，可配合多机 realm 转发）、
                       hybrid（VLESS Encryption + Vision + XHTTP：上行 IPv6 直连，
                       下行 IPv4 经 Cloudflare + ECH）或
                       relay（转发机模式：安装 realm 将 443/80 转发至 XHTTP 落地机隔离端口）
  -d, --domain         REALITY 伪装站点域名；xhttp 且 --cdn full 时为经过 Cloudflare 的域名；
                       relay 模式下为该转发机承接的 TLS 域名（用于 DNS 预检与证书就绪验证，
                       与 --no-http 互斥；不要带协议、端口或路径）
  -a, --address        REALITY 或本机直连 xhttp --down-reality 下客户端直连的服务器公网 IP 或域名；
                       默认自动探测（使用 --down-relay 时不可用，自动使用 --down-relay）
      --up-domain      xhttp / hybrid 的上行域名（单机解析到本机，使用 --up-relay 时解析到转发机；
                       hybrid 只配 AAAA）
      --down-domain    xhttp / hybrid 的下行域名（与上行域名不同；单机解析到本机，使用 --down-relay 时
                       解析到转发机；hybrid 只配 A，安装后切换为橙云；与 --down-reality 互斥）
      --down-reality   xhttp 模式下让下行直连走 REALITY，填借用的外部目标域名（不要解析到本机，
                       且不能与 --up-domain 相同）；单机时通过 HAProxy 在 443 按 SNI 分流复用端口，
                       使用 --up-relay 或 --down-relay 时隔离端口免 HAProxy；
                       与 --down-domain / --cdn full / --down-alpn / --fingerprint unsafe 互斥
      --up-relay       xhttp 模式下声明上行由外部转发机（realm）承接，填转发机公网 IP 或域名；
                       落地机将上行 TLS 隔离到端口 20443（防火墙自动仅放行该转发机 IP）
      --down-relay     xhttp 模式下声明下行由外部转发机（realm）承接，填转发机公网 IP 或域名；
                       落地机将下行 TLS 隔离到端口 20444（--down-reality 隔离到端口 10443，
                       且客户端直连地址自动指向该转发机；与 --cdn full 互斥）
      --origin-address xhttp 使用 --up-relay / --down-relay 时，写入“转发机一键命令”的落地机公网
                       IP 或域名（默认自动探测本机公网 IP）
      --remote         relay 模式下目标 XHTTP 落地机的公网 IP 或域名
      --remote-port    relay 模式下目标 XHTTP 落地机的隔离端口（例如上行 TLS 20443、下行 TLS 20444、
                       下行 REALITY 10443）
      --no-http        relay 模式下不转发 TCP 80（用于转发 --down-reality，与 --domain / --udp 互斥）
      --udp            relay 模式下同时转发 UDP 443（用于客户端启用 h3 / HTTP/3，与 --no-http 互斥）
      --cdn            xhttp 模式的 CDN（Cloudflare）方式：
                         none  上行和下行都直连（默认）
                         up    上行域名经过 CDN、下行直连，另输出全程 CDN 应急链接
                         full  只用一个域名，上下行都经过 CDN
      --cdn-address    CDN 链接使用的优选 IP 或优选域名；默认使用经过 CDN 的域名
                       （hybrid 只接受 IPv4 优选 IP 或域名）
      --ech            为 CDN 链接启用 ECH（经过 CDN 时默认启用，隐藏真实域名，需客户端支持）
      --no-ech         为 CDN 链接关闭 ECH（兼容不支持 ECH 的客户端或网络；hybrid 固定启用）
      --ech-config     ECH 配置来源，默认 cloudflare-ech.com+https://dns.alidns.com/dns-query；
                       也可填 base64 的 ECHConfigList。指定时自动启用 ECH
      --vless-enc      xhttp 方案是否启用 VLESS Encryption + Vision（on / off）；
                       经过 CDN 时默认 on，不经过时默认 off。所有链接一起生效，
                       需要较新的 Xray 内核。hybrid 固定启用
      --xpadding-obfs  xhttp 方案是否启用 XHTTP 混淆（on / off，默认 on）；
                       用随机请求头和 tokenish 替换默认的 x_padding=XXXX…，
                       并把 URL 中的 Session ID 和 Seq 移入随机请求头。
                       所有链接一起生效，需要较新的 Xray 内核（2026-07+）。hybrid 固定启用
      --fingerprint    写入导入链接的客户端 TLS 指纹，默认 chrome；可选 chrome、firefox、
                       safari、ios、android、edge、360、qq、random、randomized、
                       randomizednoalpn，以及仅非 REALITY 的 xhttp / hybrid 可用的 unsafe
                       （原生 Go TLS，经过 CDN 时不建议）
      --alpn           xhttp / hybrid 客户端连接的 ALPN（h2 或 h3，默认 h2），同时作用于上行和下行；
                       h3 走 HTTP/3（QUIC / UDP 443），uTLS 指纹对 h3 连接不生效；
                       使用 --down-reality 时仅支持 h2
      --up-alpn        仅设置上行连接的 ALPN（h2 或 h3），覆盖 --alpn
      --down-alpn      仅设置下行连接的 ALPN（h2 或 h3），覆盖 --alpn；
                       --cdn full 或 --down-reality 时不可用
  -f, --force          无交互覆盖已有 Xray 配置、非本脚本生成的 Caddy / HAProxy / realm 配置（不保留备份）
      --force-xray     仅允许无交互覆盖已有 Xray 配置（保留对非托管 Caddy / HAProxy 配置的保护）
      --force-caddy    仅允许无交互覆盖非本脚本生成的 Caddy 配置
      --force-haproxy  仅允许无交互覆盖非本脚本生成的 HAProxy 配置（仅单机 xhttp --down-reality）
      --force-realm    仅允许无交互覆盖非本脚本生成的 realm 配置（仅 relay 模式）
      --non-interactive
                       禁止所有交互提示（适合脚本或 AI agent）；未指定的可选参数采用默认值，
                       缺少必填参数或存在未授权覆盖时直接报错退出
      --check          只读预检模式：仅校验参数、端口占用、已有配置、公网 IPv6 与 DNS 等，
                       不安装软件包，也不修改任何配置或服务状态
      --json           以单个 JSON 对象输出预检或安装结果到 stdout（日志输出到 stderr），
                       自动启用 --non-interactive（适合脚本或 AI agent）
      --skip-https-check
                       跳过安装完成后等待 HTTPS 证书就绪的检查（适用于 xhttp / hybrid / 带 --domain 的 relay）
      --update         同步最新配置模板到已部署节点：读取上次部署状态并默认保留现有凭据，
                       仅同步配置模板（默认不升级程序）。无破坏性变更时旧 vless:// 链接继续有效；
                       若客户端算法版本升级或传入变更参数，仅重建受影响部分并重新输出 vless:// 链接
      --upgrade        仅与 --update 搭配使用：同步配置模板的同时升级 Xray 与路由数据（relay 模式升级 realm）
      --keep-credentials
                       常规重装时从已有 Xray 配置中保留兼容凭据（UUID、REALITY 密钥、VLESS Encryption、
                       XHTTP 路径与混淆头），可用于为旧版部署补建状态文件；不适用于 relay 模式
      --rotate         仅与 --update 搭配使用：强制轮换全部客户端凭据（UUID、密钥、路径与混淆头）并输出新链接
  -h, --help           显示帮助

交互与非交互说明：
  - 在交互终端中且未传 --non-interactive / --json 时，脚本运行交互向导：命令行已显式
    传入的参数直接采用，其余参数按向导询问；随后提供“修改高级选项”入口与配置总览确认。
  - 传入 --non-interactive（或 --json、或在无终端环境下）时，绝不弹出任何交互提示，
    未传的可选参数采用默认值。
  - 与当前方案冲突的参数（如 reality 传入 XHTTP 参数，或 hybrid 传入 --cdn、--no-ech、
    --vless-enc off、--xpadding-obfs off）会直接报错退出，不会静默忽略。
EOF
}

while (($# > 0)); do
  case "$1" in
    -m | --mode)
      (($# >= 2)) || die "$1 缺少参数"
      mode="$(trim "$2")"
      mode="${mode,,}"
      mode_cli="true"
      shift 2
      ;;
    -d | --domain)
      (($# >= 2)) || die "$1 缺少参数"
      reality_domain="$(trim "$2")"
      domain_cli="true"
      shift 2
      ;;
    -a | --address)
      (($# >= 2)) || die "$1 缺少参数"
      server_address="$(trim "$2")"
      address_cli="true"
      shift 2
      ;;
    --up-domain)
      (($# >= 2)) || die "$1 缺少参数"
      up_domain="$(trim "$2")"
      up_domain_cli="true"
      shift 2
      ;;
    --down-domain)
      (($# >= 2)) || die "$1 缺少参数"
      down_domain="$(trim "$2")"
      down_domain_cli="true"
      shift 2
      ;;
    --down-reality)
      (($# >= 2)) || die "$1 缺少参数"
      down_reality="$(trim "$2")"
      down_reality_cli="true"
      shift 2
      ;;
    --up-relay)
      (($# >= 2)) || die "$1 缺少参数"
      up_relay="$(trim "$2")"
      up_relay_cli="true"
      shift 2
      ;;
    --down-relay)
      (($# >= 2)) || die "$1 缺少参数"
      down_relay="$(trim "$2")"
      down_relay_cli="true"
      shift 2
      ;;
    --origin-address)
      (($# >= 2)) || die "$1 缺少参数"
      origin_address="$(trim "$2")"
      origin_address_cli="true"
      shift 2
      ;;
    --remote)
      (($# >= 2)) || die "$1 缺少参数"
      relay_remote="$(trim "$2")"
      relay_remote_cli="true"
      shift 2
      ;;
    --remote-port)
      (($# >= 2)) || die "$1 缺少参数"
      relay_remote_port="$(trim "$2")"
      relay_remote_port_cli="true"
      shift 2
      ;;
    --no-http)
      relay_no_http="true"
      relay_no_http_cli="true"
      shift
      ;;
    --udp)
      relay_udp="true"
      relay_udp_cli="true"
      shift
      ;;
    --cdn)
      (($# >= 2)) || die "$1 缺少参数"
      cdn_mode="$(trim "$2")"
      cdn_mode="${cdn_mode,,}"
      cdn_mode_cli="true"
      shift 2
      ;;
    --cdn-address)
      (($# >= 2)) || die "$1 缺少参数"
      cdn_address="$(trim "$2")"
      cdn_address_cli="true"
      shift 2
      ;;
    --ech)
      ech_on_cli="true"
      ech="true"
      shift
      ;;
    --no-ech)
      ech_off_cli="true"
      ech="false"
      shift
      ;;
    --ech-config)
      (($# >= 2)) || die "$1 缺少参数"
      ech_config_set="true"
      ech_config="$(trim "$2")"
      shift 2
      ;;
    --vless-enc)
      (($# >= 2)) || die "$1 缺少参数"
      vless_enc="$(trim "$2")"
      vless_enc="${vless_enc,,}"
      vless_enc_cli="true"
      shift 2
      ;;
    --xpadding-obfs)
      (($# >= 2)) || die "$1 缺少参数"
      xpadding_obfs="$(trim "$2")"
      xpadding_obfs="${xpadding_obfs,,}"
      xpadding_obfs_cli="true"
      shift 2
      ;;
    --fingerprint)
      (($# >= 2)) || die "$1 缺少参数"
      fingerprint="$(trim "$2")"
      fingerprint="${fingerprint,,}"
      fingerprint_set="true"
      shift 2
      ;;
    --alpn)
      (($# >= 2)) || die "$1 缺少参数"
      alpn="$(trim "$2")"
      alpn="${alpn,,}"
      alpn_cli="true"
      shift 2
      ;;
    --up-alpn)
      (($# >= 2)) || die "$1 缺少参数"
      up_alpn="$(trim "$2")"
      up_alpn="${up_alpn,,}"
      up_alpn_cli="true"
      shift 2
      ;;
    --down-alpn)
      (($# >= 2)) || die "$1 缺少参数"
      down_alpn="$(trim "$2")"
      down_alpn="${down_alpn,,}"
      down_alpn_cli="true"
      shift 2
      ;;
    -f | --force)
      force="true"
      shift
      ;;
    --force-xray)
      force_xray="true"
      shift
      ;;
    --force-caddy)
      force_caddy="true"
      shift
      ;;
    --force-haproxy)
      force_haproxy="true"
      shift
      ;;
    --force-realm)
      force_realm="true"
      shift
      ;;
    --non-interactive)
      non_interactive="true"
      shift
      ;;
    --check)
      check_only="true"
      shift
      ;;
    --json)
      json_output="true"
      non_interactive="true"
      shift
      ;;
    --skip-https-check)
      skip_https_check="true"
      skip_https_check_cli="true"
      shift
      ;;
    --update)
      update_mode="true"
      shift
      ;;
    --upgrade)
      upgrade_binaries="true"
      shift
      ;;
    --keep-credentials)
      keep_credentials="true"
      keep_credentials_cli="true"
      shift
      ;;
    --rotate)
      rotate_credentials="true"
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "未知参数：$1（使用 --help 查看帮助）"
      ;;
  esac
done

normalize_domain() {
  local d
  d="$(trim "$1")"
  d="${d%.}"
  printf '%s' "${d,,}"
}

validate_domain() {
  local domain="$1"
  local label
  local -a labels

  [[ -n "$domain" && ${#domain} -le 253 ]] || return 1
  [[ "$domain" == *.* ]] || return 1
  [[ "$domain" != *..* ]] || return 1
  [[ "$domain" =~ ^[A-Za-z0-9.-]+$ ]] || return 1

  IFS='.' read -r -a labels <<<"$domain"
  for label in "${labels[@]}"; do
    [[ -n "$label" && ${#label} -le 63 ]] || return 1
    [[ "$label" =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$ ]] || return 1
  done
}

validate_address() {
  local address="$1"
  [[ -n "$address" && ${#address} -le 253 ]] || return 1
  case "$address" in
    *'/'* | *'?'* | *'#'* | *'@'* | *'['* | *']'*) return 1 ;;
  esac
  [[ "$address" =~ ^[A-Za-z0-9:.-]+$ ]]
}

validate_port() {
  local p="$1"
  [[ "$p" =~ ^[0-9]+$ ]] && ((p >= 1 && p <= 65535))
}

is_ipv4() {
  local ip="$1" o1 o2 o3 o4
  [[ "$ip" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
  o1="${BASH_REMATCH[1]}"
  o2="${BASH_REMATCH[2]}"
  o3="${BASH_REMATCH[3]}"
  o4="${BASH_REMATCH[4]}"
  ((10#$o1 <= 255 && 10#$o2 <= 255 && 10#$o3 <= 255 && 10#$o4 <= 255))
}

is_ipv6() {
  local ip="$1"
  [[ "$ip" == *:* && "$ip" =~ ^[0-9A-Fa-f:]+$ ]]
}

is_ip() {
  is_ipv4 "$1" || is_ipv6 "$1"
}

format_host_port() {
  local host="$1" port="$2"
  if [[ "$host" == *:* ]]; then
    printf '[%s]:%s' "$host" "$port"
  else
    printf '%s:%s' "$host" "$port"
  fi
}

# 固定的 base64 ECHConfigList，或“域名+DoH 地址”/DNS 服务器地址形式。
validate_ech_config() {
  local cfg="${1:-$ech_config}"
  local pattern='^[A-Za-z0-9+/=:._~%?&-]+$'
  [[ -n "$cfg" && ${#cfg} -le 2048 && "$cfg" =~ $pattern ]]
}

uses_down_reality() {
  [[ "$mode" == "xhttp" && -n "$down_reality" ]]
}

uses_up_relay() {
  [[ "$mode" == "xhttp" && -n "$up_relay" ]]
}

uses_down_relay() {
  [[ "$mode" == "xhttp" && -n "$down_relay" ]]
}

uses_any_relay() {
  uses_up_relay || uses_down_relay
}

# 仅单机同时运行上行 TLS 与下行 REALITY 时，才需要 HAProxy 在 TCP 443 按 SNI 分流；
# 只要任一侧交给远端转发机（端口已隔离），落地机免装 HAProxy。
uses_haproxy() {
  uses_down_reality && ! uses_up_relay && ! uses_down_relay
}

uses_reality() {
  [[ "$mode" == "reality" ]] || uses_down_reality
}

up_origin_port() {
  if uses_up_relay; then
    printf '%s' "$UP_ORIGIN_PORT"
  elif uses_haproxy; then
    printf '%s' "$CADDY_LOCAL_HTTPS_PORT"
  else
    printf '%s' "$PORT"
  fi
}

down_origin_port() {
  if [[ "$cdn_mode" == "full" ]]; then
    return 0
  elif uses_down_reality; then
    if uses_down_relay || uses_haproxy; then
      printf '%s' "$REALITY_LOCAL_PORT"
    else
      printf '%s' "$PORT"
    fi
  elif uses_down_relay; then
    printf '%s' "$DOWN_ORIGIN_PORT"
  else
    printf '%s' "$PORT"
  fi
}

# 落地机 Caddy 是否直接监听公网 443（至少有一侧本机 TLS 且未由 HAProxy 代理 443）。
origin_uses_local_443_caddy() {
  [[ "$mode" == "xhttp" || "$mode" == "hybrid" ]] || return 1
  ! uses_haproxy || return 1
  if ! uses_up_relay; then
    return 0
  fi
  if [[ "$cdn_mode" != "full" ]] && ! uses_down_reality && ! uses_down_relay; then
    return 0
  fi
  return 1
}

# 方案 2（上行远端转发 + 下行本机 REALITY）：Xray 直接监听公网 443，免 HAProxy。
origin_uses_local_443_reality() {
  uses_down_reality && uses_up_relay && ! uses_down_relay
}

domain_is_relayed() {
  local d="$1"
  if [[ "$d" == "$up_domain" ]] && uses_up_relay; then
    return 0
  fi
  if [[ -n "$down_domain" && "$d" == "$down_domain" ]] && uses_down_relay; then
    return 0
  fi
  return 1
}

domain_origin_port() {
  local d="$1"
  if [[ "$d" == "$up_domain" ]]; then
    up_origin_port
  else
    down_origin_port
  fi
}

domain_alpn() {
  local d="$1"
  if [[ "$d" == "$up_domain" ]]; then
    printf '%s' "$up_alpn"
  else
    printf '%s' "$down_alpn"
  fi
}

domain_relay_addr() {
  local d="$1"
  if [[ "$d" == "$up_domain" ]] && uses_up_relay; then
    printf '%s' "$up_relay"
  elif [[ -n "$down_domain" && "$d" == "$down_domain" ]] && uses_down_relay; then
    printf '%s' "$down_relay"
  fi
}

reality_target_domain() {
  if [[ "$mode" == "reality" ]]; then
    printf '%s' "$reality_domain"
  else
    printf '%s' "$down_reality"
  fi
}

validate_fingerprint_value() {
  local fp="$1"
  [[ " ${FINGERPRINTS} " == *" ${fp} "* ]] || return 1
  if uses_reality && [[ "$fp" == "unsafe" ]]; then
    return 2
  fi
  return 0
}

validate_fingerprint() {
  local rc=0
  validate_fingerprint_value "$fingerprint" || rc=$?
  if ((rc == 1)); then
    die "不支持的指纹：${fingerprint}（可选：${FINGERPRINTS}）"
  elif ((rc == 2)); then
    die "REALITY 依赖 uTLS，不能使用 unsafe 指纹。"
  fi
}

validate_alpn_value() {
  local flag="$1" val="$2"

  case "$val" in
    "" | h2 | h3) ;;
    *) die "${flag} 只接受 h2 或 h3：${val}" ;;
  esac
}

has_tty() {
  [[ "$non_interactive" != "true" ]] || return 1
  { : </dev/tty && : >/dev/tty; } 2>/dev/null
}

is_interactive() {
  has_tty
}

require_tty_or_die() {
  local hint="$1"
  if [[ "$non_interactive" == "true" ]]; then
    die "非交互模式：${hint}"
  fi
  has_tty || die "无法读取交互输入；${hint}"
}

prompt_read() {
  local __var="$1" __prompt="$2" __input=""
  printf '%s' "$__prompt" >/dev/tty
  IFS= read -r __input </dev/tty || die "读取交互输入失败。"
  __input="$(trim "$__input")"
  printf -v "$__var" '%s' "$__input"
}

can_overwrite_xray() {
  [[ "$force" == "true" || "$force_xray" == "true" ]]
}

can_overwrite_caddy() {
  [[ "$force" == "true" || "$force_caddy" == "true" ]]
}

can_overwrite_haproxy() {
  [[ "$force" == "true" || "$force_haproxy" == "true" ]]
}

can_overwrite_realm() {
  [[ "$force" == "true" || "$force_realm" == "true" ]]
}

urlencode() {
  local LC_ALL=C
  local str="$1" out="" c i

  for ((i = 0; i < ${#str}; i++)); do
    c="${str:i:1}"
    case "$c" in
      [A-Za-z0-9.~_-]) out+="$c" ;;
      *)
        printf -v c '%%%02X' "'$c"
        out+="$c"
        ;;
    esac
  done
  printf '%s' "$out"
}

detect_init_system() {
  local pid_one=""

  pid_one="$(ps -p 1 -o comm= 2>/dev/null | tr -d '[:space:]' || true)"
  if command -v systemctl >/dev/null 2>&1 &&
    { [[ "$pid_one" == "systemd" ]] || [[ -d /run/systemd/system ]]; }; then
    init_system="systemd"
  elif command -v rc-service >/dev/null 2>&1 &&
    command -v rc-update >/dev/null 2>&1; then
    [[ -f /etc/alpine-release ]] ||
      die "检测到 OpenRC，但当前自动安装仅支持 Alpine Linux。"
    init_system="openrc"
  else
    die "未检测到受支持的服务管理器；目前支持 systemd 和 OpenRC。"
  fi
  info "检测到服务管理器：${init_system}"
}

state_file_path() {
  if [[ "$mode" == "relay" ]]; then
    printf '%s' "$STATE_FILE_REALM"
  else
    printf '%s' "$STATE_FILE_XRAY"
  fi
}

has_any_state_file() {
  [[ -s "$STATE_FILE_XRAY" || -s "$STATE_FILE_REALM" ]]
}

detect_existing_state_file() {
  local has_xray="false" has_realm="false"

  [[ ! -s "$STATE_FILE_XRAY" ]] || has_xray="true"
  [[ ! -s "$STATE_FILE_REALM" ]] || has_realm="true"

  if [[ "$mode_cli" == "true" ]]; then
    if [[ "$mode" == "relay" ]]; then
      [[ "$has_realm" == "true" ]] || die "未找到 relay 部署状态文件（${STATE_FILE_REALM}）；请先用常规命令重跑一次 relay 安装以生成状态文件。"
      printf '%s' "$STATE_FILE_REALM"
      return 0
    fi
    [[ "$has_xray" == "true" ]] || die "未找到部署状态文件（${STATE_FILE_XRAY}）；若是旧版脚本安装的节点，请先带原安装参数加 --keep-credentials 运行一次以保留现有凭据并生成状态文件。"
    printf '%s' "$STATE_FILE_XRAY"
    return 0
  fi

  if [[ "$has_xray" == "true" && "$has_realm" != "true" ]]; then
    printf '%s' "$STATE_FILE_XRAY"
    return 0
  fi
  if [[ "$has_realm" == "true" && "$has_xray" != "true" ]]; then
    printf '%s' "$STATE_FILE_REALM"
    return 0
  fi
  if [[ "$has_xray" == "true" && "$has_realm" == "true" ]]; then
    if [[ -s "$CONFIG_FILE" && ! -s "$REALM_FILE" ]]; then
      printf '%s' "$STATE_FILE_XRAY"
      return 0
    fi
    if [[ -s "$REALM_FILE" && ! -s "$CONFIG_FILE" ]]; then
      printf '%s' "$STATE_FILE_REALM"
      return 0
    fi
    die "同时检测到 Xray 与 realm 的部署状态文件，请使用 --mode 指定要更新的方案。"
  fi

  die "未找到部署状态文件（${STATE_FILE_XRAY} 或 ${STATE_FILE_REALM}）；若是旧版脚本安装的节点，请先带原安装参数加 --keep-credentials 运行一次以保留现有凭据并生成状态文件。"
}

read_install_state() {
  local path="$1" line key val

  state_file_loaded="$path"
  state_format=""
  state_mode=""
  state_reality_domain=""
  state_server_address=""
  state_cdn_mode=""
  state_up_domain=""
  state_down_domain=""
  state_down_reality=""
  state_up_relay=""
  state_down_relay=""
  state_origin_address=""
  state_cdn_address=""
  state_ech=""
  state_ech_config=""
  state_vless_enc=""
  state_xpadding_obfs=""
  state_alpn=""
  state_up_alpn=""
  state_down_alpn=""
  state_fingerprint=""
  state_relay_remote=""
  state_relay_remote_port=""
  state_relay_domain=""
  state_relay_no_http=""
  state_relay_udp=""
  state_xhttp_path_rev=""
  state_xhttp_obfs_rev=""
  state_vless_enc_rev=""

  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -n "$line" && "$line" != \#* ]] || continue
    [[ "$line" == *=* ]] || continue
    key="${line%%=*}"
    val="${line#*=}"
    case "$key" in
      state_format) state_format="$val" ;;
      mode) state_mode="$val" ;;
      reality_domain) state_reality_domain="$val" ;;
      server_address) state_server_address="$val" ;;
      cdn_mode) state_cdn_mode="$val" ;;
      up_domain) state_up_domain="$val" ;;
      down_domain) state_down_domain="$val" ;;
      down_reality) state_down_reality="$val" ;;
      up_relay) state_up_relay="$val" ;;
      down_relay) state_down_relay="$val" ;;
      origin_address) state_origin_address="$val" ;;
      cdn_address) state_cdn_address="$val" ;;
      ech) state_ech="$val" ;;
      ech_config) state_ech_config="$val" ;;
      vless_enc) state_vless_enc="$val" ;;
      xpadding_obfs) state_xpadding_obfs="$val" ;;
      alpn) state_alpn="$val" ;;
      up_alpn) state_up_alpn="$val" ;;
      down_alpn) state_down_alpn="$val" ;;
      fingerprint) state_fingerprint="$val" ;;
      relay_remote) state_relay_remote="$val" ;;
      relay_remote_port) state_relay_remote_port="$val" ;;
      relay_domain) state_relay_domain="$val" ;;
      relay_no_http) state_relay_no_http="$val" ;;
      relay_udp) state_relay_udp="$val" ;;
      xhttp_path_rev) state_xhttp_path_rev="$val" ;;
      xhttp_obfs_rev) state_xhttp_obfs_rev="$val" ;;
      vless_enc_rev) state_vless_enc_rev="$val" ;;
    esac
  done <"$path"

  case "$state_mode" in
    reality | xhttp | hybrid | relay) ;;
    *) die "部署状态文件损坏或缺少有效 mode：${path}" ;;
  esac
}

write_install_state() {
  local target target_dir
  target="$(state_file_path)"
  target_dir="$(dirname "$target")"

  install -d -m 0755 "$target_dir"
  state_tmp="$(mktemp /tmp/vless-state.XXXXXX)"
  {
    printf '# Managed by vless-reality install.sh (non-secret deployment state)\n'
    printf 'state_format=1\n'
    printf 'mode=%s\n' "$mode"
    if [[ "$mode" == "relay" ]]; then
      printf 'relay_remote=%s\n' "$relay_remote"
      printf 'relay_remote_port=%s\n' "$relay_remote_port"
      printf 'relay_domain=%s\n' "$relay_domain"
      printf 'relay_no_http=%s\n' "$relay_no_http"
      printf 'relay_udp=%s\n' "$relay_udp"
    elif [[ "$mode" == "reality" ]]; then
      printf 'reality_domain=%s\n' "$reality_domain"
      printf 'server_address=%s\n' "$server_address"
      printf 'fingerprint=%s\n' "$fingerprint"
    else
      printf 'cdn_mode=%s\n' "$cdn_mode"
      printf 'up_domain=%s\n' "$up_domain"
      printf 'down_domain=%s\n' "$down_domain"
      printf 'down_reality=%s\n' "$down_reality"
      printf 'up_relay=%s\n' "$up_relay"
      printf 'down_relay=%s\n' "$down_relay"
      printf 'origin_address=%s\n' "$origin_address"
      printf 'server_address=%s\n' "$(uses_down_reality && printf '%s' "$server_address" || true)"
      printf 'cdn_address=%s\n' "$cdn_address"
      printf 'ech=%s\n' "${ech:-false}"
      printf 'ech_config=%s\n' "$ech_config"
      printf 'vless_enc=%s\n' "$vless_enc"
      printf 'xpadding_obfs=%s\n' "$xpadding_obfs"
      printf 'up_alpn=%s\n' "$up_alpn"
      printf 'down_alpn=%s\n' "$down_alpn"
      printf 'fingerprint=%s\n' "$fingerprint"
      printf 'xhttp_path_rev=%s\n' "$XHTTP_PATH_REV"
      printf 'xhttp_obfs_rev=%s\n' "$XHTTP_OBFS_REV"
      printf 'vless_enc_rev=%s\n' "$VLESS_ENC_REV"
    fi
  } >"$state_tmp"
  install -m 0600 "$state_tmp" "$target"
}

validate_update_flags() {
  if [[ "$ech_on_cli" == "true" && "$ech_off_cli" == "true" ]]; then
    die "--ech 与 --no-ech 不能同时使用。"
  fi
  if [[ "$ech_off_cli" == "true" && "$ech_config_set" == "true" ]]; then
    die "--no-ech 与 --ech-config 不能同时使用。"
  fi
  if [[ "$upgrade_binaries" == "true" && "$update_mode" != "true" ]]; then
    die "--upgrade 仅在与 --update 一起使用时有效。"
  fi
  if [[ "$rotate_credentials" == "true" && "$update_mode" != "true" ]]; then
    die "--rotate 仅在与 --update 一起使用时有效（全新安装默认会生成新凭据）。"
  fi
  if [[ "$keep_credentials_cli" == "true" && "$rotate_credentials" == "true" ]]; then
    die "--keep-credentials 与 --rotate 不能同时使用。"
  fi
  if [[ "$update_mode" == "true" && "$rotate_credentials" != "true" ]]; then
    keep_credentials="true"
  fi
}

validate_mode_cli_flags() {
  # 严格校验与当前方案冲突的显式 CLI 参数，绝不静默忽略。
  if [[ "$mode" == "reality" ]]; then
    local -a bad_flags=()
    [[ "$up_domain_cli" != "true" ]] || bad_flags+=(--up-domain)
    [[ "$down_domain_cli" != "true" ]] || bad_flags+=(--down-domain)
    [[ "$down_reality_cli" != "true" ]] || bad_flags+=(--down-reality)
    [[ "$up_relay_cli" != "true" ]] || bad_flags+=(--up-relay)
    [[ "$down_relay_cli" != "true" ]] || bad_flags+=(--down-relay)
    [[ "$origin_address_cli" != "true" ]] || bad_flags+=(--origin-address)
    [[ "$relay_remote_cli" != "true" ]] || bad_flags+=(--remote)
    [[ "$relay_remote_port_cli" != "true" ]] || bad_flags+=(--remote-port)
    [[ "$relay_no_http_cli" != "true" ]] || bad_flags+=(--no-http)
    [[ "$relay_udp_cli" != "true" ]] || bad_flags+=(--udp)
    [[ "$cdn_mode_cli" != "true" ]] || bad_flags+=(--cdn)
    [[ "$cdn_address_cli" != "true" ]] || bad_flags+=(--cdn-address)
    [[ "$ech_on_cli" != "true" ]] || bad_flags+=(--ech)
    [[ "$ech_off_cli" != "true" ]] || bad_flags+=(--no-ech)
    [[ "$ech_config_set" != "true" ]] || bad_flags+=(--ech-config)
    [[ "$vless_enc_cli" != "true" ]] || bad_flags+=(--vless-enc)
    [[ "$xpadding_obfs_cli" != "true" ]] || bad_flags+=(--xpadding-obfs)
    [[ "$alpn_cli" != "true" ]] || bad_flags+=(--alpn)
    [[ "$up_alpn_cli" != "true" ]] || bad_flags+=(--up-alpn)
    [[ "$down_alpn_cli" != "true" ]] || bad_flags+=(--down-alpn)
    [[ "$skip_https_check_cli" != "true" ]] || bad_flags+=(--skip-https-check)
    if ((${#bad_flags[@]} > 0)); then
      die "reality 方案不接受以下参数：${bad_flags[*]}"
    fi
  elif [[ "$mode" == "relay" ]]; then
    local -a bad_flags=()
    [[ "$address_cli" != "true" ]] || bad_flags+=(--address)
    [[ "$up_domain_cli" != "true" ]] || bad_flags+=(--up-domain)
    [[ "$down_domain_cli" != "true" ]] || bad_flags+=(--down-domain)
    [[ "$down_reality_cli" != "true" ]] || bad_flags+=(--down-reality)
    [[ "$up_relay_cli" != "true" ]] || bad_flags+=(--up-relay)
    [[ "$down_relay_cli" != "true" ]] || bad_flags+=(--down-relay)
    [[ "$origin_address_cli" != "true" ]] || bad_flags+=(--origin-address)
    [[ "$cdn_mode_cli" != "true" ]] || bad_flags+=(--cdn)
    [[ "$cdn_address_cli" != "true" ]] || bad_flags+=(--cdn-address)
    [[ "$ech_on_cli" != "true" ]] || bad_flags+=(--ech)
    [[ "$ech_off_cli" != "true" ]] || bad_flags+=(--no-ech)
    [[ "$ech_config_set" != "true" ]] || bad_flags+=(--ech-config)
    [[ "$vless_enc_cli" != "true" ]] || bad_flags+=(--vless-enc)
    [[ "$xpadding_obfs_cli" != "true" ]] || bad_flags+=(--xpadding-obfs)
    [[ "$fingerprint_set" != "true" ]] || bad_flags+=(--fingerprint)
    [[ "$alpn_cli" != "true" ]] || bad_flags+=(--alpn)
    [[ "$up_alpn_cli" != "true" ]] || bad_flags+=(--up-alpn)
    [[ "$down_alpn_cli" != "true" ]] || bad_flags+=(--down-alpn)
    [[ "$keep_credentials_cli" != "true" ]] || bad_flags+=(--keep-credentials)
    [[ "$rotate_credentials" != "true" ]] || bad_flags+=(--rotate)
    if ((${#bad_flags[@]} > 0)); then
      die "relay 方案不接受以下参数：${bad_flags[*]}"
    fi
    if [[ "$relay_no_http" == "true" && "$domain_cli" == "true" ]]; then
      die "relay 模式下 --no-http 与 --domain 不能同时使用（转发 REALITY 不需要域名与 80 端口）。"
    fi
    if [[ "$relay_no_http" == "true" && "$relay_udp" == "true" ]]; then
      die "relay 模式下 --no-http 与 --udp 不能同时使用（转发 REALITY 仅使用 TCP）。"
    fi
  elif [[ "$mode" == "hybrid" ]]; then
    local -a bad_flags=()
    [[ "$domain_cli" != "true" ]] || bad_flags+=(--domain)
    [[ "$address_cli" != "true" ]] || bad_flags+=(--address)
    [[ "$down_reality_cli" != "true" ]] || bad_flags+=(--down-reality)
    [[ "$up_relay_cli" != "true" ]] || bad_flags+=(--up-relay)
    [[ "$down_relay_cli" != "true" ]] || bad_flags+=(--down-relay)
    [[ "$origin_address_cli" != "true" ]] || bad_flags+=(--origin-address)
    [[ "$relay_remote_cli" != "true" ]] || bad_flags+=(--remote)
    [[ "$relay_remote_port_cli" != "true" ]] || bad_flags+=(--remote-port)
    [[ "$relay_no_http_cli" != "true" ]] || bad_flags+=(--no-http)
    [[ "$relay_udp_cli" != "true" ]] || bad_flags+=(--udp)
    [[ "$cdn_mode_cli" != "true" ]] || bad_flags+=(--cdn)
    [[ "$ech_off_cli" != "true" ]] || bad_flags+=(--no-ech)
    if [[ "$vless_enc_cli" == "true" ]]; then
      case "$vless_enc" in
        on) ;;
        off) bad_flags+=("--vless-enc off") ;;
        *) die "--vless-enc 只接受 on 或 off：${vless_enc}" ;;
      esac
    fi
    if [[ "$xpadding_obfs_cli" == "true" ]]; then
      case "$xpadding_obfs" in
        on) ;;
        off) bad_flags+=("--xpadding-obfs off") ;;
        *) die "--xpadding-obfs 只接受 on 或 off：${xpadding_obfs}" ;;
      esac
    fi
    if ((${#bad_flags[@]} > 0)); then
      die "hybrid 方案固定为下行经 Cloudflare + ECH，并固定启用 VLESS Encryption + Vision 与 XHTTP 混淆，不接受：${bad_flags[*]}"
    fi
    cdn_mode="down"
    ech="true"
    vless_enc="on"
    xpadding_obfs="on"
  else
    local -a bad_flags=()
    [[ "$relay_remote_cli" != "true" ]] || bad_flags+=(--remote)
    [[ "$relay_remote_port_cli" != "true" ]] || bad_flags+=(--remote-port)
    [[ "$relay_no_http_cli" != "true" ]] || bad_flags+=(--no-http)
    [[ "$relay_udp_cli" != "true" ]] || bad_flags+=(--udp)
    if ((${#bad_flags[@]} > 0)); then
      die "xhttp 方案不接受 relay 专用参数：${bad_flags[*]}"
    fi
    if [[ "$down_domain_cli" == "true" && "$down_reality_cli" == "true" ]]; then
      die "--down-domain 与 --down-reality 不能同时使用。"
    fi
    if [[ "$address_cli" == "true" && "$down_domain_cli" == "true" ]]; then
      die "xhttp 方案仅在使用本机 --down-reality 时接受 --address。"
    fi
    if [[ "$address_cli" == "true" && "$down_relay_cli" == "true" ]]; then
      die "--down-reality 与 --down-relay 同时使用时，客户端直连地址自动使用 --down-relay，不需要 --address。"
    fi
    [[ "$ech_config_set" != "true" ]] || ech="true"
  fi
}

load_and_merge_update_state() {
  local sf

  sf="$(detect_existing_state_file)"
  read_install_state "$sf"

  if [[ "$mode_cli" == "true" && "$mode" != "$state_mode" ]]; then
    die "无法在 --update 中切换方案（当前节点为 ${state_mode}，传入了 ${mode}）；切换方案请直接重新运行安装脚本（可加 --keep-credentials 保留兼容凭据）。"
  fi
  mode="$state_mode"
  validate_mode_cli_flags
  info "更新模式：读取状态文件 ${sf}（方案：${mode}）"

  if [[ "$mode" == "relay" ]]; then
    [[ "$relay_remote_cli" == "true" ]] || relay_remote="$state_relay_remote"
    [[ "$relay_remote_port_cli" == "true" ]] || relay_remote_port="$state_relay_remote_port"
    if [[ "$relay_no_http_cli" == "true" && "$relay_no_http" == "true" ]]; then
      relay_domain=""
      relay_udp="false"
    elif [[ "$domain_cli" == "true" ]]; then
      relay_domain="$(normalize_domain "$reality_domain")"
      reality_domain=""
      relay_no_http="false"
      [[ "$relay_udp_cli" == "true" ]] || relay_udp="${state_relay_udp:-false}"
    elif [[ "$relay_udp_cli" == "true" ]]; then
      relay_no_http="false"
      relay_domain="$state_relay_domain"
    else
      relay_no_http="${state_relay_no_http:-false}"
      relay_udp="${state_relay_udp:-false}"
      relay_domain="$state_relay_domain"
    fi
    [[ -n "$relay_remote" ]] || die "状态文件缺少 remote 配置：${sf}"
    [[ -n "$relay_remote_port" ]] || die "状态文件缺少 remote_port 配置：${sf}"
    return 0
  fi

  [[ -s "$CONFIG_FILE" ]] || die "未找到现有 Xray 配置文件（${CONFIG_FILE}），无法执行 --update。"

  if [[ "$mode" == "reality" ]]; then
    if [[ "$domain_cli" == "true" ]]; then
      reality_domain="$(normalize_domain "$reality_domain")"
    else
      reality_domain="$(normalize_domain "$state_reality_domain")"
    fi
    validate_domain "$reality_domain" || die "REALITY 域名格式不正确：${reality_domain}"
    [[ "$address_cli" == "true" ]] || server_address="$state_server_address"
    [[ "$fingerprint_set" == "true" ]] || fingerprint="${state_fingerprint:-chrome}"
    validate_fingerprint
    return 0
  fi

  # xhttp / hybrid
  if [[ "$mode" == "hybrid" ]]; then
    cdn_mode="down"
    ech="true"
    vless_enc="on"
    xpadding_obfs="on"
  else
    [[ "$cdn_mode_cli" == "true" ]] || cdn_mode="${state_cdn_mode:-none}"
    case "$cdn_mode" in
      none | up | full) ;;
      *) die "--cdn 只接受 none、up 或 full：${cdn_mode}" ;;
    esac
  fi

  if [[ "$cdn_mode" == "full" ]]; then
    local -a bad_full=()
    [[ "$down_domain_cli" != "true" ]] || bad_full+=(--down-domain)
    [[ "$down_reality_cli" != "true" ]] || bad_full+=(--down-reality)
    [[ "$down_relay_cli" != "true" ]] || bad_full+=(--down-relay)
    [[ "$down_alpn_cli" != "true" ]] || bad_full+=(--down-alpn)
    [[ "$address_cli" != "true" ]] || bad_full+=(--address)
    if ((${#bad_full[@]} > 0)); then
      die "--cdn full 不接受：${bad_full[*]}"
    fi
    if [[ "$domain_cli" == "true" && "$up_domain_cli" == "true" ]]; then
      local norm_d norm_u
      norm_d="$(normalize_domain "$reality_domain")"
      norm_u="$(normalize_domain "$up_domain")"
      [[ "$norm_d" == "$norm_u" ]] || die "全程 CDN 只使用一个域名，--domain 与 --up-domain 不能不同。"
    fi
    if [[ "$up_domain_cli" == "true" ]]; then
      up_domain="$(normalize_domain "$up_domain")"
    elif [[ "$domain_cli" == "true" ]]; then
      up_domain="$(normalize_domain "$reality_domain")"
    else
      up_domain="$(normalize_domain "$state_up_domain")"
    fi
    reality_domain=""
    down_domain=""
    down_reality=""
    down_relay=""
    server_address=""
    validate_domain "$up_domain" || die "域名格式不正确：${up_domain}"
    site_domains=("$up_domain")
  else
    [[ "$domain_cli" != "true" ]] || die "xhttp（--cdn ${cdn_mode}）请使用 --up-domain / --down-domain，不要传 --domain。"
    if [[ "$up_domain_cli" == "true" ]]; then
      up_domain="$(normalize_domain "$up_domain")"
    else
      up_domain="$(normalize_domain "$state_up_domain")"
    fi
    validate_domain "$up_domain" || die "上行域名格式不正确：${up_domain}"

    if [[ "$mode" == "hybrid" ]]; then
      if [[ "$down_domain_cli" == "true" ]]; then
        down_domain="$(normalize_domain "$down_domain")"
      else
        down_domain="$(normalize_domain "$state_down_domain")"
      fi
      validate_domain "$down_domain" || die "下行域名格式不正确：${down_domain}"
      [[ "$down_domain" != "$up_domain" ]] || die "上行域名与下行域名不能相同：${up_domain}"
      down_reality=""
      site_domains=("$up_domain" "$down_domain")
    elif [[ "$down_reality_cli" == "true" ]]; then
      down_reality="$(normalize_domain "$down_reality")"
      validate_domain "$down_reality" || die "下行 REALITY 目标域名格式不正确：${down_reality}"
      [[ "$down_reality" != "$up_domain" ]] || die "下行 REALITY 目标域名不能与上行域名相同：${up_domain}"
      down_domain=""
      site_domains=("$up_domain")
    elif [[ "$down_domain_cli" == "true" ]]; then
      down_domain="$(normalize_domain "$down_domain")"
      validate_domain "$down_domain" || die "下行域名格式不正确：${down_domain}"
      [[ "$down_domain" != "$up_domain" ]] || die "上行域名与下行域名不能相同：${up_domain}"
      down_reality=""
      server_address=""
      site_domains=("$up_domain" "$down_domain")
    elif [[ -n "$state_down_reality" ]]; then
      down_reality="$(normalize_domain "$state_down_reality")"
      validate_domain "$down_reality" || die "状态文件中的下行 REALITY 目标域名格式不正确：${down_reality}"
      [[ "$down_reality" != "$up_domain" ]] || die "下行 REALITY 目标域名不能与上行域名相同：${up_domain}"
      down_domain=""
      site_domains=("$up_domain")
    elif [[ -n "$state_down_domain" ]]; then
      down_domain="$(normalize_domain "$state_down_domain")"
      validate_domain "$down_domain" || die "状态文件中的下行域名格式不正确：${down_domain}"
      [[ "$down_domain" != "$up_domain" ]] || die "上行域名与下行域名不能相同：${up_domain}"
      down_reality=""
      site_domains=("$up_domain" "$down_domain")
    else
      die "切换到 --cdn ${cdn_mode} 时，请同时指定 --down-domain 或 --down-reality。"
    fi
  fi

  if [[ "$mode" == "xhttp" ]]; then
    [[ "$up_relay_cli" == "true" ]] || up_relay="$state_up_relay"
    if [[ "$cdn_mode" != "full" ]]; then
      [[ "$down_relay_cli" == "true" ]] || down_relay="$state_down_relay"
    fi
    [[ "$origin_address_cli" == "true" ]] || origin_address="$state_origin_address"
    if [[ -n "$up_relay" ]]; then
      up_relay="${up_relay%.}"
      validate_address "$up_relay" || die "--up-relay 地址格式不正确：${up_relay}"
    fi
    if [[ -n "$down_relay" ]]; then
      down_relay="${down_relay%.}"
      validate_address "$down_relay" || die "--down-relay 地址格式不正确：${down_relay}"
    fi
    if uses_down_reality; then
      if [[ "$address_cli" != "true" ]] && ! uses_down_relay; then
        server_address="$state_server_address"
      fi
    else
      [[ "$address_cli" != "true" ]] || die "xhttp 方案仅在使用本机 --down-reality 时接受 --address。"
      server_address=""
    fi

    if [[ "$cdn_mode" == "none" ]]; then
      [[ "$cdn_address_cli" != "true" ]] || die "--cdn none 时不接受 --cdn-address。"
      [[ "$ech_on_cli" != "true" && "$ech_off_cli" != "true" && "$ech_config_set" != "true" ]] || die "--cdn none 时不接受 ECH 参数。"
      cdn_address=""
      ech="false"
      ech_config="$DEFAULT_ECH_CONFIG"
    else
      [[ "$cdn_address_cli" == "true" ]] || cdn_address="$state_cdn_address"
      cdn_address="${cdn_address%.}"
      [[ -z "$cdn_address" ]] || validate_address "$cdn_address" || die "优选地址格式不正确：${cdn_address}"
      if [[ "$ech_on_cli" != "true" && "$ech_off_cli" != "true" && "$ech_config_set" != "true" ]]; then
        if [[ "$state_cdn_mode" == "none" ]]; then
          ech="true"
        else
          ech="${state_ech:-true}"
        fi
      fi
      [[ "$ech_config_set" == "true" ]] || ech_config="${state_ech_config:-$DEFAULT_ECH_CONFIG}"
    fi

    [[ "$vless_enc_cli" == "true" ]] || vless_enc="${state_vless_enc:-off}"
    [[ "$xpadding_obfs_cli" == "true" ]] || xpadding_obfs="${state_xpadding_obfs:-on}"
    prompt_vless_enc
    configure_xpadding_obfs
  else
    [[ "$cdn_address_cli" == "true" ]] || cdn_address="$state_cdn_address"
    cdn_address="${cdn_address%.}"
    if [[ -n "$cdn_address" ]]; then
      validate_address "$cdn_address" || die "优选地址格式不正确：${cdn_address}"
      [[ "$cdn_address" != *:* ]] || die "hybrid 方案的下行固定经 IPv4 连接 Cloudflare，--cdn-address 不能是 IPv6 地址。"
    fi
    [[ "$ech_config_set" == "true" ]] || ech_config="${state_ech_config:-$DEFAULT_ECH_CONFIG}"
  fi

  [[ "$fingerprint_set" == "true" ]] || fingerprint="${state_fingerprint:-chrome}"
  validate_fingerprint

  # ALPN 合并：命令行显式参数优先，否则沿用上次状态（切换到 HAProxy/REALITY 时自动收敛到合法值）。
  if [[ "$alpn_cli" != "true" ]]; then
    if [[ "$up_alpn_cli" != "true" ]]; then
      up_alpn="$state_up_alpn"
      if uses_down_reality && uses_haproxy; then
        up_alpn="h2"
      fi
    fi
    if [[ "$down_alpn_cli" != "true" ]]; then
      if [[ "$cdn_mode" == "full" ]]; then
        down_alpn=""
      elif uses_down_reality; then
        down_alpn="h2"
      else
        down_alpn="$state_down_alpn"
      fi
    fi
  fi
  configure_alpn
}

select_mode() {
  local choice="" has_state="false"

  validate_update_flags
  if [[ "$update_mode" == "true" ]]; then
    load_and_merge_update_state
    return 0
  fi

  if [[ -n "$mode" ]]; then
    case "$mode" in
      reality | xhttp | hybrid | relay) ;;
      *) die "未知安装方案：${mode}（可选 reality、xhttp、hybrid 或 relay）" ;;
    esac
  elif [[ "$relay_remote_cli" == "true" || "$relay_remote_port_cli" == "true" || "$relay_no_http_cli" == "true" || "$relay_udp_cli" == "true" ]]; then
    mode="relay"
  elif [[ "$cdn_mode_cli" == "true" || "$up_domain_cli" == "true" || "$down_domain_cli" == "true" || "$down_reality_cli" == "true" || "$up_relay_cli" == "true" || "$down_relay_cli" == "true" || "$origin_address_cli" == "true" ]]; then
    mode="xhttp"
  elif [[ "$domain_cli" == "true" ]]; then
    mode="reality"
  else
    require_tty_or_die "请使用 --mode 指定安装方案。"
    ! has_any_state_file || has_state="true"
    cat >/dev/tty <<'EOF'

请选择安装方案：
  1. VLESS + REALITY + Vision（Xray 直接监听 443，借用目标站点的 TLS）
  2. VLESS + XHTTP + TLS（Caddy 前置终止 TLS；可上下行分离、可过 Cloudflare CDN，
     下行可选 REALITY，可配合多台 VPS 的 realm 端口转发）
  3. VLESS Encryption + Vision + XHTTP：上行 IPv6 直连，下行 IPv4 经 Cloudflare + ECH
     （需要两个域名和本机公网 IPv6）
  4. 转发机模式（安装 realm 将 443/80 端口转发到另一台 XHTTP 落地机隔离端口）
EOF
    if [[ "$has_state" == "true" ]]; then
      printf '  5. 同步/更新当前已部署节点的配置模板（保留现有凭据，不升级程序）\n' >/dev/tty
    fi
    printf '\n' >/dev/tty
    while [[ -z "$mode" ]]; do
      if [[ "$has_state" == "true" ]]; then
        prompt_read choice "请输入数字 [1-5]: "
      else
        prompt_read choice "请输入数字 [1-4]: "
      fi
      case "$choice" in
        1) mode="reality" ;;
        2) mode="xhttp" ;;
        3) mode="hybrid" ;;
        4) mode="relay" ;;
        5)
          if [[ "$has_state" == "true" ]]; then
            update_mode="true"
            keep_credentials="true"
            load_and_merge_update_state
            return 0
          fi
          warn "请输入 1、2、3 或 4。"
          ;;
        *)
          if [[ "$has_state" == "true" ]]; then
            warn "请输入 1、2、3、4 或 5。"
          else
            warn "请输入 1、2、3 或 4。"
          fi
          ;;
      esac
    done
  fi

  validate_mode_cli_flags
  info "安装方案：${mode}"
}

prompt_domain() {
  if [[ "$domain_cli" == "true" ]]; then
    reality_domain="$(normalize_domain "$reality_domain")"
    validate_domain "$reality_domain" || die "REALITY 域名格式不正确：${reality_domain}"
    return 0
  fi

  while [[ -z "$reality_domain" ]]; do
    require_tty_or_die "请使用 --domain 指定 REALITY 域名。"
    prompt_read reality_domain "请输入 REALITY 伪装域名（例如 www.example.com）: "
    reality_domain="$(normalize_domain "$reality_domain")"
    if ! validate_domain "$reality_domain"; then
      warn "域名格式不正确，请不要包含 https://、端口或路径。"
      reality_domain=""
    fi
  done
}

# 用法：prompt_xhttp_domain <变量名> <提示文字> <对应的命令行参数> <是否由 CLI 传入>
prompt_xhttp_domain() {
  local var_name="$1" prompt="$2" flag="$3" from_cli="$4" value="${!1}"

  if [[ "$from_cli" == "true" ]]; then
    value="$(normalize_domain "$value")"
    validate_domain "$value" || die "${flag} 域名格式不正确：${value}"
    printf -v "$var_name" '%s' "$value"
    return 0
  fi

  while [[ -z "$value" ]]; do
    require_tty_or_die "请使用 ${flag} 指定域名。"
    prompt_read value "$prompt"
    value="$(normalize_domain "$value")"
    if ! validate_domain "$value"; then
      warn "域名格式不正确，请不要包含 https://、端口或路径。"
      value=""
    fi
  done
  printf -v "$var_name" '%s' "$value"
}

# 选择 CDN 方式需要在输入域名之前完成：全程 CDN 只需要一个域名。
prompt_cdn_mode() {
  local choice=""

  if [[ -n "$cdn_mode" ]]; then
    case "$cdn_mode" in
      none | up | full) ;;
      *) die "未知 CDN 方式：${cdn_mode}（可选 none、up 或 full）" ;;
    esac
  elif is_interactive; then
    if [[ "$down_domain_cli" == "true" || "$down_reality_cli" == "true" || "$down_relay_cli" == "true" ]]; then
      cat >/dev/tty <<'MENU'

请选择 CDN（Cloudflare）方式（已指定独立下行，不能选择全程单域名 CDN）：
  1. 不走 CDN，上下行都直连（默认）
  2. 上行走 CDN、下行直连

MENU
      while [[ -z "$cdn_mode" ]]; do
        prompt_read choice "请输入数字 [1-2，默认 1]: "
        case "$choice" in
          "" | 1) cdn_mode="none" ;;
          2) cdn_mode="up" ;;
          *) warn "请输入 1 或 2。" ;;
        esac
      done
    else
      cat >/dev/tty <<'MENU'

请选择 CDN（Cloudflare）方式：
  1. 不走 CDN，上下行都直连（默认）
  2. 上行走 CDN、下行直连
  3. 全程走 CDN（一个域名，上下行都经过 Cloudflare）

MENU
      while [[ -z "$cdn_mode" ]]; do
        prompt_read choice "请输入数字 [1-3，默认 1]: "
        case "$choice" in
          "" | 1) cdn_mode="none" ;;
          2) cdn_mode="up" ;;
          3) cdn_mode="full" ;;
          *) warn "请输入 1、2 或 3。" ;;
        esac
      done
    fi
  else
    cdn_mode="none"
  fi

  if [[ "$cdn_mode" == "none" ]]; then
    [[ "$domain_cli" != "true" ]] || die "--domain 仅用于 reality 方案或 xhttp 的 --cdn full，不适用于直连 xhttp（请使用 --up-domain 和 --down-domain / --down-reality）。"
    [[ "$cdn_address_cli" != "true" ]] || die "--cdn-address 需要与 --cdn up 或 --cdn full 一起使用。"
    [[ "$ech_on_cli" != "true" && "$ech_off_cli" != "true" && "$ech_config_set" != "true" ]] ||
      die "--ech/--no-ech/--ech-config 需要与 --cdn up 或 --cdn full 一起使用。"
  elif [[ "$cdn_mode" == "up" ]]; then
    [[ "$domain_cli" != "true" ]] || die "--cdn up 请使用 --up-domain 与 --down-domain（或 --down-reality），不要使用 --domain。"
  elif [[ "$cdn_mode" == "full" ]]; then
    [[ "$down_domain_cli" != "true" ]] || die "--cdn full 只使用一个域名，不接受 --down-domain。"
    [[ "$down_reality_cli" != "true" ]] || die "--cdn full 不使用独立下行连接，不能与 --down-reality 同时使用。"
    [[ "$down_relay_cli" != "true" ]] || die "--cdn full 不使用独立下行连接，不能与 --down-relay 同时使用（如需单域名中转请使用 --up-relay）。"
    [[ "$address_cli" != "true" ]] || die "xhttp 方案仅在使用本机 --down-reality 时接受 --address。"
    [[ "$down_alpn_cli" != "true" ]] || die "--cdn full 不使用独立下行连接，不接受 --down-alpn。"
  fi
}

prompt_xhttp_domains() {
  local choice="" down_mode=""

  if [[ "$cdn_mode" == "full" ]]; then
    local norm_d="" norm_u=""
    [[ "$domain_cli" != "true" ]] || norm_d="$(normalize_domain "$reality_domain")"
    [[ "$up_domain_cli" != "true" ]] || norm_u="$(normalize_domain "$up_domain")"

    if [[ -n "$norm_d" && -n "$norm_u" && "$norm_d" != "$norm_u" ]]; then
      die "全程 CDN 只使用一个域名，--domain 与 --up-domain 不能不同。"
    fi
    if [[ "$up_domain_cli" == "true" ]]; then
      prompt_xhttp_domain up_domain "请输入经过 Cloudflare 的域名（例如 cdn.example.com）: " --up-domain true
    elif [[ "$domain_cli" == "true" ]]; then
      up_domain="$reality_domain"
      prompt_xhttp_domain up_domain "请输入经过 Cloudflare 的域名（例如 cdn.example.com）: " --domain true
    else
      prompt_xhttp_domain up_domain "请输入经过 Cloudflare 的域名（例如 cdn.example.com）: " --domain false
    fi
    down_domain=""
    down_reality=""
    reality_domain=""
    site_domains=("$up_domain")
    return 0
  fi

  prompt_xhttp_domain up_domain "请输入上行域名（例如 up.example.com）: " --up-domain "$up_domain_cli"

  if [[ "$mode" == "xhttp" ]]; then
    if [[ "$down_reality_cli" == "true" ]]; then
      down_mode="reality"
    elif [[ "$down_domain_cli" == "true" ]]; then
      down_mode="tls"
    elif is_interactive; then
      if [[ "$address_cli" == "true" ]]; then
        down_mode="reality"
      else
        cat >/dev/tty <<'MENU'

请选择下行连接方式：
  1. 自有域名 + Caddy TLS（默认，需要第二个域名和伪装站）
  2. REALITY 偷外部站点（省去下行域名和伪装站，通过 HAProxy 在 443 按 SNI 分流）

MENU
        while [[ -z "$down_mode" ]]; do
          prompt_read choice "请输入数字 [1-2，默认 1]: "
          case "$choice" in
            "" | 1) down_mode="tls" ;;
            2) down_mode="reality" ;;
            *) warn "请输入 1 或 2。" ;;
          esac
        done
      fi
    else
      die "非交互模式：请使用 --down-domain（自有域名 TLS）或 --down-reality（REALITY 外部目标域名）指定下行方式。"
    fi
  else
    down_mode="tls"
  fi

  if [[ "$down_mode" == "reality" ]]; then
    down_domain=""
    if [[ "$down_reality_cli" == "true" ]]; then
      prompt_xhttp_domain down_reality "请输入下行 REALITY 伪装目标域名（例如 www.example.com）: " --down-reality true
      [[ "$down_reality" != "$up_domain" ]] || die "下行 REALITY 目标域名不能与上行域名相同（HAProxy 需要按 SNI 区分）：${up_domain}"
    else
      while :; do
        prompt_xhttp_domain down_reality "请输入下行 REALITY 伪装目标域名（例如 www.example.com）: " --down-reality false
        [[ "$down_reality" != "$up_domain" ]] && break
        warn "下行 REALITY 目标域名不能与上行域名相同（HAProxy 需要按 SNI 区分）。"
        down_reality=""
      done
    fi
    site_domains=("$up_domain")
    if [[ "$address_cli" == "true" && -n "$server_address" ]]; then
      validate_address "$server_address" || die "服务器地址格式不正确：${server_address}"
    fi
    # 提前探测公网 IP（若已有 curl），方便交互高级选项与总览直接显示。
    probe_public_ips
    return 0
  fi

  [[ "$address_cli" != "true" ]] || die "xhttp 方案仅在使用本机 --down-reality 时接受 --address。"
  down_reality=""
  if [[ "$down_domain_cli" == "true" ]]; then
    prompt_xhttp_domain down_domain "请输入下行域名（例如 down.example.com）: " --down-domain true
    [[ "$down_domain" != "$up_domain" ]] || die "上行域名与下行域名不能相同：${up_domain}"
  else
    while :; do
      prompt_xhttp_domain down_domain "请输入下行域名（例如 down.example.com）: " --down-domain false
      [[ "$down_domain" != "$up_domain" ]] && break
      warn "下行域名不能与上行域名相同。"
      down_domain=""
    done
  fi
  site_domains=("$up_domain" "$down_domain")
}

prompt_xhttp_relays() {
  local choice=""

  [[ "$mode" == "xhttp" ]] || return 0

  if [[ "$up_relay_cli" == "true" ]]; then
    up_relay="${up_relay%.}"
    validate_address "$up_relay" || die "--up-relay 地址格式不正确：${up_relay}"
  fi
  if [[ "$down_relay_cli" == "true" ]]; then
    down_relay="${down_relay%.}"
    validate_address "$down_relay" || die "--down-relay 地址格式不正确：${down_relay}"
  fi
  if [[ "$origin_address_cli" == "true" ]]; then
    origin_address="${origin_address%.}"
    validate_address "$origin_address" || die "--origin-address 地址格式不正确：${origin_address}"
  fi

  if [[ "$up_relay_cli" != "true" && "$down_relay_cli" != "true" ]] && is_interactive; then
    if [[ "$cdn_mode" == "full" ]]; then
      cat >/dev/tty <<'MENU'

是否由另一台转发机（realm）承接入口流量？
  1. 否，在本机直接监听 443（默认）
  2. 是，由另一台转发机转发至本机隔离端口（20443）

MENU
      while :; do
        prompt_read choice "请输入数字 [1-2，默认 1]: "
        case "$choice" in
          "" | 1) break ;;
          2)
            while [[ -z "$up_relay" ]]; do
              prompt_read up_relay "请输入转发机公网 IP 或域名: "
              up_relay="${up_relay%.}"
              if ! validate_address "$up_relay"; then
                warn "地址格式不正确，请不要包含协议、端口或路径。"
                up_relay=""
              fi
            done
            break
            ;;
          *) warn "请输入 1 或 2。" ;;
        esac
      done
    else
      cat >/dev/tty <<'MENU'

是否将上行或下行交给其他 VPS（通过 realm 端口转发）？
  1. 否，上下行都在本机（默认）
  2. 仅下行由转发机承接（本机落地 + 承接上行，下行隔离到独立端口）
  3. 仅上行由转发机承接（本机落地 + 承接下行，上行隔离到独立端口）
  4. 上下行都由转发机承接（本机纯落地，上下行均隔离到独立端口）

MENU
      while :; do
        prompt_read choice "请输入数字 [1-4，默认 1]: "
        case "$choice" in
          "" | 1) break ;;
          2)
            while [[ -z "$down_relay" ]]; do
              prompt_read down_relay "请输入下行转发机公网 IP 或域名: "
              down_relay="${down_relay%.}"
              if ! validate_address "$down_relay"; then
                warn "地址格式不正确，请不要包含协议、端口或路径。"
                down_relay=""
              fi
            done
            break
            ;;
          3)
            while [[ -z "$up_relay" ]]; do
              prompt_read up_relay "请输入上行转发机公网 IP 或域名: "
              up_relay="${up_relay%.}"
              if ! validate_address "$up_relay"; then
                warn "地址格式不正确，请不要包含协议、端口或路径。"
                up_relay=""
              fi
            done
            break
            ;;
          4)
            while [[ -z "$up_relay" ]]; do
              prompt_read up_relay "请输入上行转发机公网 IP 或域名: "
              up_relay="${up_relay%.}"
              if ! validate_address "$up_relay"; then
                warn "地址格式不正确，请不要包含协议、端口或路径。"
                up_relay=""
              fi
            done
            while [[ -z "$down_relay" ]]; do
              prompt_read down_relay "请输入下行转发机公网 IP 或域名: "
              down_relay="${down_relay%.}"
              if ! validate_address "$down_relay"; then
                warn "地址格式不正确，请不要包含协议、端口或路径。"
                down_relay=""
              fi
            done
            break
            ;;
          *) warn "请输入 1、2、3 或 4。" ;;
        esac
      done
    fi
  fi

  if uses_any_relay; then
    probe_public_ips
  fi
}

prompt_relay_options() {
  local choice="" default_port="20443"

  if [[ "$domain_cli" == "true" ]]; then
    relay_domain="$(normalize_domain "$reality_domain")"
    validate_domain "$relay_domain" || die "--domain 域名格式不正确：${relay_domain}"
  fi

  if [[ "$relay_no_http_cli" != "true" && "$domain_cli" != "true" && "$relay_udp_cli" != "true" ]] && is_interactive; then
    cat >/dev/tty <<'MENU'

请选择本转发机（realm）承接的流量类型：
  1. TLS 域名（转发 TCP 80 和 443，可选 UDP 443 用于 h3）
  2. 下行 REALITY（仅转发 TCP 443，不监听 80 端口）

MENU
    while :; do
      prompt_read choice "请输入数字 [1-2，默认 1]: "
      case "$choice" in
        "" | 1)
          relay_no_http="false"
          break
          ;;
        2)
          relay_no_http="true"
          relay_udp="false"
          break
          ;;
        *) warn "请输入 1 或 2。" ;;
      esac
    done
  fi

  if [[ "$relay_remote_cli" == "true" ]]; then
    relay_remote="${relay_remote%.}"
    validate_address "$relay_remote" || die "--remote 地址格式不正确：${relay_remote}"
  else
    while [[ -z "$relay_remote" ]]; do
      require_tty_or_die "请使用 --remote 指定目标 XHTTP 落地机的公网 IP 或域名。"
      prompt_read relay_remote "请输入目标 XHTTP 落地机的公网 IP 或域名: "
      relay_remote="${relay_remote%.}"
      if ! validate_address "$relay_remote"; then
        warn "地址格式不正确，请不要包含协议、端口或路径。"
        relay_remote=""
      fi
    done
  fi

  [[ "$relay_no_http" != "true" ]] || default_port="$REALITY_LOCAL_PORT"
  if [[ "$relay_remote_port_cli" == "true" ]]; then
    validate_port "$relay_remote_port" || die "--remote-port 必须是 1-65535 的端口号：${relay_remote_port}"
  else
    while [[ -z "$relay_remote_port" ]]; do
      require_tty_or_die "请使用 --remote-port 指定目标落地机的隔离端口（例如 20443、20444 或 10443）。"
      prompt_read relay_remote_port "请输入落地机隔离端口（上行 TLS 默认 20443，下行 TLS 默认 20444，下行 REALITY 默认 10443）[默认 ${default_port}]: "
      [[ -n "$relay_remote_port" ]] || relay_remote_port="$default_port"
      if ! validate_port "$relay_remote_port"; then
        warn "端口必须是 1-65535 之间的整数。"
        relay_remote_port=""
      fi
    done
  fi

  if [[ "$relay_no_http" != "true" ]]; then
    if [[ "$domain_cli" != "true" ]] && is_interactive; then
      while :; do
        prompt_read relay_domain "本机承接的 TLS 域名（用于 DNS 预检和证书就绪验证，可回车跳过）: "
        [[ -z "$relay_domain" ]] && break
        relay_domain="$(normalize_domain "$relay_domain")"
        if validate_domain "$relay_domain"; then
          break
        fi
        warn "域名格式不正确，请不要包含 https://、端口或路径。"
        relay_domain=""
      done
    fi

    if [[ "$relay_udp_cli" != "true" ]] && is_interactive; then
      while :; do
        prompt_read choice "是否同时转发 UDP 443（仅客户端启用 h3 / HTTP/3 时需要）？[y/N] "
        case "$choice" in
          "" | [Nn])
            relay_udp="false"
            break
            ;;
          [Yy])
            relay_udp="true"
            break
            ;;
          *) warn "请输入 y 或 n。" ;;
        esac
      done
    fi
  fi

  probe_public_ips
}

# 经过 CDN 的域名：hybrid（down）是下行域名，其余是上行域名。
cdn_domain() {
  if [[ "$cdn_mode" == "down" ]]; then
    printf '%s' "$down_domain"
  else
    printf '%s' "$up_domain"
  fi
}

prompt_cdn_options() {
  local choice="" cdn_dom

  [[ "$cdn_mode" != "none" ]] || return 0
  cdn_dom="$(cdn_domain)"

  if [[ "$cdn_address_cli" == "true" ]]; then
    cdn_address="${cdn_address%.}"
    if [[ -n "$cdn_address" ]]; then
      validate_address "$cdn_address" || die "优选地址格式不正确：${cdn_address}"
      if [[ "$cdn_mode" == "down" && "$cdn_address" == *:* ]]; then
        die "hybrid 方案的下行固定经 IPv4 连接 Cloudflare，--cdn-address 不能是 IPv6 地址。"
      fi
    fi
  elif is_interactive; then
    while :; do
      prompt_read cdn_address "CDN 链接使用的优选 IP 或域名（直接回车则使用 ${cdn_dom}）: "
      cdn_address="${cdn_address%.}"
      [[ -z "$cdn_address" ]] && break
      if ! validate_address "$cdn_address"; then
        warn "优选地址格式不正确，请不要包含协议、端口或路径。"
        cdn_address=""
        continue
      fi
      if [[ "$cdn_mode" == "down" && "$cdn_address" == *:* ]]; then
        warn "hybrid 方案的下行固定经 IPv4 连接 Cloudflare，不能填写 IPv6 地址。"
        cdn_address=""
        continue
      fi
      break
    done
  fi

  if [[ -z "$ech" ]]; then
    if is_interactive; then
      cat >/dev/tty <<'MENU'

CDN 链接是否启用 ECH？启用后握手中只能看到 cloudflare-ech.com，看不到你的域名，
可避免 SNI 暴露触发举报；但客户端必须支持 ECH，否则无法连接。
  1. 是（推荐，默认）
  2. 否（兼容不支持 ECH 的客户端或网络）

MENU
      while [[ -z "$ech" ]]; do
        prompt_read choice "请输入数字 [1-2，默认 1]: "
        case "$choice" in
          "" | 1) ech="true" ;;
          2) ech="false" ;;
          *) warn "请输入 1 或 2。" ;;
        esac
      done
    else
      ech="true"
    fi
  fi
  if [[ "$ech" == "true" ]]; then
    validate_ech_config "$ech_config" || die "ECH 配置格式不正确：${ech_config}"
  fi
}

# 入站同时服务直连和 CDN 链接，启用后所有链接都必须带 encryption 和 flow。
prompt_vless_enc() {
  local choice=""

  case "$vless_enc" in
    on | off) ;;
    "")
      if [[ "$cdn_mode" == "none" ]]; then
        vless_enc="off"
      elif is_interactive; then
        cat >/dev/tty <<'MENU'

是否启用 VLESS Encryption + Vision？启用后 Cloudflare 看不到 UUID 和访问目标，
Vision 还能减轻 TLS in TLS 特征；但所有链接都需要较新的 Xray 内核。
  1. 是（推荐，默认）
  2. 否（兼容不支持的客户端）

MENU
        while [[ -z "$vless_enc" ]]; do
          prompt_read choice "请输入数字 [1-2，默认 1]: "
          case "$choice" in
            "" | 1) vless_enc="on" ;;
            2) vless_enc="off" ;;
            *) warn "请输入 1 或 2。" ;;
          esac
        done
      else
        vless_enc="on"
      fi
      ;;
    *) die "--vless-enc 只接受 on 或 off：${vless_enc}" ;;
  esac
}

# 全部 XHTTP 方案默认启用混淆，替换默认的 x_padding=XXXX… 并把 Session ID / Seq 移入随机请求头。
configure_xpadding_obfs() {
  case "$xpadding_obfs" in
    "") xpadding_obfs="on" ;;
    on | off) ;;
    *) die "--xpadding-obfs 只接受 on 或 off：${xpadding_obfs}" ;;
  esac
}

uses_h3() {
  ! uses_haproxy || return 1
  [[ "$mode" == "xhttp" || "$mode" == "hybrid" ]] &&
    [[ "$up_alpn" == "h3" || ("$cdn_mode" != "full" && ! uses_down_reality && "$down_alpn" == "h3") ]]
}

cdn_uses_h3() {
  ! uses_haproxy || return 1
  case "$cdn_mode" in
    up | full) [[ "$up_alpn" == "h3" ]] ;;
    down) [[ "$down_alpn" == "h3" ]] ;;
    *) return 1 ;;
  esac
}

configure_alpn() {
  local base

  validate_alpn_value --alpn "$alpn"
  validate_alpn_value --up-alpn "$up_alpn"
  validate_alpn_value --down-alpn "$down_alpn"

  if uses_down_reality; then
    [[ "$down_alpn_cli" != "true" ]] || die "使用 --down-reality 时下行固定走 REALITY（h2），不接受 --down-alpn。"
    if uses_haproxy; then
      if [[ "$alpn" == "h3" || "$up_alpn" == "h3" ]]; then
        die "单机使用 --down-reality 时，443 端口由 HAProxy 做 TCP 四层 SNI 分流，仅支持 h2，不接受 h3。"
      fi
      up_alpn="h2"
      down_alpn="h2"
    else
      if [[ "$alpn" == "h3" ]]; then
        die "使用 --down-reality 时下行固定走 REALITY（h2）；如需仅对上行启用 h3，请使用 --up-alpn h3。"
      fi
      up_alpn="${up_alpn:-h2}"
      down_alpn="h2"
    fi
    return 0
  fi

  base="${alpn:-h2}"
  up_alpn="${up_alpn:-$base}"
  if [[ "$cdn_mode" == "full" ]]; then
    down_alpn="$up_alpn"
  else
    down_alpn="${down_alpn:-$base}"
  fi
}

alpn_display() {
  if [[ "$cdn_mode" == "full" ]]; then
    printf '%s' "$up_alpn"
  elif uses_down_reality; then
    printf '上行 %s（TLS），下行 h2（REALITY）' "$up_alpn"
  elif [[ "$up_alpn" == "$down_alpn" ]]; then
    printf '%s（上行与下行）' "$up_alpn"
  else
    printf '上行 %s，下行 %s' "$up_alpn" "$down_alpn"
  fi
}

# 同步派生的运行时变量并打印生效摘要日志。
finalize_options() {
  if [[ "$mode" == "relay" ]]; then
    validate_address "$relay_remote" || die "--remote 地址格式不正确：${relay_remote}"
    validate_port "$relay_remote_port" || die "--remote-port 端口号不正确：${relay_remote_port}"
    if [[ -n "$relay_domain" ]]; then
      validate_domain "$relay_domain" || die "--domain 域名格式不正确：${relay_domain}"
    fi
    return 0
  fi

  validate_fingerprint

  if [[ "$mode" == "reality" ]]; then
    if [[ -n "$server_address" ]]; then
      validate_address "$server_address" || die "服务器地址格式不正确：${server_address}"
    fi
    return 0
  fi

  if [[ "$origin_address_cli" == "true" ]] && ! uses_any_relay; then
    die "--origin-address 仅在使用 --up-relay 或 --down-relay 时可用。"
  fi
  if [[ -n "$origin_address" ]]; then
    validate_address "$origin_address" || die "--origin-address 地址格式不正确：${origin_address}"
  fi
  if uses_up_relay && uses_down_relay && [[ "$up_relay" == "$down_relay" ]]; then
    warn "--up-relay 与 --down-relay 指向同一地址（${up_relay}）；若希望上下行物理隔离，请分别使用两台转发机。"
  fi

  if uses_down_reality; then
    if uses_down_relay; then
      server_address="$down_relay"
    elif [[ -n "$server_address" ]]; then
      validate_address "$server_address" || die "服务器地址格式不正确：${server_address}"
    fi
  fi

  if [[ "$vless_enc" == "on" ]]; then
    vless_flow="$VISION_FLOW"
  else
    vless_flow=""
  fi

  if [[ "$ech" == "true" ]]; then
    validate_ech_config "$ech_config" || die "ECH 配置格式不正确：${ech_config}"
  fi

  if [[ "$cdn_mode" != "none" && "$fingerprint" == "unsafe" ]]; then
    warn "经过 CDN 时不建议使用 --fingerprint unsafe（原生 Go TLS/UA 更容易被识别）。"
  fi

  if uses_h3; then
    local -a h3_ports=()
    if origin_uses_local_443_caddy && { { ! uses_up_relay && [[ "$up_alpn" == "h3" ]]; } || { [[ "$cdn_mode" != "full" ]] && ! uses_down_reality && ! uses_down_relay && [[ "$down_alpn" == "h3" ]]; }; }; then
      h3_ports+=("UDP ${PORT}")
    fi
    if uses_up_relay && [[ "$up_alpn" == "h3" ]]; then
      h3_ports+=("本机 UDP ${UP_ORIGIN_PORT} 与上行转发机 UDP ${PORT}")
    fi
    if uses_down_relay && ! uses_down_reality && [[ "$down_alpn" == "h3" ]]; then
      h3_ports+=("本机 UDP ${DOWN_ORIGIN_PORT} 与下行转发机 UDP ${PORT}")
    fi
    warn "已启用 ALPN h3（HTTP/3 over QUIC）：请确认云安全组放行 $(join_by '、' "${h3_ports[@]}")；uTLS 指纹（--fingerprint）对 h3 连接不生效，且部分网络可能对 UDP/QUIC 限速或阻断。"
  fi
}

# 仅在交互安装模式下展示折叠的“高级选项”入口，默认回车跳过，保证主流程简洁同时全参数可配。
prompt_advanced_options() {
  local answer="" choice="" val="" rc=0
  local addr_hint="" ech_hint=""

  is_interactive || return 0
  [[ "$check_only" != "true" ]] || return 0
  [[ "$mode" != "relay" ]] || return 0

  if [[ "$mode" == "reality" ]]; then
    addr_hint="${server_address:-${detected_ipv4:-${detected_ipv6:-自动探测}}}"
    printf '\n当前高级选项：服务器地址=%s，TLS 指纹=%s\n' "$addr_hint" "$fingerprint" >/dev/tty
  elif [[ "$mode" == "xhttp" ]]; then
    if [[ "$ech" == "true" ]]; then
      if [[ "$ech_config" == "$DEFAULT_ECH_CONFIG" ]]; then
        ech_hint="，ECH 配置=默认"
      else
        ech_hint="，ECH 配置=自定义"
      fi
    fi
    local origin_hint=""
    if uses_any_relay; then
      origin_hint="，落地机对外地址=${origin_address:-${detected_ipv4:-${detected_ipv6:-自动探测}}}"
    fi
    if uses_down_reality && ! uses_down_relay; then
      addr_hint="${server_address:-${detected_ipv4:-${detected_ipv6:-自动探测}}}"
      printf '\n当前高级选项：下行直连地址=%s%s，XHTTP 混淆=%s（需 2026-07+ 内核），VLESS Encryption=%s，ALPN=%s，TLS 指纹=%s%s\n' \
        "$addr_hint" "$origin_hint" "$xpadding_obfs" "$vless_enc" "$(alpn_display)" "$fingerprint" "$ech_hint" >/dev/tty
    else
      printf '\n当前高级选项：XHTTP 混淆=%s（需 2026-07+ 内核），VLESS Encryption=%s，ALPN=%s，TLS 指纹=%s%s%s\n' \
        "$xpadding_obfs" "$vless_enc" "$(alpn_display)" "$fingerprint" "$ech_hint" "$origin_hint" >/dev/tty
    fi
  else
    if [[ "$ech_config" == "$DEFAULT_ECH_CONFIG" ]]; then
      ech_hint="默认"
    else
      ech_hint="自定义"
    fi
    printf '\n当前高级选项：ALPN=%s，TLS 指纹=%s，ECH 配置=%s\n' \
      "$(alpn_display)" "$fingerprint" "$ech_hint" >/dev/tty
  fi

  prompt_read answer "是否修改高级选项？[y/N] "
  [[ "$answer" =~ ^[Yy]$ ]] || return 0

  if [[ "$mode" == "reality" ]]; then
    while :; do
      prompt_read val "服务器公网地址（IP 或域名，当前：${addr_hint}，回车保持，输入 auto 恢复自动探测）: "
      if [[ -z "$val" ]]; then
        break
      elif [[ "${val,,}" == "auto" ]]; then
        server_address=""
        break
      elif validate_address "$val"; then
        server_address="$val"
        break
      else
        warn "服务器地址格式不正确，请不要包含协议、端口或路径。"
      fi
    done

    while :; do
      printf '可选 TLS 指纹：%s\n' "$REALITY_FINGERPRINTS" >/dev/tty
      prompt_read val "客户端 TLS 指纹（当前：${fingerprint}，回车保持）: "
      [[ -z "$val" ]] && break
      val="${val,,}"
      rc=0
      validate_fingerprint_value "$val" || rc=$?
      if ((rc == 0)); then
        fingerprint="$val"
        break
      elif ((rc == 2)); then
        warn "REALITY 依赖 uTLS，不能使用 unsafe 指纹。"
      else
        warn "不支持的指纹：${val}"
      fi
    done
    return 0
  fi

  # xhttp + 本机下行 REALITY：可自定义下行直连服务器地址
  if uses_down_reality && ! uses_down_relay; then
    while :; do
      prompt_read val "下行 REALITY 连接的服务器公网地址（IP 或域名，当前：${addr_hint}，回车保持，输入 auto 恢复自动探测）: "
      if [[ -z "$val" ]]; then
        break
      elif [[ "${val,,}" == "auto" ]]; then
        server_address=""
        break
      elif validate_address "$val"; then
        server_address="$val"
        break
      else
        warn "服务器地址格式不正确，请不要包含协议、端口或路径。"
      fi
    done
  fi

  # xhttp + 远端转发机：可自定义写入转发命令的落地机对外地址
  if uses_any_relay; then
    local cur_origin="${origin_address:-${detected_ipv4:-${detected_ipv6:-自动探测}}}"
    while :; do
      prompt_read val "给转发机回源用的落地机公网地址（当前：${cur_origin}，回车保持，输入 auto 恢复自动探测）: "
      if [[ -z "$val" ]]; then
        break
      elif [[ "${val,,}" == "auto" ]]; then
        origin_address=""
        break
      elif validate_address "$val"; then
        origin_address="$val"
        break
      else
        warn "地址格式不正确，请不要包含协议、端口或路径。"
      fi
    done
  fi

  # xhttp 专属高级选项：XHTTP 混淆与直连 VLESS Encryption
  if [[ "$mode" == "xhttp" ]]; then
    while :; do
      prompt_read choice "是否启用 XHTTP 混淆（on 需 2026-07+ Xray 内核，旧客户端或 mihomo 选 off）[on/off，当前：${xpadding_obfs}，回车保持]: "
      case "${choice,,}" in
        "") break ;;
        on | off)
          xpadding_obfs="${choice,,}"
          break
          ;;
        *) warn "请输入 on 或 off。" ;;
      esac
    done

    while :; do
      prompt_read choice "是否启用 VLESS Encryption + Vision（需较新 Xray 内核）[on/off，当前：${vless_enc}，回车保持]: "
      case "${choice,,}" in
        "") break ;;
        on | off)
          vless_enc="${choice,,}"
          break
          ;;
        *) warn "请输入 on 或 off。" ;;
      esac
    done
  fi

  # xhttp 与 hybrid 共有的高级选项：ALPN（单机下行 REALITY 固定 h2）、TLS 指纹、ECH 配置
  if uses_haproxy; then
    info "单机下行使用 REALITY 且 443 由 HAProxy 做 TCP 分流，ALPN 固定为 h2。"
  elif uses_down_reality; then
    while :; do
      prompt_read choice "上行 TLS 连接 ALPN（下行 REALITY 固定 h2）[h2/h3，当前：${up_alpn}，回车保持]: "
      case "${choice,,}" in
        "") break ;;
        h2 | h3)
          up_alpn="${choice,,}"
          break
          ;;
        *) warn "请输入 h2 或 h3。" ;;
      esac
    done
  elif [[ "$cdn_mode" == "full" ]]; then
    while :; do
      prompt_read choice "客户端连接 ALPN（h2=HTTP/2 TCP，h3=HTTP/3 UDP 443）[h2/h3，当前：${up_alpn}，回车保持]: "
      case "${choice,,}" in
        "") break ;;
        h2 | h3)
          up_alpn="${choice,,}"
          down_alpn="$up_alpn"
          break
          ;;
        *) warn "请输入 h2 或 h3。" ;;
      esac
    done
  else
    cat >/dev/tty <<MENU

设置客户端连接 ALPN（当前：$(alpn_display)）：
  1. 上下行都用 h2（HTTP/2 over TCP）
  2. 上下行都用 h3（HTTP/3 over QUIC / UDP 443）
  3. 分别设置上行与下行 ALPN
  回车：保持当前设置

MENU
    while :; do
      prompt_read choice "请输入数字 [1-3，回车保持]: "
      case "$choice" in
        "") break ;;
        1)
          up_alpn="h2"
          down_alpn="h2"
          break
          ;;
        2)
          up_alpn="h3"
          down_alpn="h3"
          break
          ;;
        3)
          while :; do
            prompt_read val "上行 ALPN [h2/h3，当前：${up_alpn}，回车保持]: "
            case "${val,,}" in
              "") break ;;
              h2 | h3)
                up_alpn="${val,,}"
                break
                ;;
              *) warn "请输入 h2 或 h3。" ;;
            esac
          done
          while :; do
            prompt_read val "下行 ALPN [h2/h3，当前：${down_alpn}，回车保持]: "
            case "${val,,}" in
              "") break ;;
              h2 | h3)
                down_alpn="${val,,}"
                break
                ;;
              *) warn "请输入 h2 或 h3。" ;;
            esac
          done
          break
          ;;
        *) warn "请输入 1、2、3 或直接回车。" ;;
      esac
    done
  fi

  while :; do
    if uses_down_reality; then
      printf '可选 TLS 指纹：%s\n' "$REALITY_FINGERPRINTS" >/dev/tty
    else
      printf '可选 TLS 指纹：%s（经过 CDN 时不建议用 unsafe）\n' "$FINGERPRINTS" >/dev/tty
    fi
    prompt_read val "客户端 TLS 指纹（当前：${fingerprint}，回车保持）: "
    [[ -z "$val" ]] && break
    val="${val,,}"
    rc=0
    validate_fingerprint_value "$val" || rc=$?
    if ((rc == 0)); then
      fingerprint="$val"
      break
    elif ((rc == 2)); then
      warn "REALITY 依赖 uTLS，不能使用 unsafe 指纹。"
    else
      warn "不支持的指纹：${val}"
    fi
  done

  if [[ "$ech" == "true" ]]; then
    while :; do
      prompt_read val "ECH 配置来源（当前：${ech_config}，回车保持，输入 default 恢复默认）: "
      if [[ -z "$val" ]]; then
        break
      elif [[ "${val,,}" == "default" ]]; then
        ech_config="$DEFAULT_ECH_CONFIG"
        break
      elif validate_ech_config "$val"; then
        ech_config="$val"
        break
      else
        warn "ECH 配置格式不正确。"
      fi
    done
  fi
}

apt_update() {
  local force_update="${1:-false}"

  if [[ "$apt_updated" == "true" && "$force_update" != "true" ]]; then
    return 0
  fi
  run_cmd env DEBIAN_FRONTEND=noninteractive apt-get update </dev/null
  apt_updated="true"
}

apt_install() {
  run_cmd env \
    DEBIAN_FRONTEND=noninteractive \
    NEEDRESTART_MODE=l \
    UCF_FORCE_CONFFOLD=1 \
    apt-get install -y \
    -o Dpkg::Options::=--force-confdef \
    -o Dpkg::Options::=--force-confold \
    "$@" </dev/null
}

install_dependencies() {
  if [[ "$mode" == "relay" ]]; then
    if command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
      return 0
    fi
    info "安装基础依赖……"
    if command -v apk >/dev/null 2>&1; then
      run_cmd apk add --no-cache bash curl tar ca-certificates </dev/null
    elif command -v apt-get >/dev/null 2>&1; then
      apt_update
      apt_install curl tar ca-certificates
    elif command -v dnf >/dev/null 2>&1; then
      run_cmd dnf install -y curl tar ca-certificates </dev/null
    elif command -v yum >/dev/null 2>&1; then
      run_cmd yum install -y curl tar ca-certificates </dev/null
    elif command -v zypper >/dev/null 2>&1; then
      run_cmd zypper --non-interactive install curl tar ca-certificates </dev/null
    else
      die "未找到受支持的包管理器，请先安装 bash、curl、tar 和 ca-certificates。"
    fi
    return 0
  fi

  if command -v curl >/dev/null 2>&1 &&
    command -v openssl >/dev/null 2>&1 &&
    command -v unzip >/dev/null 2>&1; then
    return 0
  fi

  info "安装基础依赖……"
  if command -v apk >/dev/null 2>&1; then
    run_cmd apk add --no-cache bash curl openssl ca-certificates unzip </dev/null
  elif command -v apt-get >/dev/null 2>&1; then
    apt_update
    apt_install curl openssl ca-certificates unzip
  elif command -v dnf >/dev/null 2>&1; then
    run_cmd dnf install -y curl openssl ca-certificates unzip </dev/null
  elif command -v yum >/dev/null 2>&1; then
    run_cmd yum install -y curl openssl ca-certificates unzip </dev/null
  elif command -v zypper >/dev/null 2>&1; then
    run_cmd zypper --non-interactive install curl openssl ca-certificates unzip </dev/null
  else
    die "未找到受支持的包管理器，请先安装 bash、curl、openssl、unzip 和 ca-certificates。"
  fi
}

# 统一探测并缓存本机公网 IPv4 / IPv6，避免在多个步骤中重复请求外网。
probe_public_ips() {
  [[ "$public_ips_probed" != "true" ]] || return 0
  command -v curl >/dev/null 2>&1 || return 0

  detected_ipv4="$(curl -4fsS --max-time 8 https://api.ipify.org 2>/dev/null || true)"
  detected_ipv6="$(curl -6fsS --max-time 8 https://api64.ipify.org 2>/dev/null || true)"
  validate_address "$detected_ipv4" || detected_ipv4=""
  if [[ "$detected_ipv6" != *:* ]] || ! validate_address "$detected_ipv6"; then
    detected_ipv6=""
  fi
  public_ips_probed="true"
}

resolve_server_address() {
  local detected=""

  if [[ -n "$server_address" ]]; then
    validate_address "$server_address" || die "服务器地址格式不正确：${server_address}"
    return 0
  fi

  probe_public_ips
  detected="${detected_ipv4:-$detected_ipv6}"
  if [[ -n "$detected" ]]; then
    server_address="$detected"
    info "探测到服务器公网地址：${server_address}"
    return 0
  fi

  if is_interactive; then
    while [[ -z "$server_address" ]]; do
      prompt_read server_address "无法自动探测公网地址，请输入服务器公网 IP 或域名: "
      if ! validate_address "$server_address"; then
        warn "服务器地址格式不正确。"
        server_address=""
      fi
    done
  else
    die "无法自动探测公网地址；非交互运行时请使用 --address 指定。"
  fi
}

resolve_origin_address() {
  local detected=""

  uses_any_relay || return 0
  if [[ -n "$origin_address" ]]; then
    validate_address "$origin_address" || die "--origin-address 地址格式不正确：${origin_address}"
    return 0
  fi

  probe_public_ips
  detected="${detected_ipv4:-$detected_ipv6}"
  if [[ -n "$detected" ]]; then
    origin_address="$detected"
    info "落地机对外回源地址：${origin_address}"
    return 0
  fi

  if is_interactive; then
    while [[ -z "$origin_address" ]]; do
      prompt_read origin_address "无法自动探测本机公网地址，请输入供转发机回源用的落地机公网 IP 或域名: "
      origin_address="${origin_address%.}"
      if ! validate_address "$origin_address"; then
        warn "地址格式不正确。"
        origin_address=""
      fi
    done
  else
    die "无法自动探测本机公网地址；非交互模式使用 --up-relay / --down-relay 时请通过 --origin-address 指定。"
  fi
}

resolve_host_ips() {
  local host="$1"
  if is_ip "$host"; then
    printf '%s\n' "$host"
    return 0
  fi
  command -v getent >/dev/null 2>&1 || return 0
  { getent ahosts "$host" || getent hosts "$host"; } 2>/dev/null |
    awk '{print $1}' | sort -u || true
}

# 仅提醒，不中断：域名可能经 CDN 或尚在 DNS 生效中。
check_domain_dns() {
  local domain resolved ip4 ip6 is_local cdn_dom relay_addr relay_ips is_relay rip

  if ! command -v getent >/dev/null 2>&1; then
    warn "未找到 getent，跳过域名解析检查；请确认域名解析正确。"
    return 0
  fi
  probe_public_ips
  ip4="$detected_ipv4"
  ip6="$detected_ipv6"

  if [[ "$mode" == "relay" ]]; then
    [[ -n "$relay_domain" ]] || return 0
    resolved="$(resolve_host_ips "$relay_domain")"
    if [[ -z "$resolved" ]]; then
      warn "无法解析 ${relay_domain}；请先将其 DNS 解析到本转发机公网 IP（灰云），否则落地机 Caddy 无法通过本机 80 端口签发证书。"
      return 0
    fi
    is_local="false"
    if { [[ -n "$ip4" ]] && grep -qxF "$ip4" <<<"$resolved"; } ||
      { [[ -n "$ip6" ]] && grep -qxF "$ip6" <<<"$resolved"; }; then
      is_local="true"
    fi
    if [[ "$is_local" == "true" ]]; then
      info "${relay_domain} 已解析到本转发机。"
    else
      warn "${relay_domain} 的解析结果（$(tr '\n' ' ' <<<"$resolved")）不包含本转发机公网地址（${ip4:-无 IPv4} ${ip6:-无 IPv6}）；若首次签发证书请先指向本机并保持灰云。"
    fi
    return 0
  fi

  cdn_dom="$(cdn_domain)"

  for domain in "${site_domains[@]}"; do
    resolved="$(resolve_host_ips "$domain")"
    if [[ -z "$resolved" ]]; then
      if domain_is_relayed "$domain"; then
        warn "无法解析 ${domain}；请先将其解析到转发机 $(domain_relay_addr "$domain")，否则转发机启动后落地机 Caddy 仍无法签发证书。"
      else
        warn "无法解析 ${domain}；Caddy 将无法为其申请证书，请先添加 DNS 记录。"
      fi
      continue
    fi

    if domain_is_relayed "$domain"; then
      relay_addr="$(domain_relay_addr "$domain")"
      relay_ips="$(resolve_host_ips "$relay_addr")"
      is_relay="false"
      if [[ -n "$relay_ips" ]]; then
        while IFS= read -r rip; do
          [[ -n "$rip" ]] || continue
          if grep -qxF "$rip" <<<"$resolved"; then
            is_relay="true"
            break
          fi
        done <<<"$relay_ips"
      fi
      if [[ "$cdn_mode" != "none" && "$domain" == "$cdn_dom" ]]; then
        if [[ "$is_relay" == "true" ]]; then
          info "${domain} 当前指向转发机 ${relay_addr}（灰云），适合首次签发证书；证书就绪后再切换为橙云。"
        else
          warn "${domain} 当前未解析到转发机 ${relay_addr}（可能已开橙云或尚未生效）；首次签发证书前请先指向转发机并保持灰云。"
        fi
      elif [[ "$is_relay" == "true" ]]; then
        info "${domain} 已解析到转发机 ${relay_addr}。"
      else
        warn "${domain} 由转发机 ${relay_addr} 承接，但当前解析结果（$(tr '\n' ' ' <<<"$resolved")）未指向该转发机；请将 DNS 指向 ${relay_addr} 并保持灰云。"
      fi
      continue
    fi

    is_local="false"
    if { [[ -n "$ip4" ]] && grep -qxF "$ip4" <<<"$resolved"; } ||
      { [[ -n "$ip6" ]] && grep -qxF "$ip6" <<<"$resolved"; }; then
      is_local="true"
    fi

    if [[ "$cdn_mode" != "none" && "$domain" == "$cdn_dom" ]]; then
      if [[ "$is_local" == "true" ]]; then
        info "${domain} 当前直连本机（灰云），适合首次签发证书；安装完成后再切换为橙云。"
      else
        warn "${domain} 当前未解析到本机（可能已开橙云）；若 Caddy 尚未为它签发过证书，首次签发可能失败，建议先切回灰云再运行。"
      fi
    elif [[ "$is_local" == "true" ]]; then
      info "${domain} 已解析到本机。"
    elif [[ "$cdn_mode" == "up" || "$cdn_mode" == "down" ]]; then
      warn "${domain} 是直连的域名，但解析结果（$(tr '\n' ' ' <<<"$resolved")）不包含本机公网地址（${ip4:-无 IPv4} ${ip6:-无 IPv6}）；请确认它保持灰云并指向本机。"
    else
      warn "${domain} 的解析结果（$(tr '\n' ' ' <<<"$resolved")）不包含本机公网地址（${ip4:-无 IPv4} ${ip6:-无 IPv6}）；若未使用 CDN，证书申请会失败。"
    fi

    [[ "$mode" == "hybrid" ]] || continue
    if [[ "$domain" == "$up_domain" ]]; then
      if grep -qv ':' <<<"$resolved"; then
        warn "${domain} 存在 A 记录；hybrid 方案的上行域名应当只配 AAAA，否则上行可能改走 IPv4。"
      fi
      if [[ -z "$ip6" ]] || ! grep -qxF "$ip6" <<<"$resolved"; then
        warn "${domain} 没有解析到本机公网 IPv6（${ip6:-未检测到}）；上行将无法直连。"
      fi
    elif [[ -n "$ip6" ]] && grep -qxF "$ip6" <<<"$resolved"; then
      warn "${domain} 存在指向本机的 AAAA 记录；hybrid 方案的下行域名应当只配 A，让 Cloudflare 经 IPv4 回源。"
    fi
  done
}

# 同时检测已有 Xray 配置、Caddy 配置与非空站点目录，避免遗漏第二个覆写风险。
detect_existing_configs() {
  local existing_configs=() domain dir

  existing_xray="false"
  if [[ -d "$CONFIG_DIR" ]]; then
    shopt -s nullglob
    existing_configs=("${CONFIG_DIR}"/*.json)
    shopt -u nullglob
    if ((${#existing_configs[@]} > 0)); then
      existing_xray="true"
    fi
  fi

  existing_caddy="none"
  if [[ -s "$CADDY_FILE" ]]; then
    if grep -qF "$CADDY_MARK" "$CADDY_FILE"; then
      existing_caddy="managed"
    else
      existing_caddy="unmanaged"
    fi
  fi

  existing_haproxy="none"
  if [[ -s "$HAPROXY_FILE" ]]; then
    if grep -qF "$HAPROXY_MARK" "$HAPROXY_FILE"; then
      existing_haproxy="managed"
    else
      existing_haproxy="unmanaged"
    fi
  fi

  existing_realm="none"
  if [[ -s "$REALM_FILE" ]]; then
    if grep -qF "$REALM_MARK" "$REALM_FILE"; then
      existing_realm="managed"
    else
      existing_realm="unmanaged"
    fi
  fi

  non_empty_site_dirs=()
  if [[ "$mode" == "xhttp" || "$mode" == "hybrid" ]]; then
    for domain in "${site_domains[@]}"; do
      dir="${SITE_ROOT}/${domain}"
      if [[ -d "$dir" ]] && [[ -n "$(ls -A "$dir" 2>/dev/null || true)" ]]; then
        non_empty_site_dirs+=("$dir")
      fi
    done
  fi
}

# 用法：check_port_preflight <tcp|udp> <端口> <允许占用的进程名>...
# 仅收集阻断项，不直接退出，便于一次性报告所有问题。
check_port_preflight() {
  local proto="$1" port="$2"
  shift 2
  local ss_flag="-ltnp" proto_label="TCP"
  local listeners line proc allowed

  if [[ "$proto" == "udp" ]]; then
    ss_flag="-lunp"
    proto_label="UDP"
  fi

  command -v ss >/dev/null 2>&1 || return 0
  listeners="$(ss -H "$ss_flag" "sport = :${port}" 2>/dev/null || true)"
  [[ -z "$listeners" ]] && return 0

  while IFS= read -r line; do
    allowed="false"
    for proc in "$@"; do
      if [[ "$line" == *"\"${proc}\""* ]]; then
        allowed="true"
        break
      fi
    done
    if [[ "$allowed" != "true" ]]; then
      preflight_blockers+=("${proto_label} ${port} 已被其他程序占用，请先释放该端口：${line}")
      return 0
    fi
  done <<<"$listeners"
  info "${proto_label} ${port} 当前由可接管的服务占用。"
}

stop_service_hint() {
  local svc="$1"
  if [[ "$init_system" == "systemd" ]]; then
    printf 'systemctl disable --now %s' "$svc"
  else
    printf 'rc-service %s stop && rc-update del %s default' "$svc" "$svc"
  fi
}

check_ports_preflight() {
  local listeners="" listeners80=""

  if ! command -v ss >/dev/null 2>&1; then
    warn "未找到 ss 命令，跳过端口占用预检。"
    return 0
  fi

  if [[ "$mode" == "relay" ]]; then
    listeners="$(ss -H -ltnp "sport = :${PORT}" 2>/dev/null || true)"
    if [[ "$listeners" == *'"xray"'* ]]; then
      preflight_blockers+=("TCP ${PORT} 被 Xray 占用。如不再需要，请先执行：$(stop_service_hint xray)")
    elif [[ "$listeners" == *'"caddy"'* ]]; then
      preflight_blockers+=("TCP ${PORT} 被 Caddy 占用。如不再需要，请先执行：$(stop_service_hint caddy)")
    elif [[ "$listeners" == *'"haproxy"'* ]]; then
      preflight_blockers+=("TCP ${PORT} 被 HAProxy 占用。如不再需要，请先执行：$(stop_service_hint haproxy)")
    else
      check_port_preflight tcp "$PORT" realm
    fi
    if [[ "$relay_udp" == "true" ]]; then
      check_port_preflight udp "$PORT" realm
    fi
    if [[ "$relay_no_http" != "true" ]]; then
      listeners80="$(ss -H -ltnp "sport = :80" 2>/dev/null || true)"
      if [[ "$listeners80" == *'"caddy"'* ]]; then
        preflight_blockers+=("TCP 80 被 Caddy 占用。如不再需要，请先执行：$(stop_service_hint caddy)")
      else
        check_port_preflight tcp 80 realm
      fi
    fi
    return 0
  fi

  if [[ "$mode" == "reality" ]]; then
    listeners="$(ss -H -ltnp "sport = :${PORT}" 2>/dev/null || true)"
    if [[ "$listeners" == *'"haproxy"'* ]]; then
      preflight_blockers+=("TCP ${PORT} 被 HAProxy 占用（可能来自之前安装的 XHTTP + 下行 REALITY 方案）。如不再需要，请先执行：$(stop_service_hint haproxy)")
      return 0
    fi
    if [[ "$listeners" == *'"caddy"'* ]]; then
      preflight_blockers+=("TCP ${PORT} 被 Caddy 占用（可能来自之前安装的 XHTTP / hybrid 方案）。如不再需要，请先执行：$(stop_service_hint caddy)")
      return 0
    fi
    if [[ "$listeners" == *'"realm"'* ]]; then
      preflight_blockers+=("TCP ${PORT} 被 realm 占用（可能来自之前安装的转发机模式）。如不再需要，请先执行：$(stop_service_hint realm)")
      return 0
    fi
    check_port_preflight tcp "$PORT" xray
  elif uses_haproxy; then
    listeners="$(ss -H -ltnp "sport = :${PORT}" 2>/dev/null || true)"
    if [[ "$listeners" == *'"realm"'* ]]; then
      preflight_blockers+=("TCP ${PORT} 被 realm 占用（可能来自之前安装的转发机模式）。如不再需要，请先执行：$(stop_service_hint realm)")
      return 0
    fi
    check_port_preflight tcp "$PORT" xray caddy haproxy
    check_port_preflight tcp 80 caddy
    check_port_preflight tcp "$CADDY_LOCAL_HTTPS_PORT" caddy
    check_port_preflight tcp "$REALITY_LOCAL_PORT" xray
    check_port_preflight tcp "$REALITY_FALLBACK_PORT" xray
    check_port_preflight tcp "$XHTTP_LOCAL_PORT" xray
  else
    listeners="$(ss -H -ltnp "sport = :${PORT}" 2>/dev/null || true)"
    listeners80="$(ss -H -ltnp "sport = :80" 2>/dev/null || true)"
    if [[ "$listeners80" == *'"realm"'* ]]; then
      preflight_blockers+=("TCP 80 被 realm 占用（可能来自之前安装的转发机模式）。如不再需要，请先执行：$(stop_service_hint realm)")
      return 0
    fi
    if origin_uses_local_443_caddy || origin_uses_local_443_reality; then
      if [[ "$listeners" == *'"haproxy"'* ]]; then
        preflight_blockers+=("TCP ${PORT} 被 HAProxy 占用（可能来自之前安装的 XHTTP + 下行 REALITY 方案）。如不再需要，请先执行：$(stop_service_hint haproxy)")
        return 0
      fi
      if [[ "$listeners" == *'"realm"'* ]]; then
        preflight_blockers+=("TCP ${PORT} 被 realm 占用（可能来自之前安装的转发机模式）。如不再需要，请先执行：$(stop_service_hint realm)")
        return 0
      fi
      check_port_preflight tcp "$PORT" xray caddy
      if origin_uses_local_443_caddy && { { ! uses_up_relay && [[ "$up_alpn" == "h3" ]]; } || { [[ "$cdn_mode" != "full" ]] && ! uses_down_reality && ! uses_down_relay && [[ "$down_alpn" == "h3" ]]; }; }; then
        check_port_preflight udp "$PORT" caddy
      fi
    fi
    check_port_preflight tcp 80 caddy
    check_port_preflight tcp "$XHTTP_LOCAL_PORT" xray
    if uses_up_relay; then
      check_port_preflight tcp "$UP_ORIGIN_PORT" caddy
      [[ "$up_alpn" != "h3" ]] || check_port_preflight udp "$UP_ORIGIN_PORT" caddy
    fi
    if uses_down_relay; then
      if uses_down_reality; then
        check_port_preflight tcp "$REALITY_LOCAL_PORT" xray
        check_port_preflight tcp "$REALITY_FALLBACK_PORT" xray
      else
        check_port_preflight tcp "$DOWN_ORIGIN_PORT" caddy
        [[ "$down_alpn" != "h3" ]] || check_port_preflight udp "$DOWN_ORIGIN_PORT" caddy
      fi
    elif origin_uses_local_443_reality; then
      check_port_preflight tcp "$REALITY_FALLBACK_PORT" xray
    fi
  fi
}

check_reality_target_preflight() {
  local http_ver="" target_dom=""

  uses_reality || return 0
  target_dom="$(reality_target_domain)"
  if ! command -v curl >/dev/null 2>&1; then
    reality_target_check="skipped"
    return 0
  fi

  http_ver="$(curl -sI --connect-timeout 5 --max-time 8 --tlsv1.3 --http2 \
    "https://${target_dom}" -o /dev/null -w '%{http_version}' 2>/dev/null || true)"
  if [[ "$http_ver" == "2" ]]; then
    reality_target_check="ok"
    info "目标域名 ${target_dom} 支持 TLS 1.3 和 HTTP/2。"
  else
    reality_target_check="warn"
    warn "未能确认目标域名 ${target_dom} 支持 TLS 1.3 和 HTTP/2（curl 返回 http_version=${http_ver:-失败}）；建议确认域名可用或更换目标站点。"
  fi
}

# 只读预检：不安装软件包、不修改文件、不重启服务。
run_preflight_checks() {
  preflight_blockers=()

  detect_existing_configs
  check_ports_preflight

  if command -v curl >/dev/null 2>&1; then
    probe_public_ips
    if [[ "$mode" == "hybrid" ]]; then
      if [[ -n "$detected_ipv6" ]]; then
        public_ipv6="$detected_ipv6"
        info "本机公网 IPv6：${public_ipv6}"
      else
        preflight_blockers+=("未检测到本机公网 IPv6；hybrid 方案的上行需要 IPv6。请确认服务器已分配公网 IPv6，且 IPv6 出站可用。")
      fi
    fi
    if [[ "$mode" == "reality" ]]; then
      check_reality_target_preflight
    else
      check_domain_dns
      ! uses_down_reality || check_reality_target_preflight
    fi
  else
    if [[ "$check_only" == "true" ]]; then
      if [[ "$mode" == "hybrid" ]]; then
        preflight_blockers+=("未找到 curl，无法检测本机公网 IPv6；请先安装 curl 后重试。")
      else
        warn "未找到 curl，跳过公网 IP、DNS 对比与目标站点预检。"
      fi
    else
      warn "未找到 curl，部分网络检查将在安装基础依赖后执行。"
    fi
  fi

  if [[ "$update_mode" == "true" || "$keep_credentials" == "true" ]]; then
    plan_credentials_and_changes
  fi
}

need_xray_overwrite() {
  [[ "$mode" != "relay" && "$existing_xray" == "true" && "$update_mode" != "true" ]]
}

need_caddy_overwrite() {
  [[ ("$mode" == "xhttp" || "$mode" == "hybrid") && "$existing_caddy" == "unmanaged" ]]
}

need_haproxy_overwrite() {
  uses_haproxy && [[ "$existing_haproxy" == "unmanaged" ]]
}

need_realm_overwrite() {
  [[ "$mode" == "relay" && "$existing_realm" == "unmanaged" ]]
}

print_plan_summary() {
  local out_fd="/dev/stdout"
  [[ "$json_output" != "true" ]] || return 0
  if is_interactive && [[ "$check_only" != "true" ]]; then
    out_fd="/dev/tty"
  fi

  {
    printf '\n========== 配置与预检总览 ==========\n'
    if [[ "$update_mode" == "true" ]]; then
      if [[ "$upgrade_binaries" == "true" ]]; then
        printf '执行操作：同步配置模板并升级程序（--update --upgrade）\n'
      else
        printf '执行操作：同步配置模板（仅更新配置，不升级程序）\n'
      fi
    fi
    printf '安装方案：%s\n' "$mode"
    printf '服务管理器：%s\n' "$init_system"
    if [[ "$mode" == "relay" ]]; then
      if [[ "$relay_no_http" == "true" ]]; then
        printf '转发类型：下行 REALITY（仅转发 TCP %s -> %s）\n' "$PORT" "$(format_host_port "$relay_remote" "$relay_remote_port")"
      else
        if [[ "$relay_udp" == "true" ]]; then
          printf '转发类型：TLS 域名（TCP 80 -> %s，TCP+UDP %s -> %s）\n' \
            "$(format_host_port "$relay_remote" 80)" "$PORT" "$(format_host_port "$relay_remote" "$relay_remote_port")"
        else
          printf '转发类型：TLS 域名（TCP 80 -> %s，TCP %s -> %s）\n' \
            "$(format_host_port "$relay_remote" 80)" "$PORT" "$(format_host_port "$relay_remote" "$relay_remote_port")"
        fi
        [[ -z "$relay_domain" ]] || printf '验证域名：%s\n' "$relay_domain"
      fi
      case "$existing_realm" in
        none) printf '已有 realm 配置：无\n' ;;
        managed) printf '已有 realm 配置：由本脚本生成（将更新）\n' ;;
        unmanaged) printf '已有 realm 配置：存在非本脚本生成的 %s（继续将直接覆盖，不保留备份，原有转发将失效）\n' "$REALM_FILE" ;;
      esac
    elif [[ "$mode" == "reality" ]]; then
      printf 'REALITY 伪装域名：%s\n' "$reality_domain"
      printf '服务器地址：%s\n' "${server_address:-${detected_ipv4:-${detected_ipv6:-安装时自动探测}}}"
      printf '客户端指纹：%s\n' "$fingerprint"
    else
      if [[ "$cdn_mode" == "full" ]]; then
        if uses_up_relay; then
          printf '域名：%s（全程 Cloudflare CDN，经转发机 %s -> 本机隔离端口 %s）\n' "$up_domain" "$up_relay" "$UP_ORIGIN_PORT"
        else
          printf '域名：%s（全程 Cloudflare CDN）\n' "$up_domain"
        fi
      elif [[ "$cdn_mode" == "down" ]]; then
        printf '上行域名：%s（IPv6 直连）\n' "$up_domain"
        printf '下行域名：%s（IPv4 经 Cloudflare）\n' "$down_domain"
      elif uses_down_reality; then
        if uses_up_relay; then
          if [[ "$cdn_mode" == "up" ]]; then
            printf '上行域名：%s（经 Cloudflare CDN -> 转发机 %s -> 本机隔离端口 %s）\n' "$up_domain" "$up_relay" "$UP_ORIGIN_PORT"
          else
            printf '上行域名：%s（经转发机 %s -> 本机隔离端口 %s）\n' "$up_domain" "$up_relay" "$UP_ORIGIN_PORT"
          fi
        elif [[ "$cdn_mode" == "up" ]]; then
          printf '上行域名：%s（经 Cloudflare CDN）\n' "$up_domain"
        else
          printf '上行域名：%s（直连）\n' "$up_domain"
        fi
        if uses_down_relay; then
          printf '下行方式：REALITY（借用 %s，经转发机 %s -> 本机隔离端口 %s，免 HAProxy）\n' "$down_reality" "$down_relay" "$REALITY_LOCAL_PORT"
        elif uses_haproxy; then
          printf '下行方式：REALITY 直连（借用 %s，HAProxy 443 按 SNI 分流）\n' "$down_reality"
          printf '下行直连地址：%s\n' "${server_address:-${detected_ipv4:-${detected_ipv6:-安装时自动探测}}}"
        else
          printf '下行方式：REALITY 直连（借用 %s，Xray 直听 443，免 HAProxy）\n' "$down_reality"
          printf '下行直连地址：%s\n' "${server_address:-${detected_ipv4:-${detected_ipv6:-安装时自动探测}}}"
        fi
      else
        if uses_up_relay; then
          if [[ "$cdn_mode" == "up" ]]; then
            printf '上行域名：%s（经 Cloudflare CDN -> 转发机 %s -> 本机隔离端口 %s）\n' "$up_domain" "$up_relay" "$UP_ORIGIN_PORT"
          else
            printf '上行域名：%s（经转发机 %s -> 本机隔离端口 %s）\n' "$up_domain" "$up_relay" "$UP_ORIGIN_PORT"
          fi
        elif [[ "$cdn_mode" == "up" ]]; then
          printf '上行域名：%s（经 Cloudflare CDN）\n' "$up_domain"
        else
          printf '上行域名：%s（直连）\n' "$up_domain"
        fi
        if uses_down_relay; then
          printf '下行域名：%s（经转发机 %s -> 本机隔离端口 %s）\n' "$down_domain" "$down_relay" "$DOWN_ORIGIN_PORT"
        else
          printf '下行域名：%s（直连）\n' "$down_domain"
        fi
      fi
      if uses_any_relay; then
        printf '落地机回源地址：%s\n' "${origin_address:-${detected_ipv4:-${detected_ipv6:-安装时自动探测}}}"
      fi
      if [[ "$cdn_mode" != "none" ]]; then
        printf 'CDN 连接地址：%s\n' "${cdn_address:-$(cdn_domain)}"
        if [[ "$ech" == "true" ]]; then
          printf 'ECH：启用（%s）\n' "$ech_config"
        else
          printf 'ECH：关闭\n'
        fi
      fi
      printf 'VLESS Encryption + Vision：%s\n' "$vless_enc"
      printf 'XHTTP 混淆：%s\n' "$xpadding_obfs"
      printf 'ALPN：%s\n' "$(alpn_display)"
      printf '客户端指纹：%s\n' "$fingerprint"
    fi

    if [[ "$mode" != "relay" ]]; then
      if [[ "$update_mode" == "true" ]]; then
        if [[ "$client_changed" == "true" ]]; then
          printf '客户端配置影响：存在变更（%s），更新后将重新输出 vless:// 链接\n' "$(join_by '、' "${client_changes[@]}")"
        else
          printf '客户端配置影响：无变化（保留全部现有凭据，旧 vless:// 链接继续有效）\n'
        fi
      elif need_xray_overwrite; then
        if [[ "$keep_credentials" == "true" ]]; then
          printf '已有 Xray 配置：存在（将保留兼容凭据并覆盖配置，不保留备份）\n'
        else
          printf '已有 Xray 配置：存在（继续将直接覆盖，不保留备份，旧链接将失效）\n'
        fi
      else
        printf '已有 Xray 配置：无\n'
      fi
    fi
    if [[ "$mode" == "xhttp" || "$mode" == "hybrid" ]]; then
      case "$existing_caddy" in
        none) printf '已有 Caddy 配置：无\n' ;;
        managed) printf '已有 Caddy 配置：由本脚本生成（将更新）\n' ;;
        unmanaged) printf '已有 Caddy 配置：存在非本脚本生成的 %s（继续将直接覆盖，不保留备份，原有站点将失效）\n' "$CADDY_FILE" ;;
      esac
      if uses_haproxy; then
        case "$existing_haproxy" in
          none) printf '已有 HAProxy 配置：无\n' ;;
          managed) printf '已有 HAProxy 配置：由本脚本生成（将更新）\n' ;;
          unmanaged) printf '已有 HAProxy 配置：存在非本脚本生成的 %s（继续将直接覆盖，不保留备份，原有转发将失效）\n' "$HAPROXY_FILE" ;;
        esac
      fi
      if ((${#non_empty_site_dirs[@]} > 0)); then
        printf '已有非空伪装站目录：%s（脚本不会改动其中内容）\n' "${non_empty_site_dirs[*]}"
      fi
    fi
    printf '====================================\n\n'
  } >"$out_fd"
}

print_check_json() {
  local ok="true"
  local need_x="false" need_c="false" need_h="false" need_r="false"
  local up_p="" down_p=""

  ((${#preflight_blockers[@]} == 0)) || ok="false"
  need_xray_overwrite && need_x="true"
  need_caddy_overwrite && need_c="true"
  need_haproxy_overwrite && need_h="true"
  need_realm_overwrite && need_r="true"

  json_emitted="true"
  printf '{'
  printf '"action":"check",'
  printf '"ok":%s,' "$(json_bool "$ok")"
  if [[ "$update_mode" == "true" ]]; then
    printf '"update":true,'
    printf '"upgrade":%s,' "$(json_bool "$upgrade_binaries")"
    printf '"client_changed":%s,' "$(json_bool "$client_changed")"
    printf '"client_changes":%s,' "$(json_string_array "${client_changes[@]}")"
  fi
  printf '"mode":%s,' "$(json_string "$mode")"
  printf '"init_system":%s,' "$(json_string "$init_system")"
  printf '"config":{'
  if [[ "$mode" == "relay" ]]; then
    printf '"remote":%s,' "$(json_string "$relay_remote")"
    printf '"remote_port":%s,' "$relay_remote_port"
    printf '"port":%s,' "$PORT"
    printf '"domain":%s,' "$(json_nullable_string "$relay_domain")"
    printf '"http":%s,' "$(json_bool "$([[ "$relay_no_http" != "true" ]] && echo true || echo false)")"
    printf '"udp":%s' "$(json_bool "$relay_udp")"
  elif [[ "$mode" == "reality" ]]; then
    printf '"domain":%s,' "$(json_string "$reality_domain")"
    printf '"address":%s,' "$(json_nullable_string "${server_address:-${detected_ipv4:-$detected_ipv6}}")"
    printf '"port":%s,' "$PORT"
    printf '"fingerprint":%s' "$(json_string "$fingerprint")"
  else
    up_p="$(up_origin_port)"
    down_p="$(down_origin_port)"
    printf '"cdn_mode":%s,' "$(json_string "$cdn_mode")"
    printf '"up_domain":%s,' "$(json_string "$up_domain")"
    printf '"down_domain":%s,' "$(json_nullable_string "$down_domain")"
    printf '"down_reality":%s,' "$(json_nullable_string "$down_reality")"
    printf '"up_relay":%s,' "$(json_nullable_string "$up_relay")"
    printf '"down_relay":%s,' "$(json_nullable_string "$down_relay")"
    printf '"origin_address":%s,' "$(json_nullable_string "$(uses_any_relay && printf '%s' "${origin_address:-${detected_ipv4:-$detected_ipv6}}" || true)")"
    printf '"up_origin_port":%s,' "$up_p"
    if [[ -n "$down_p" ]]; then
      printf '"down_origin_port":%s,' "$down_p"
    else
      printf '"down_origin_port":null,'
    fi
    printf '"address":%s,' "$(json_nullable_string "$(uses_down_reality && printf '%s' "${server_address:-${detected_ipv4:-$detected_ipv6}}" || true)")"
    printf '"cdn_address":%s,' "$(json_nullable_string "$cdn_address")"
    printf '"port":%s,' "$PORT"
    printf '"fingerprint":%s,' "$(json_string "$fingerprint")"
    printf '"up_alpn":%s,' "$(json_string "$up_alpn")"
    printf '"down_alpn":%s,' "$(json_string "$down_alpn")"
    printf '"ech":%s,' "$(json_bool "$([[ "$ech" == "true" ]] && echo true || echo false)")"
    printf '"ech_config":%s,' "$(json_nullable_string "$([[ "$ech" == "true" ]] && printf '%s' "$ech_config" || true)")"
    printf '"vless_enc":%s,' "$(json_bool "$([[ "$vless_enc" == "on" ]] && echo true || echo false)")"
    printf '"xpadding_obfs":%s' "$(json_bool "$([[ "$xpadding_obfs" == "on" ]] && echo true || echo false)")"
  fi
  printf '},'
  printf '"detected":{'
  printf '"public_ipv4":%s,' "$(json_nullable_string "$detected_ipv4")"
  printf '"public_ipv6":%s,' "$(json_nullable_string "$detected_ipv6")"
  printf '"reality_target":%s' "$(json_string "$reality_target_check")"
  printf '},'
  printf '"existing":{'
  printf '"xray_config":%s,' "$(json_bool "$existing_xray")"
  printf '"caddy_config":%s,' "$(json_string "$existing_caddy")"
  printf '"haproxy_config":%s,' "$(json_string "$existing_haproxy")"
  printf '"realm_config":%s,' "$(json_string "$existing_realm")"
  printf '"non_empty_site_dirs":%s' "$(json_string_array "${non_empty_site_dirs[@]}")"
  printf '},'
  printf '"overwrite_required":{'
  printf '"xray":%s,' "$(json_bool "$need_x")"
  printf '"caddy":%s,' "$(json_bool "$need_c")"
  printf '"haproxy":%s,' "$(json_bool "$need_h")"
  printf '"realm":%s' "$(json_bool "$need_r")"
  printf '},'
  printf '"blockers":%s,' "$(json_string_array "${preflight_blockers[@]}")"
  printf '"warnings":%s' "$(json_string_array "${collected_warnings[@]}")"
  printf '}\n'
}

join_by() {
  local sep="$1" out="" item
  shift
  for item in "$@"; do
    out+="${out:+$sep}${item}"
  done
  printf '%s' "$out"
}

handle_check_mode() {
  local b
  local -a ov_names=() ov_flags=()

  if [[ "$json_output" == "true" ]]; then
    print_check_json
  else
    print_plan_summary
    if ((${#preflight_blockers[@]} > 0)); then
      for b in "${preflight_blockers[@]}"; do
        printf '\033[1;31m[阻断]\033[0m %s\n' "$b" >&2
      done
      exit 1
    fi
    if need_xray_overwrite; then
      ov_names+=("已有 Xray 配置")
      ov_flags+=("--force-xray")
    fi
    if need_caddy_overwrite; then
      ov_names+=("非本脚本生成的 ${CADDY_FILE}")
      ov_flags+=("--force-caddy")
    fi
    if need_haproxy_overwrite; then
      ov_names+=("非本脚本生成的 ${HAPROXY_FILE}")
      ov_flags+=("--force-haproxy")
    fi
    if need_realm_overwrite; then
      ov_names+=("非本脚本生成的 ${REALM_FILE}")
      ov_flags+=("--force-realm")
    fi
    if ((${#ov_names[@]} > 0)); then
      warn "实际安装将覆盖$(join_by '、' "${ov_names[@]}")（非交互安装需加 --force，或使用 $(join_by ' / ' "${ov_flags[@]}")）。"
    fi
    info "预检完成：未发现阻断项，未对系统做任何修改。"
  fi

  if ((${#preflight_blockers[@]} > 0)); then
    exit 1
  fi
  exit 0
}

confirm_and_authorize_execution() {
  local b missing_xray="false" missing_caddy="false" missing_haproxy="false" missing_realm="false" answer=""
  local -a miss_names=() miss_flags=()

  if ((${#preflight_blockers[@]} > 0)); then
    if [[ "$json_output" == "true" ]]; then
      die "${preflight_blockers[*]}"
    fi
    for b in "${preflight_blockers[@]}"; do
      printf '\033[1;31m[错误]\033[0m %s\n' "$b" >&2
    done
    exit 1
  fi

  if need_xray_overwrite && ! can_overwrite_xray; then
    missing_xray="true"
    miss_names+=("已有 Xray 配置")
    miss_flags+=("--force-xray")
  fi
  if need_caddy_overwrite && ! can_overwrite_caddy; then
    missing_caddy="true"
    miss_names+=("非本脚本生成的 ${CADDY_FILE}")
    miss_flags+=("--force-caddy")
  fi
  if need_haproxy_overwrite && ! can_overwrite_haproxy; then
    missing_haproxy="true"
    miss_names+=("非本脚本生成的 ${HAPROXY_FILE}")
    miss_flags+=("--force-haproxy")
  fi
  if need_realm_overwrite && ! can_overwrite_realm; then
    missing_realm="true"
    miss_names+=("非本脚本生成的 ${REALM_FILE}")
    miss_flags+=("--force-realm")
  fi

  if ! is_interactive; then
    if ((${#miss_names[@]} > 0)); then
      die "存在$(join_by '、' "${miss_names[@]}")；如需覆盖，请添加 --force（或使用 $(join_by ' / ' "${miss_flags[@]}")）。"
    fi
    return 0
  fi

  print_plan_summary

  if [[ "$missing_xray" == "true" || "$missing_caddy" == "true" || "$missing_haproxy" == "true" || "$missing_realm" == "true" ]]; then
    if [[ "$missing_xray" == "true" ]]; then
      if [[ "$keep_credentials" == "true" ]]; then
        warn "即将覆盖已有 Xray 配置（不保留备份），脚本会尽量保留现有兼容凭据。"
      else
        warn "即将直接覆盖已有 Xray 配置（不保留备份），旧导入链接将失效。"
      fi
    fi
    if [[ "$missing_caddy" == "true" ]]; then
      warn "即将直接覆盖非本脚本生成的 ${CADDY_FILE}（不保留备份），其中原有站点将失效。"
    fi
    if [[ "$missing_haproxy" == "true" ]]; then
      warn "即将直接覆盖非本脚本生成的 ${HAPROXY_FILE}（不保留备份），其中原有转发规则将失效。"
    fi
    if [[ "$missing_realm" == "true" ]]; then
      warn "即将直接覆盖非本脚本生成的 ${REALM_FILE}（不保留备份），其中原有转发规则将失效。"
    fi
    prompt_read answer "确认覆盖上述已有配置并继续？[y/N] "
    [[ "$answer" =~ ^[Yy]$ ]] || die "已取消。"
  elif [[ "$update_mode" == "true" ]]; then
    if [[ "$client_changed" == "true" ]]; then
      warn "本次更新包含客户端配置变更（$(join_by '、' "${client_changes[@]}")），完成后需要重新导入新的 vless:// 链接。"
      prompt_read answer "确认执行更新？[y/N] "
      [[ "$answer" =~ ^[Yy]$ ]] || die "已取消。"
    else
      prompt_read answer "确认同步最新配置模板（现有客户端链接不受影响）？[Y/n] "
      [[ -z "$answer" || "$answer" =~ ^[Yy]$ ]] || die "已取消。"
    fi
  else
    prompt_read answer "确认按以上配置开始安装？[Y/n] "
    [[ -z "$answer" || "$answer" =~ ^[Yy]$ ]] || die "已取消。"
  fi
}

# hybrid 的上行固定走 IPv6，没有公网 IPv6 就无法使用。
require_public_ipv6() {
  probe_public_ips
  public_ipv6="$detected_ipv6"
  [[ "$public_ipv6" == *:* ]] ||
    die "未检测到本机公网 IPv6；hybrid 方案的上行需要 IPv6。请确认服务器已分配公网 IPv6，且 IPv6 出站可用。"
}

install_xray() {
  local installer_url="$XRAY_INSTALL_URL_SYSTEMD"

  if [[ "$update_mode" == "true" && "$upgrade_binaries" != "true" && -x "$XRAY_BIN" ]]; then
    info "保留已安装的 Xray（如需升级程序请加 --upgrade）：$("$XRAY_BIN" version 2>/dev/null | head -n 1 || printf '%s' "$XRAY_BIN")"
    return 0
  fi

  [[ "$init_system" == "systemd" ]] || installer_url="$XRAY_INSTALL_URL_OPENRC"
  # BusyBox mktemp（Alpine）要求 XXXXXX 位于模板末尾。
  installer_tmp="$(mktemp /tmp/xray-install.XXXXXX)"
  info "下载并运行适用于 ${init_system} 的 XTLS 官方 Xray 安装脚本……"
  curl -fL --retry 3 --connect-timeout 10 --max-time 120 -o "$installer_tmp" "$installer_url"
  if [[ "$init_system" == "systemd" ]]; then
    run_cmd bash "$installer_tmp" install </dev/null
  else
    run_cmd ash "$installer_tmp" </dev/null
  fi
  [[ -x "$XRAY_BIN" ]] || die "Xray 安装失败：未找到 ${XRAY_BIN}。"
}

install_caddy() {
  if command -v caddy >/dev/null 2>&1; then
    info "检测到已安装 Caddy：$(caddy version 2>/dev/null | head -n 1)"
    return 0
  fi

  info "安装 Caddy……"
  if command -v apk >/dev/null 2>&1; then
    run_cmd apk add --no-cache caddy caddy-openrc </dev/null
  elif command -v apt-get >/dev/null 2>&1; then
    apt_update
    apt_install gnupg ca-certificates curl
    curl -fsSL --retry 3 --connect-timeout 10 --max-time 60 "$CADDY_APT_KEY_URL" |
      gpg --batch --yes --dearmor -o "$CADDY_APT_KEYRING"
    curl -fsSL --retry 3 --connect-timeout 10 --max-time 60 -o /etc/apt/sources.list.d/caddy-stable.list "$CADDY_APT_LIST_URL"
    chmod 0644 "$CADDY_APT_KEYRING" /etc/apt/sources.list.d/caddy-stable.list
    apt_update true
    apt_install caddy
  elif command -v dnf >/dev/null 2>&1; then
    if ! dnf copr --help >/dev/null 2>&1; then
      run_cmd dnf install -y 'dnf-command(copr)' </dev/null || run_cmd dnf install -y dnf5-plugins </dev/null
    fi
    run_cmd dnf copr enable -y @caddy/caddy </dev/null
    run_cmd dnf install -y caddy </dev/null
  elif command -v yum >/dev/null 2>&1; then
    run_cmd yum install -y yum-plugin-copr </dev/null
    run_cmd yum copr enable -y @caddy/caddy </dev/null
    run_cmd yum install -y caddy </dev/null
  elif command -v zypper >/dev/null 2>&1; then
    run_cmd zypper --non-interactive install caddy </dev/null
  else
    die "未找到受支持的包管理器，请先手动安装 Caddy。"
  fi
  command -v caddy >/dev/null 2>&1 || die "Caddy 安装失败：未找到 caddy 命令。"
}

# 官方 Caddy 的 systemd unit 对 network-online.target 有硬依赖（Requires=）。
# 部分 VPS 镜像将 network-online.target 超时设得很短或禁用了 wait-online，
# 会导致开机时 Caddy 因 Result=dependency 被直接放弃启动。
# systemd 的 drop-in 无法清除 Requires=，因此需覆写 /etc/systemd/system/caddy.service。
patch_caddy_unit() {
  local src="" candidate first_line="" dst="/etc/systemd/system/caddy.service"

  [[ "$init_system" == "systemd" ]] || return 0
  [[ ! -L "$dst" ]] || return 0

  systemctl daemon-reload
  src="$(systemctl show caddy.service -p FragmentPath --value 2>/dev/null || true)"
  if [[ -z "$src" || ! -f "$src" ]]; then
    src=""
    for candidate in "$dst" /usr/lib/systemd/system/caddy.service /lib/systemd/system/caddy.service; do
      if [[ -f "$candidate" ]]; then
        src="$candidate"
        break
      fi
    done
  fi
  [[ -n "$src" && -f "$src" ]] || return 0
  grep -qE '^[[:space:]]*Requires[[:space:]]*=([[:space:]]*|.*[[:space:]])network-online\.target([[:space:]]|$)' "$src" || return 0

  info "移除 caddy.service 对 network-online.target 的硬依赖……"
  caddy_unit_tmp="$(mktemp /tmp/caddy-unit.XXXXXX)"
  IFS= read -r first_line <"$src" || true
  {
    if [[ "$first_line" != *"$CADDY_MARK"* ]]; then
      printf '%s: removed Requires=network-online.target\n' "$CADDY_MARK"
    fi
    awk '
      function strip_token(str, tok,    n, i, parts, out) {
        n = split(str, parts, /[ \t]+/)
        out = ""
        for (i = 1; i <= n; i++) {
          if (parts[i] == "" || parts[i] == tok) continue
          out = (out == "" ? parts[i] : out " " parts[i])
        }
        return out
      }
      /^\[/ { in_unit = ($0 ~ /^\[Unit\][ \t]*$/) }
      in_unit && /^[ \t]*Requires[ \t]*=/ {
        val = $0
        sub(/^[ \t]*Requires[ \t]*=/, "", val)
        rest = strip_token(val, "network-online.target")
        if (rest != "") print "Requires=" rest
        next
      }
      in_unit && /^[ \t]*After[ \t]*=/ {
        val = $0
        sub(/^[ \t]*After[ \t]*=/, "", val)
        rest = strip_token(val, "network-online.target")
        if (rest == "") rest = "network.target"
        print "After=" rest
        next
      }
      { print }
    ' "$src"
  } >"$caddy_unit_tmp"

  install -d -m 0755 "$(dirname "$dst")"
  install -m 0644 "$caddy_unit_tmp" "$dst"
  systemctl daemon-reload
}

install_haproxy() {
  if command -v haproxy >/dev/null 2>&1; then
    info "检测到已安装 HAProxy：$(haproxy -v 2>/dev/null | head -n 1)"
    return 0
  fi

  info "安装 HAProxy……"
  if command -v apk >/dev/null 2>&1; then
    run_cmd apk add --no-cache haproxy haproxy-openrc </dev/null
  elif command -v apt-get >/dev/null 2>&1; then
    apt_update
    apt_install haproxy
  elif command -v dnf >/dev/null 2>&1; then
    run_cmd dnf install -y haproxy </dev/null
  elif command -v yum >/dev/null 2>&1; then
    run_cmd yum install -y haproxy </dev/null
  elif command -v zypper >/dev/null 2>&1; then
    run_cmd zypper --non-interactive install haproxy </dev/null
  else
    die "未找到受支持的包管理器，请先手动安装 HAProxy。"
  fi
  command -v haproxy >/dev/null 2>&1 || die "HAProxy 安装失败：未找到 haproxy 命令。"
}

configure_selinux_haproxy() {
  if command -v getenforce >/dev/null 2>&1 &&
    [[ "$(getenforce 2>/dev/null || true)" == "Enforcing" ]]; then
    if command -v setsebool >/dev/null 2>&1; then
      info "检测到 SELinux Enforcing，放行 HAProxy 连接本机后端端口……"
      run_cmd setsebool -P haproxy_connect_any 1 ||
        warn "未能设置 SELinux 布尔值 haproxy_connect_any；若 HAProxy 无法转发至本机 ${CADDY_LOCAL_HTTPS_PORT}/${REALITY_LOCAL_PORT}，请手动执行：setsebool -P haproxy_connect_any 1"
    else
      warn "检测到 SELinux Enforcing 且未找到 setsebool；请确认 SELinux 允许 HAProxy 连接本机端口 ${CADDY_LOCAL_HTTPS_PORT} 和 ${REALITY_LOCAL_PORT}。"
    fi
  fi
}

install_realm() {
  local arch realm_arch archive_url bin_path

  if [[ -x "$REALM_BIN" && "$upgrade_binaries" != "true" ]]; then
    if [[ "$update_mode" == "true" ]]; then
      info "保留已安装的 realm（如需升级程序请加 --upgrade）：$("$REALM_BIN" -v 2>/dev/null | head -n 1 || printf '%s' "$REALM_BIN")"
    else
      info "检测到已安装 realm：$("$REALM_BIN" -v 2>/dev/null | head -n 1 || printf '%s' "$REALM_BIN")"
    fi
    return 0
  fi

  arch="$(uname -m)"
  case "$arch" in
    x86_64 | amd64) realm_arch="x86_64" ;;
    aarch64 | arm64) realm_arch="aarch64" ;;
    *) die "不支持的 CPU 架构：${arch}（realm 自动安装支持 x86_64 与 aarch64）" ;;
  esac

  realm_tmp_dir="$(mktemp -d /tmp/realm-install.XXXXXX)"
  archive_url="${REALM_RELEASE_BASE}/realm-${realm_arch}-unknown-linux-musl.tar.gz"
  info "下载并安装 realm（${realm_arch} musl 静态版）……"
  curl -fL --retry 3 --connect-timeout 10 --max-time 180 -o "${realm_tmp_dir}/realm.tar.gz" "$archive_url"
  tar -xzf "${realm_tmp_dir}/realm.tar.gz" -C "$realm_tmp_dir"
  bin_path="$(find "$realm_tmp_dir" -type f -name realm | head -n 1 || true)"
  [[ -n "$bin_path" && -f "$bin_path" ]] || die "realm 解压失败：未找到 realm 可执行文件。"

  install -d -m 0755 "$(dirname "$REALM_BIN")"
  install -m 0755 "$bin_path" "$REALM_BIN"
  "$REALM_BIN" -v >/dev/null 2>&1 || die "realm 安装失败：无法运行 ${REALM_BIN}。"
}

write_realm_config() {
  local realm_cfg_tmp remote_main remote_http has_v6="false"

  [[ -s /proc/net/if_inet6 ]] && has_v6="true"
  remote_main="$(format_host_port "$relay_remote" "$relay_remote_port")"
  remote_http="$(format_host_port "$relay_remote" 80)"

  install -d -m 0755 "$REALM_DIR"
  [[ -n "$realm_tmp_dir" ]] || realm_tmp_dir="$(mktemp -d /tmp/realm-config.XXXXXX)"
  realm_cfg_tmp="${realm_tmp_dir}/config.toml"

  {
    printf '%s; rerunning the installer overwrites this file.\n' "$REALM_MARK"
    cat <<EOF
[log]
level = "warn"
output = "stderr"

[network]
no_tcp = false
use_udp = false
tcp_timeout = 5
udp_timeout = 60
tcp_keepalive = 15

[[endpoints]]
listen = "0.0.0.0:${PORT}"
remote = "${remote_main}"
EOF
    if [[ "$relay_udp" == "true" ]]; then
      cat <<'EOF'
[endpoints.network]
use_udp = true
EOF
    fi
    if [[ "$has_v6" == "true" ]]; then
      cat <<EOF

[[endpoints]]
listen = "[::]:${PORT}"
remote = "${remote_main}"
[endpoints.network]
ipv6_only = true
EOF
      if [[ "$relay_udp" == "true" ]]; then
        printf 'use_udp = true\n'
      fi
    fi
    if [[ "$relay_no_http" != "true" ]]; then
      cat <<EOF

[[endpoints]]
listen = "0.0.0.0:80"
remote = "${remote_http}"
EOF
      if [[ "$has_v6" == "true" ]]; then
        cat <<EOF

[[endpoints]]
listen = "[::]:80"
remote = "${remote_http}"
[endpoints.network]
ipv6_only = true
EOF
      fi
    fi
  } >"$realm_cfg_tmp"

  install -m 0644 "$realm_cfg_tmp" "$REALM_FILE"
}

write_realm_service() {
  local svc_tmp

  [[ -n "$realm_tmp_dir" ]] || realm_tmp_dir="$(mktemp -d /tmp/realm-service.XXXXXX)"
  if [[ "$init_system" == "systemd" ]]; then
    svc_tmp="${realm_tmp_dir}/realm.service"
    cat >"$svc_tmp" <<EOF
${REALM_MARK}
[Unit]
Description=Realm Network Relay
After=network.target

[Service]
Type=simple
ExecStart=${REALM_BIN} -c ${REALM_FILE}
Restart=on-failure
RestartSec=3
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
EOF
    install -d -m 0755 /etc/systemd/system
    install -m 0644 "$svc_tmp" /etc/systemd/system/realm.service
    systemctl daemon-reload
  else
    svc_tmp="${realm_tmp_dir}/realm.initd"
    cat >"$svc_tmp" <<EOF
#!/sbin/openrc-run
${REALM_MARK}

name="realm"
description="Realm Network Relay"
command="${REALM_BIN}"
command_args="-c ${REALM_FILE}"
command_background="yes"
pidfile="/run/\${RC_SVCNAME}.pid"
rc_ulimit="-n 65535"

depend() {
    need net
    after firewall
}
EOF
    install -d -m 0755 /etc/init.d
    install -m 0755 "$svc_tmp" /etc/init.d/realm
  fi
}

verify_relay() {
  local code deadline last_progress remote_url rc=0

  if command -v ss >/dev/null 2>&1; then
    if ss -H -ltnp "sport = :${PORT}" 2>/dev/null | grep -q '"realm"'; then
      relay_tcp_listening="true"
      info "realm 已在 TCP ${PORT} 监听。"
    else
      relay_tcp_listening="false"
      warn "未检测到 realm 在 TCP ${PORT} 监听，请检查 realm 日志。"
    fi
    if [[ "$relay_udp" == "true" ]]; then
      if ss -H -lunp "sport = :${PORT}" 2>/dev/null | grep -q '"realm"'; then
        relay_udp_listening="true"
        info "realm 已在 UDP ${PORT} 监听（HTTP/3 转发可用）。"
      else
        relay_udp_listening="false"
        warn "未检测到 realm 在 UDP ${PORT} 监听，HTTP/3 转发可能不可用。"
      fi
    fi
  fi

  remote_url="https://$(format_host_port "$relay_remote" "$relay_remote_port")/"
  curl -sS -o /dev/null --connect-timeout 5 --max-time 6 -k "$remote_url" 2>/dev/null || rc=$?
  if ((rc == 6 || rc == 7 || rc == 28)); then
    relay_origin_reachable="failed"
    warn "无法 TCP 连通落地机 $(format_host_port "$relay_remote" "$relay_remote_port")（curl 退出码 ${rc}）；请检查落地机云安全组与防火墙是否已对本转发机 IP 放行该端口。"
  else
    relay_origin_reachable="ok"
    info "已确认可 TCP 连通落地机 $(format_host_port "$relay_remote" "$relay_remote_port")。"
  fi

  [[ -n "$relay_domain" ]] || return 0
  if [[ "$skip_https_check" == "true" ]]; then
    https_status["$relay_domain"]="skipped"
    info "已跳过 HTTPS 证书就绪等待（--skip-https-check）。"
    return 0
  fi

  info "经本转发机等待落地机为 ${relay_domain} 完成 HTTPS 证书签发（最多 90 秒）……"
  deadline=$((SECONDS + 90))
  last_progress="$SECONDS"
  while :; do
    code="$(curl -sS -o /dev/null -w '%{http_code}' --connect-timeout 3 --max-time 5 \
      --resolve "${relay_domain}:${PORT}:127.0.0.1" "https://${relay_domain}/" 2>/dev/null || true)"
    if [[ -n "$code" && "$code" != "000" ]]; then
      https_status["$relay_domain"]="ready"
      info "${relay_domain} 的端到端 HTTPS 转发已可用。"
      return 0
    fi
    ((SECONDS >= deadline)) && break
    if ((SECONDS - last_progress >= 20)); then
      info "仍在等待 ${relay_domain} 证书就绪（剩余约 $((deadline - SECONDS)) 秒）……"
      last_progress="$SECONDS"
    fi
    sleep 5
  done

  https_status["$relay_domain"]="timeout"
  warn "${relay_domain} 经本转发机的 HTTPS 暂不可用；请确认 DNS 已指向本转发机（灰云）、本机 80/443 与落地机 80/${relay_remote_port} 已放行，并查看落地机 Caddy 日志。"
}

download_geodata() {
  if [[ "$update_mode" == "true" && "$upgrade_binaries" != "true" &&
    -s "${ASSET_DIR}/geoip.dat" && -s "${ASSET_DIR}/geosite.dat" ]]; then
    info "保留已有的路由数据（如需立即刷新请加 --upgrade）：${ASSET_DIR}/geoip.dat、geosite.dat"
    return 0
  fi

  asset_tmp_dir="$(mktemp -d /tmp/xray-geodata.XXXXXX)"
  info "下载 Loyalsoldier 路由数据……"
  curl -fL --retry 3 --connect-timeout 10 --max-time 300 -o "${asset_tmp_dir}/geoip.dat" "$GEOIP_URL"
  curl -fL --retry 3 --connect-timeout 10 --max-time 300 -o "${asset_tmp_dir}/geosite.dat" "$GEOSITE_URL"
  [[ -s "${asset_tmp_dir}/geoip.dat" && -s "${asset_tmp_dir}/geosite.dat" ]] ||
    die "路由数据下载不完整。"

  install -d -m 0755 "$ASSET_DIR"
  install -m 0644 "${asset_tmp_dir}/geoip.dat" "${ASSET_DIR}/geoip.dat"
  install -m 0644 "${asset_tmp_dir}/geosite.dat" "${ASSET_DIR}/geosite.dat"
}

random_custom_header() {
  local r1 r2
  local -a hdr_prefixes=(App Asset Client Ctx Device Edge Event Page Req Route Scope Site State Trace Ui View)
  local -a hdr_suffixes=(Check Code Digest Hash Id Key Mark Meta Nonce Ref Seed Sig Stamp Tag Token Ver)

  r1="$(openssl rand -hex 2)"
  r2="$(openssl rand -hex 2)"
  [[ "$r1" =~ ^[0-9a-f]{4}$ && "$r2" =~ ^[0-9a-f]{4}$ ]] || die "XHTTP 随机请求头生成失败。"
  printf 'X-%s-%s' \
    "${hdr_prefixes[$((16#$r1 % ${#hdr_prefixes[@]}))]}" \
    "${hdr_suffixes[$((16#$r2 % ${#hdr_suffixes[@]}))]}"
}

# 纯 POSIX awk JSON 扁平化解析器（兼容 BusyBox awk / mawk / gawk，支持 JSONC 注释），
# 输出形如 "inbounds.0.tag<TAB>xhttp-in" 的键值对行。
flatten_json_file() {
  local file="$1"
  awk '
    { content = content $0 "\n" }
    END {
      len = length(content)
      pos = 1
      depth = 0
      while (pos <= len) {
        while (pos <= len) {
          c = substr(content, pos, 1)
          if (c == " " || c == "\t" || c == "\r" || c == "\n") {
            pos++
            continue
          }
          if (c == "/" && pos < len) {
            nc = substr(content, pos + 1, 1)
            if (nc == "/") {
              pos += 2
              while (pos <= len && substr(content, pos, 1) != "\n") pos++
              continue
            } else if (nc == "*") {
              pos += 2
              while (pos < len && substr(content, pos, 2) != "*/") pos++
              pos += 2
              continue
            }
          }
          break
        }
        if (pos > len) break
        c = substr(content, pos, 1)

        if (c == "{") {
          if (depth > 0 && ctype[depth] == "arr") {
            ckey[depth] = arr_idx[depth] ""
            arr_idx[depth]++
          }
          depth++
          ctype[depth] = "obj"
          ostate[depth] = "key"
          ckey[depth] = ""
          pos++
        } else if (c == "}") {
          if (depth > 0) depth--
          if (depth > 0) {
            if (ctype[depth] == "obj") ostate[depth] = "comma"
            else astate[depth] = "comma"
          }
          pos++
        } else if (c == "[") {
          if (depth > 0 && ctype[depth] == "arr") {
            ckey[depth] = arr_idx[depth] ""
            arr_idx[depth]++
          }
          depth++
          ctype[depth] = "arr"
          arr_idx[depth] = 0
          astate[depth] = "val"
          ckey[depth] = ""
          pos++
        } else if (c == "]") {
          if (depth > 0) depth--
          if (depth > 0) {
            if (ctype[depth] == "obj") ostate[depth] = "comma"
            else astate[depth] = "comma"
          }
          pos++
        } else if (c == ":") {
          if (depth > 0 && ctype[depth] == "obj") ostate[depth] = "val"
          pos++
        } else if (c == ",") {
          if (depth > 0) {
            if (ctype[depth] == "obj") ostate[depth] = "key"
            else astate[depth] = "val"
          }
          pos++
        } else if (c == "\"") {
          pos++
          str = ""
          while (pos <= len) {
            ch = substr(content, pos, 1)
            if (ch == "\\") {
              pos++
              esc = substr(content, pos, 1)
              if (esc == "\"" || esc == "\\" || esc == "/") str = str esc
              else if (esc == "n") str = str " "
              else if (esc == "r") str = str ""
              else if (esc == "t") str = str " "
              else str = str esc
              pos++
            } else if (ch == "\"") {
              pos++
              break
            } else {
              str = str ch
              pos++
            }
          }
          if (depth > 0 && ctype[depth] == "obj" && ostate[depth] == "key") {
            ckey[depth] = str
            ostate[depth] = "colon"
          } else {
            if (depth > 0 && ctype[depth] == "arr") {
              ckey[depth] = arr_idx[depth] ""
              arr_idx[depth]++
            }
            p = ""
            for (i = 1; i <= depth; i++) {
              p = (p == "" ? ckey[i] : p "." ckey[i])
            }
            print p "\t" str
            if (depth > 0) {
              if (ctype[depth] == "obj") ostate[depth] = "comma"
              else astate[depth] = "comma"
            }
          }
        } else {
          lit = ""
          while (pos <= len) {
            ch = substr(content, pos, 1)
            if (ch == " " || ch == "\t" || ch == "\r" || ch == "\n" || ch == "," || ch == "}" || ch == "]") break
            lit = lit ch
            pos++
          }
          if (depth > 0 && ctype[depth] == "arr") {
            ckey[depth] = arr_idx[depth] ""
            arr_idx[depth]++
          }
          p = ""
          for (i = 1; i <= depth; i++) {
            p = (p == "" ? ckey[i] : p "." ckey[i])
          }
          print p "\t" lit
          if (depth > 0) {
            if (ctype[depth] == "obj") ostate[depth] = "comma"
            else astate[depth] = "comma"
          }
        }
      }
    }
  ' "$file"
}

inspect_existing_xray_config() {
  local key val idx vless_idx="" xhttp_idx="" rdown_idx=""
  local -A jmap=()

  [[ "$cfg_inspected" != "true" ]] || return 0
  cfg_inspected="true"

  cfg_uuid=""
  cfg_vless_flow=""
  cfg_private_key=""
  cfg_short_id=""
  cfg_reality_sni=""
  cfg_vless_decryption=""
  cfg_xhttp_path=""
  cfg_xpadding_obfs_mode=""
  cfg_xpadding_header=""
  cfg_xsession_header=""
  cfg_xseq_header=""

  [[ -s "$CONFIG_FILE" ]] || return 0

  while IFS=$'\t' read -r key val; do
    [[ -n "$key" ]] || continue
    jmap["$key"]="$val"
    if [[ "$key" =~ ^inbounds\.([0-9]+)\.tag$ ]]; then
      idx="${BASH_REMATCH[1]}"
      case "$val" in
        vless-in) vless_idx="$idx" ;;
        xhttp-in) xhttp_idx="$idx" ;;
        reality-down-in) rdown_idx="$idx" ;;
      esac
    fi
  done < <(flatten_json_file "$CONFIG_FILE")

  if [[ "$mode" == "reality" ]]; then
    if [[ -n "$vless_idx" ]]; then
      cfg_uuid="${jmap["inbounds.${vless_idx}.settings.clients.0.id"]:-}"
      cfg_vless_flow="${jmap["inbounds.${vless_idx}.settings.clients.0.flow"]:-}"
      cfg_private_key="${jmap["inbounds.${vless_idx}.streamSettings.realitySettings.privateKey"]:-}"
      cfg_short_id="${jmap["inbounds.${vless_idx}.streamSettings.realitySettings.shortIds.0"]:-}"
      cfg_reality_sni="${jmap["inbounds.${vless_idx}.streamSettings.realitySettings.serverNames.0"]:-}"
    fi
    if [[ -z "$cfg_uuid" && -n "$xhttp_idx" ]]; then
      cfg_uuid="${jmap["inbounds.${xhttp_idx}.settings.clients.0.id"]:-}"
    fi
    if [[ -z "$cfg_private_key" && -n "$rdown_idx" ]]; then
      cfg_private_key="${jmap["inbounds.${rdown_idx}.streamSettings.realitySettings.privateKey"]:-}"
      cfg_short_id="${jmap["inbounds.${rdown_idx}.streamSettings.realitySettings.shortIds.0"]:-}"
      cfg_reality_sni="${jmap["inbounds.${rdown_idx}.streamSettings.realitySettings.serverNames.0"]:-}"
    fi
  else
    if [[ -n "$xhttp_idx" ]]; then
      cfg_uuid="${jmap["inbounds.${xhttp_idx}.settings.clients.0.id"]:-}"
      cfg_vless_flow="${jmap["inbounds.${xhttp_idx}.settings.clients.0.flow"]:-}"
      cfg_vless_decryption="${jmap["inbounds.${xhttp_idx}.settings.decryption"]:-}"
      cfg_xhttp_path="${jmap["inbounds.${xhttp_idx}.streamSettings.xhttpSettings.path"]:-}"
      cfg_xpadding_obfs_mode="${jmap["inbounds.${xhttp_idx}.streamSettings.xhttpSettings.extra.xPaddingObfsMode"]:-}"
      cfg_xpadding_header="${jmap["inbounds.${xhttp_idx}.streamSettings.xhttpSettings.extra.xPaddingHeader"]:-}"
      cfg_xsession_header="${jmap["inbounds.${xhttp_idx}.streamSettings.xhttpSettings.extra.sessionIDKey"]:-}"
      cfg_xseq_header="${jmap["inbounds.${xhttp_idx}.streamSettings.xhttpSettings.extra.seqKey"]:-}"
    fi
    if [[ -z "$cfg_uuid" && -n "$vless_idx" ]]; then
      cfg_uuid="${jmap["inbounds.${vless_idx}.settings.clients.0.id"]:-}"
    fi
    if [[ -n "$rdown_idx" ]]; then
      cfg_private_key="${jmap["inbounds.${rdown_idx}.streamSettings.realitySettings.privateKey"]:-}"
      cfg_short_id="${jmap["inbounds.${rdown_idx}.streamSettings.realitySettings.shortIds.0"]:-}"
      cfg_reality_sni="${jmap["inbounds.${rdown_idx}.streamSettings.realitySettings.serverNames.0"]:-}"
    elif [[ -n "$vless_idx" ]]; then
      cfg_private_key="${jmap["inbounds.${vless_idx}.streamSettings.realitySettings.privateKey"]:-}"
      cfg_short_id="${jmap["inbounds.${vless_idx}.streamSettings.realitySettings.shortIds.0"]:-}"
      cfg_reality_sni="${jmap["inbounds.${vless_idx}.streamSettings.realitySettings.serverNames.0"]:-}"
    fi
  fi
}

derive_public_key_from_private() {
  local priv="$1" key_output pub=""
  [[ -n "$priv" && -x "$XRAY_BIN" ]] || return 1
  key_output="$("$XRAY_BIN" x25519 -i "$priv" 2>/dev/null || true)"
  pub="$(awk -F': *' 'tolower($1) ~ /(password|public)/ {print $2; exit}' <<<"$key_output" | tr -d '\r\n')"
  [[ -n "$pub" ]] || return 1
  printf '%s' "$pub"
}

derive_vless_encryption_from_decryption() {
  local dec="$1" n key_part pub_part="" key_output="" out="" i
  local -a parts=()

  [[ -n "$dec" && "$dec" != "none" && -x "$XRAY_BIN" ]] || return 1
  IFS='.' read -r -a parts <<<"$dec"
  n="${#parts[@]}"
  ((n >= 4)) || return 1
  [[ "${parts[0]}" == "mlkem768x25519plus" ]] || return 1
  case "${parts[1]}" in
    native | xorpub | random) ;;
    *) return 1 ;;
  esac
  [[ "${parts[2]}" =~ ^[0-9]+s$ ]] || return 1

  key_part="${parts[$((n - 1))]}"
  if [[ "$key_part" =~ ^[A-Za-z0-9_-]{43}$ ]]; then
    pub_part="$(derive_public_key_from_private "$key_part" || true)"
    [[ "$pub_part" =~ ^[A-Za-z0-9_-]{43}$ ]] || return 1
  elif [[ "$key_part" =~ ^[A-Za-z0-9_-]{86}$ ]]; then
    key_output="$("$XRAY_BIN" mlkem768 -i "$key_part" 2>/dev/null || true)"
    pub_part="$(awk -F': *' 'tolower($1) ~ /^client$/ {print $2; exit}' <<<"$key_output" | tr -d '\r\n')"
    [[ -n "$pub_part" ]] || return 1
  else
    return 1
  fi

  out="${parts[0]}.${parts[1]}.0rtt"
  for ((i = 3; i < n - 1; i++)); do
    out+=".${parts[i]}"
  done
  out+=".${pub_part}"
  printf '%s' "$out"
}

record_client_change() {
  local item="$1" existing
  for existing in "${client_changes[@]}"; do
    [[ "$existing" != "$item" ]] || return 0
  done
  client_changes+=("$item")
  client_changed="true"
}

# 规划凭据复用/重建策略，并计算与既有客户端配置相比是否存在破坏性变更。
# 本函数只读，可在预检阶段与执行前重复调用。
plan_credentials_and_changes() {
  local eff_addr=""

  client_changes=()
  client_changed="false"
  client_changes_planned="true"

  regen_uuid="true"
  regen_reality="true"
  regen_xhttp_path="true"
  regen_xpadding_headers="true"
  regen_vless_enc="true"

  [[ "$mode" != "relay" ]] || return 0

  if [[ "$keep_credentials" == "true" || "$update_mode" == "true" ]]; then
    inspect_existing_xray_config
  fi

  # 1. UUID
  if [[ "$keep_credentials" == "true" && "$rotate_credentials" != "true" ]] &&
    [[ "$cfg_uuid" =~ ^[0-9a-fA-F-]{36}$ ]]; then
    regen_uuid="false"
  elif [[ "$update_mode" == "true" ]]; then
    record_client_change "uuid"
  fi

  # 2. REALITY 密钥与 Short ID
  if uses_reality; then
    if [[ "$keep_credentials" == "true" && "$rotate_credentials" != "true" ]] &&
      [[ -n "$cfg_private_key" && "$cfg_short_id" =~ ^[0-9a-fA-F]{1,16}$ ]]; then
      if [[ ! -x "$XRAY_BIN" ]] || derive_public_key_from_private "$cfg_private_key" >/dev/null 2>&1; then
        regen_reality="false"
      elif [[ "$update_mode" == "true" ]]; then
        record_client_change "reality_keys"
      fi
    elif [[ "$update_mode" == "true" ]]; then
      record_client_change "reality_keys"
    fi
  else
    regen_reality="false"
  fi

  # 3. XHTTP 路径
  if [[ "$mode" != "reality" ]]; then
    if [[ "$keep_credentials" == "true" && "$rotate_credentials" != "true" ]] &&
      [[ "$update_mode" != "true" || "${state_xhttp_path_rev:-0}" == "$XHTTP_PATH_REV" ]] &&
      [[ "$cfg_xhttp_path" == /* && ${#cfg_xhttp_path} -ge 2 ]]; then
      regen_xhttp_path="false"
    elif [[ "$update_mode" == "true" ]]; then
      record_client_change "xhttp_path"
    fi
  else
    regen_xhttp_path="false"
  fi

  # 4. XHTTP Padding / Session / Seq 混淆头
  if [[ "$mode" != "reality" && "$xpadding_obfs" == "on" ]]; then
    if [[ "$keep_credentials" == "true" && "$rotate_credentials" != "true" ]] &&
      [[ "$update_mode" != "true" || "${state_xhttp_obfs_rev:-0}" == "$XHTTP_OBFS_REV" ]] &&
      [[ "$cfg_xpadding_obfs_mode" == "true" &&
        -n "$cfg_xpadding_header" && -n "$cfg_xsession_header" && -n "$cfg_xseq_header" &&
        "$cfg_xpadding_header" != "$cfg_xsession_header" &&
        "$cfg_xpadding_header" != "$cfg_xseq_header" &&
        "$cfg_xsession_header" != "$cfg_xseq_header" ]]; then
      regen_xpadding_headers="false"
    elif [[ "$update_mode" == "true" ]]; then
      record_client_change "xpadding_headers"
    fi
  else
    regen_xpadding_headers="false"
  fi

  # 5. VLESS Encryption
  if [[ "$vless_enc" == "on" ]]; then
    if [[ "$keep_credentials" == "true" && "$rotate_credentials" != "true" ]] &&
      [[ "$update_mode" != "true" || "${state_vless_enc_rev:-0}" == "$VLESS_ENC_REV" ]] &&
      [[ -n "$cfg_vless_decryption" && "$cfg_vless_decryption" != "none" ]]; then
      regen_vless_enc="false"
    elif [[ "$update_mode" == "true" ]]; then
      record_client_change "vless_encryption"
    fi
  else
    regen_vless_enc="false"
  fi

  # 6. 拓扑与客户端可见参数差异（仅 --update 模式对比保存的状态）
  if [[ "$update_mode" == "true" ]]; then
    if [[ "$mode" == "reality" ]]; then
      if [[ "$reality_domain" != "$state_reality_domain" ]] ||
        [[ -n "$cfg_reality_sni" && "$reality_domain" != "$cfg_reality_sni" ]]; then
        record_client_change "sni"
      fi
      eff_addr="${server_address:-${detected_ipv4:-$detected_ipv6}}"
      if [[ -n "$state_server_address" && -n "$eff_addr" && "$eff_addr" != "$state_server_address" ]]; then
        record_client_change "server_address"
      fi
      if [[ "$fingerprint" != "${state_fingerprint:-chrome}" ]]; then
        record_client_change "fingerprint"
      fi
    else
      [[ "$cdn_mode" == "$state_cdn_mode" ]] || record_client_change "cdn_mode"
      [[ "$up_domain" == "$state_up_domain" ]] || record_client_change "up_domain"
      [[ "$down_domain" == "$state_down_domain" ]] || record_client_change "down_domain"
      [[ "$down_reality" == "$state_down_reality" ]] || record_client_change "down_reality"
      if uses_down_reality; then
        eff_addr="${server_address:-${detected_ipv4:-$detected_ipv6}}"
        if [[ -n "$state_server_address" && -n "$eff_addr" && "$eff_addr" != "$state_server_address" ]]; then
          record_client_change "server_address"
        fi
        if [[ -n "$cfg_reality_sni" && "$down_reality" != "$cfg_reality_sni" ]]; then
          record_client_change "down_reality"
        fi
      fi
      if [[ "$cdn_mode" != "none" ]]; then
        [[ "$cdn_address" == "$state_cdn_address" ]] || record_client_change "cdn_address"
        [[ "${ech:-false}" == "${state_ech:-false}" ]] || record_client_change "ech"
        if [[ "$ech" == "true" && "$ech_config" != "${state_ech_config:-$DEFAULT_ECH_CONFIG}" ]]; then
          record_client_change "ech_config"
        fi
      fi
      if [[ "$vless_enc" != "${state_vless_enc:-off}" ]] ||
        [[ "$vless_enc" == "off" && -n "$cfg_vless_decryption" && "$cfg_vless_decryption" != "none" ]]; then
        record_client_change "vless_enc"
      fi
      if [[ "$xpadding_obfs" != "${state_xpadding_obfs:-on}" ]] ||
        [[ "$xpadding_obfs" == "off" && "$cfg_xpadding_obfs_mode" == "true" ]]; then
        record_client_change "xpadding_obfs"
      fi
      [[ "$up_alpn" == "${state_up_alpn:-h2}" ]] || record_client_change "up_alpn"
      if [[ "$cdn_mode" != "full" ]] && ! uses_down_reality; then
        [[ "$down_alpn" == "${state_down_alpn:-h2}" ]] || record_client_change "down_alpn"
      fi
      [[ "$fingerprint" == "${state_fingerprint:-chrome}" ]] || record_client_change "fingerprint"
    fi

    # 若已有其他客户端变更需要重新输出链接，但现有非标准 decryption 无法反推客户端 encryption，
    # 则一并轮换 VLESS Encryption 以确保新输出的 vless:// 链接可用。
    if [[ "$client_changed" == "true" && "$vless_enc" == "on" && "$regen_vless_enc" == "false" && -x "$XRAY_BIN" ]]; then
      if ! derive_vless_encryption_from_decryption "$cfg_vless_decryption" >/dev/null 2>&1; then
        regen_vless_enc="true"
        record_client_change "vless_encryption"
      fi
    fi
  fi
}

generate_credentials() {
  local key_output derived=""
  local -a kept_items=() new_items=()

  plan_credentials_and_changes

  # 1. UUID
  if [[ "$regen_uuid" == "false" ]]; then
    uuid="$cfg_uuid"
    kept_items+=("UUID")
  else
    uuid="$("$XRAY_BIN" uuid | tr -d '\r\n')"
    [[ "$uuid" =~ ^[0-9a-fA-F-]{36}$ ]] || die "UUID 生成失败。"
    new_items+=("UUID")
  fi

  # 2. REALITY 密钥与 Short ID
  if uses_reality; then
    if [[ "$regen_reality" == "false" ]]; then
      derived="$(derive_public_key_from_private "$cfg_private_key" || true)"
      if [[ -n "$derived" ]]; then
        private_key="$cfg_private_key"
        public_key="$derived"
        short_id="$cfg_short_id"
        kept_items+=("REALITY 密钥与 Short ID")
      else
        regen_reality="true"
        [[ "$update_mode" != "true" ]] || record_client_change "reality_keys"
      fi
    fi
    if [[ "$regen_reality" == "true" ]]; then
      key_output="$("$XRAY_BIN" x25519)"
      private_key="$(awk -F': *' 'tolower($1) ~ /private/ {print $2; exit}' <<<"$key_output")"
      public_key="$(awk -F': *' 'tolower($1) ~ /(password|public)/ {print $2; exit}' <<<"$key_output")"
      short_id="$(openssl rand -hex 8)"

      [[ -n "$private_key" && -n "$public_key" ]] || die "REALITY X25519 密钥生成失败。"
      [[ "$short_id" =~ ^[0-9a-f]{16}$ ]] || die "Short ID 生成失败。"
      new_items+=("REALITY 密钥与 Short ID")
    fi
  fi

  # 3. XHTTP 路径与混淆头
  if [[ "$mode" != "reality" ]]; then
    if [[ "$regen_xhttp_path" == "false" ]]; then
      xhttp_path="$cfg_xhttp_path"
      kept_items+=("XHTTP 路径")
    else
      xhttp_path="/$(openssl rand -hex 8)"
      [[ "$xhttp_path" =~ ^/[0-9a-f]{16}$ ]] || die "XHTTP 路径生成失败。"
      new_items+=("XHTTP 路径")
    fi

    if [[ "$xpadding_obfs" == "on" ]]; then
      if [[ "$regen_xpadding_headers" == "false" ]]; then
        xpadding_header="$cfg_xpadding_header"
        xsession_header="$cfg_xsession_header"
        xseq_header="$cfg_xseq_header"
        kept_items+=("XHTTP 混淆头")
      else
        xpadding_header="$(random_custom_header)"
        xsession_header="$(random_custom_header)"
        while [[ "$xsession_header" == "$xpadding_header" ]]; do
          xsession_header="$(random_custom_header)"
        done
        xseq_header="$(random_custom_header)"
        while [[ "$xseq_header" == "$xpadding_header" || "$xseq_header" == "$xsession_header" ]]; do
          xseq_header="$(random_custom_header)"
        done
        new_items+=("XHTTP 混淆头")
      fi
    else
      xpadding_header=""
      xsession_header=""
      xseq_header=""
    fi
  fi

  # 4. VLESS Encryption
  if [[ "$vless_enc" == "on" ]]; then
    if [[ "$regen_vless_enc" == "false" ]]; then
      vless_decryption="$cfg_vless_decryption"
      derived="$(derive_vless_encryption_from_decryption "$vless_decryption" || true)"
      if [[ -n "$derived" ]]; then
        vless_encryption="$derived"
        kept_items+=("VLESS Encryption 密钥")
      elif [[ "$update_mode" == "true" && "$client_changed" != "true" ]]; then
        # 非标准 decryption 格式无法反推客户端公钥，但无其他变更时保持服务端原样不破坏既有客户端。
        vless_encryption=""
        kept_items+=("VLESS Encryption 密钥（原样保留）")
        warn "现有 VLESS Encryption 配置非默认 X25519 格式，已原样保留服务端 decryption；旧客户端链接继续有效。"
      else
        warn "现有 VLESS Encryption 配置无法反推客户端 encryption 公钥，已重新生成密钥对。"
        regen_vless_enc="true"
        [[ "$update_mode" != "true" ]] || record_client_change "vless_encryption"
      fi
    fi
    if [[ "$regen_vless_enc" == "true" ]]; then
      key_output="$("$XRAY_BIN" vlessenc)"
      # 取 X25519 认证的一对，导入链接更短；临时密钥交换本身已是后量子安全的。
      # xorpub 让经过 CDN 的数据没有固定结构。
      vless_decryption="$(awk '/X25519/ {f = 1} f && /"decryption"/ {print; exit}' <<<"$key_output" | cut -d'"' -f4)"
      vless_encryption="$(awk '/X25519/ {f = 1} f && /"encryption"/ {print; exit}' <<<"$key_output" | cut -d'"' -f4)"
      vless_decryption="${vless_decryption/.native./.xorpub.}"
      vless_encryption="${vless_encryption/.native./.xorpub.}"
      [[ "$vless_decryption" == mlkem768x25519plus.xorpub.* &&
        "$vless_encryption" == mlkem768x25519plus.xorpub.* ]] || die "VLESS Encryption 密钥生成失败。"
      new_items+=("VLESS Encryption 密钥")
    fi
  else
    vless_decryption="none"
    vless_encryption="none"
  fi

  if [[ "$keep_credentials" == "true" || "$update_mode" == "true" ]]; then
    ((${#kept_items[@]} == 0)) || info "已保留现有凭据：$(join_by '、' "${kept_items[@]}")"
    ((${#new_items[@]} == 0)) || info "已新生成凭据：$(join_by '、' "${new_items[@]}")"
  fi
}

reality_fallback_inbound_json() {
  local target_dom="$1"
  cat <<EOF
    {
      "tag": "reality-fallback",
      "listen": "127.0.0.1",
      "port": ${REALITY_FALLBACK_PORT},
      "protocol": "tunnel",
      "settings": {
        "address": "${target_dom}",
        "port": 443,
        "network": "tcp"
      },
      "sniffing": {
        "enabled": true,
        "destOverride": [
          "tls"
        ],
        "routeOnly": true
      }
    }
EOF
}

reality_inbounds_json() {
  cat <<EOF
$(reality_fallback_inbound_json "$reality_domain"),
    {
      "tag": "vless-in",
      "listen": "::",
      "port": ${PORT},
      "protocol": "vless",
      "settings": {
        "clients": [
          {
            "id": "${uuid}",
            "flow": "xtls-rprx-vision"
          }
        ],
        "decryption": "none"
      },
      "streamSettings": {
        "network": "raw",
        "security": "reality",
        "realitySettings": {
          "show": false,
          "target": "127.0.0.1:${REALITY_FALLBACK_PORT}",
          "xver": 0,
          "serverNames": [
            "${reality_domain}"
          ],
          "privateKey": "${private_key}",
          "shortIds": [
            "${short_id}"
          ]
        }
      }
    }
EOF
}

# 下行 REALITY 终结器：
# - 单机 HAProxy 分流时仅监听 127.0.0.1:10443；
# - 下行由远端 realm 转发时监听独立隔离端口 10443（免 HAProxy）；
# - 仅上行远端转发、下行本机 REALITY 时直接监听公网 443（免 HAProxy）。
# 未鉴权流量由 realitySettings.target 回落到目标大站，已鉴权的 XHTTP 下行流通过 fallbacks 汇入 xhttp-in。
reality_down_inbounds_json() {
  local listen_addr="127.0.0.1" listen_port="$REALITY_LOCAL_PORT" listen_any="::"

  [[ -s /proc/net/if_inet6 ]] || listen_any="0.0.0.0"
  if uses_haproxy; then
    listen_addr="127.0.0.1"
    listen_port="$REALITY_LOCAL_PORT"
  elif uses_down_relay; then
    listen_addr="$listen_any"
    listen_port="$REALITY_LOCAL_PORT"
  else
    listen_addr="$listen_any"
    listen_port="$PORT"
  fi

  cat <<EOF
$(reality_fallback_inbound_json "$down_reality"),
    {
      "tag": "reality-down-in",
      "listen": "${listen_addr}",
      "port": ${listen_port},
      "protocol": "vless",
      "settings": {
        "clients": [],
        "decryption": "none",
        "fallbacks": [
          {
            "dest": "127.0.0.1:${XHTTP_LOCAL_PORT}"
          }
        ]
      },
      "streamSettings": {
        "network": "raw",
        "security": "reality",
        "realitySettings": {
          "show": false,
          "target": "127.0.0.1:${REALITY_FALLBACK_PORT}",
          "xver": 0,
          "serverNames": [
            "${down_reality}"
          ],
          "privateKey": "${private_key}",
          "shortIds": [
            "${short_id}"
          ]
        }
      }
    }
EOF
}

reality_routing_rules_json() {
  local target_dom="$1"
  cat <<EOF
      {
        "type": "field",
        "inboundTag": [
          "reality-fallback"
        ],
        "domain": [
          "full:${target_dom}"
        ],
        "outboundTag": "direct"
      },
      {
        "type": "field",
        "inboundTag": [
          "reality-fallback"
        ],
        "outboundTag": "block"
      },
EOF
}

xhttp_inbounds_json() {
  local flow_line="" extra_block=""

  [[ -z "$vless_flow" ]] || flow_line=",
            \"flow\": \"${vless_flow}\""
  # 放进 extra 与客户端保持一致，也避免日后在 xhttpSettings 里新增 extra 字段时覆盖外层配置。
  if [[ "$xpadding_obfs" == "on" ]]; then
    extra_block=",
          \"extra\": {
            \"xPaddingObfsMode\": true,
            \"xPaddingMethod\": \"tokenish\",
            \"xPaddingPlacement\": \"header\",
            \"xPaddingHeader\": \"${xpadding_header}\",
            \"sessionIDPlacement\": \"header\",
            \"sessionIDKey\": \"${xsession_header}\",
            \"seqPlacement\": \"header\",
            \"seqKey\": \"${xseq_header}\"
          }"
  fi
  # Caddy 转发时总会加上 X-Forwarded-Proto，并用自己看到的来源覆盖 X-Forwarded-For；
  # Xray 只监听本机，请求必经 Caddy。据此信任 XFF，日志里记录真实来源，也不会每个请求都报警告。
  cat <<EOF
    {
      "tag": "xhttp-in",
      "listen": "127.0.0.1",
      "port": ${XHTTP_LOCAL_PORT},
      "protocol": "vless",
      "settings": {
        "clients": [
          {
            "id": "${uuid}"${flow_line}
          }
        ],
        "decryption": "${vless_decryption}"
      },
      "streamSettings": {
        "network": "xhttp",
        "xhttpSettings": {
          "path": "${xhttp_path}",
          "mode": "auto"${extra_block}
        },
        "sockopt": {
          "trustedXForwardedFor": ["X-Forwarded-Proto"]
        }
      }
    }
EOF
}

write_config() {
  local old_json inbounds mode_rules=""
  local -a old_configs=()

  if [[ "$mode" == "reality" ]]; then
    inbounds="$(reality_inbounds_json)"
    # 自带开头的换行，没有额外规则时 "rules": [ 后面不会多出空行。
    mode_rules=$'\n'"$(reality_routing_rules_json "$reality_domain")"
  elif uses_down_reality; then
    inbounds="$(xhttp_inbounds_json)"$',\n'"$(reality_down_inbounds_json)"
    mode_rules=$'\n'"$(reality_routing_rules_json "$down_reality")"
  else
    inbounds="$(xhttp_inbounds_json)"
  fi

  install -d -m 0755 "$CONFIG_DIR"
  # BusyBox mktemp 要求 XXXXXX 位于末尾，而 Xray 又依赖 .json 扩展名识别格式。
  config_tmp_dir="$(mktemp -d /tmp/xray-config.XXXXXX)"
  config_tmp="${config_tmp_dir}/config.json"
  cat >"$config_tmp" <<EOF
{
  "log": {
    "loglevel": "info"
  },
  "geodata": {
    "cron": "30 4 * * 1",
    "outbound": "direct",
    "assets": [
      {
        "url": "${GEOIP_URL}",
        "file": "geoip.dat"
      },
      {
        "url": "${GEOSITE_URL}",
        "file": "geosite.dat"
      }
    ]
  },
  "inbounds": [
${inbounds}
  ],
  "outbounds": [
    {
      "tag": "direct",
      "protocol": "freedom"
    },
    {
      "tag": "block",
      "protocol": "freedom",
      "settings": {
        "firewall": [
          {
            "action": "block",
            "delay": 0
          }
        ]
      }
    }
  ],
  "routing": {
    "domainStrategy": "IPIfNonMatch",
    "rules": [${mode_rules}
      {
        "type": "field",
        "domain": [
          "geosite:category-ads-all"
        ],
        "outboundTag": "block"
      },
      {
        "type": "field",
        "domain": [
          "geosite:google",
          "geosite:google-cn"
        ],
        "outboundTag": "direct"
      },
      {
        "type": "field",
        "domain": [
          "geosite:cn"
        ],
        "outboundTag": "block"
      },
      {
        "type": "field",
        "ip": [
          "geoip:cn"
        ],
        "outboundTag": "block"
      }
    ]
  }
}
EOF

  info "校验 Xray 配置……"
  run_cmd "$XRAY_BIN" run -test -config "$config_tmp"

  if [[ "$init_system" == "openrc" ]]; then
    shopt -s nullglob
    old_configs=("${CONFIG_DIR}"/*.json)
    shopt -u nullglob
    for old_json in "${old_configs[@]}"; do
      rm -f -- "$old_json"
    done
  fi
  install -m 0644 "$config_tmp" "$CONFIG_FILE"
}

# 伪装站点留空，由用户（或 agent，见 skills/vless-deploy）自行填充；
# 已存在的目录及其内容保持不动。
prepare_site_dirs() {
  local domain dir

  [[ -d "$SITE_ROOT" ]] || install -d -m 0755 "$SITE_ROOT"
  for domain in "${site_domains[@]}"; do
    dir="${SITE_ROOT}/${domain}"
    if [[ -d "$dir" ]]; then
      info "伪装站点目录已存在，保持原样：${dir}"
    else
      install -d -m 0755 "$dir"
      info "已创建空的伪装站点目录：${dir}"
    fi
  done
}

write_caddy_config() {
  local caddy_tmp validate_output domain d_port d_alpn
  local -a global_lines=()

  install -d -m 0755 "$(dirname "$CADDY_FILE")"
  caddy_tmp_dir="$(mktemp -d /tmp/caddy-config.XXXXXX)"
  caddy_tmp="${caddy_tmp_dir}/Caddyfile"

  if uses_haproxy; then
    global_lines+=("https_port ${CADDY_LOCAL_HTTPS_PORT}")
  else
    if uses_up_relay && [[ "$up_alpn" != "h3" ]]; then
      global_lines+=("servers :${UP_ORIGIN_PORT} {
protocols h1 h2
}")
    fi
    if uses_down_relay && ! uses_down_reality && [[ "$down_alpn" != "h3" ]]; then
      global_lines+=("servers :${DOWN_ORIGIN_PORT} {
protocols h1 h2
}")
    fi
  fi

  {
    printf '%s; rerunning the installer overwrites this file.\n' "$CADDY_MARK"
    if ((${#global_lines[@]} > 0)); then
      printf '{\n'
      local gl
      for gl in "${global_lines[@]}"; do
        printf '%s\n' "$gl"
      done
      printf '}\n\n'
    fi
    cat <<EOF
(xhttp_proxy) {
handle ${xhttp_path}* {
reverse_proxy 127.0.0.1:${XHTTP_LOCAL_PORT} {
flush_interval -1
transport http {
versions h2c
}
}
}
}
EOF
    for domain in "${site_domains[@]}"; do
      if uses_haproxy; then
        # 80 端口公网监听用于 ACME HTTP-01 自动续期，并将 HTTP 跳转回标准 443（而非 :8443）。
        # HTTPS 仅绑定本机 127.0.0.1:8443，由前置 HAProxy 按 SNI 转发。
        cat <<EOF

http://${domain} {
redir https://${domain}{uri} permanent
}

${domain} {
bind 127.0.0.1
import xhttp_proxy
handle {
root * ${SITE_ROOT}/${domain}
file_server
}
}
EOF
      elif domain_is_relayed "$domain"; then
        d_port="$(domain_origin_port "$domain")"
        d_alpn="$(domain_alpn "$domain")"
        # 隔离端口站点仅通过 80 完成 ACME HTTP-01（禁用 TLS-ALPN-01 避免与 443 冲突），
        # 并显式把 HTTP 跳转回标准 443、覆写 Alt-Svc 防止对外泄露内部隔离端口。
        cat <<EOF

http://${domain} {
redir https://${domain}{uri} permanent
}

https://${domain}:${d_port} {
tls {
issuer acme {
disable_tlsalpn_challenge
}
}
EOF
        if [[ "$d_alpn" == "h3" ]]; then
          printf 'header Alt-Svc "h3=\\":%s\\"; ma=2592000"\n' "$PORT"
        fi
        cat <<EOF
import xhttp_proxy
handle {
root * ${SITE_ROOT}/${domain}
file_server
}
}
EOF
      else
        cat <<EOF

${domain} {
import xhttp_proxy
handle {
root * ${SITE_ROOT}/${domain}
file_server
}
}
EOF
      fi
    done
  } >"$caddy_tmp"
  caddy fmt --overwrite "$caddy_tmp" >/dev/null 2>&1 || true

  info "校验 Caddy 配置……"
  if ! validate_output="$(caddy validate --config "$caddy_tmp" --adapter caddyfile 2>&1)"; then
    printf '%s\n' "$validate_output" >&2
    die "Caddy 配置校验失败。"
  fi
  install -m 0644 "$caddy_tmp" "$CADDY_FILE"
}

write_haproxy_config() {
  local haproxy_tmp validate_output

  install -d -m 0755 "$(dirname "$HAPROXY_FILE")"
  haproxy_tmp_dir="$(mktemp -d /tmp/haproxy-config.XXXXXX)"
  haproxy_tmp="${haproxy_tmp_dir}/haproxy.cfg"
  {
    printf '%s; rerunning the installer overwrites this file.\n' "$HAPROXY_MARK"
    printf 'global\n'
    printf '    maxconn 4096\n'
    if id haproxy >/dev/null 2>&1; then
      printf '    user haproxy\n'
      printf '    group haproxy\n'
    fi
    # systemd 下的 haproxy.service 使用 -Ws（master-worker + notify），不能再写 daemon。
    if [[ "$init_system" == "openrc" ]]; then
      printf '    daemon\n'
    fi
    cat <<EOF

defaults
    mode tcp
    option dontlognull
    timeout connect 5s
    timeout client 1h
    timeout server 1h

frontend sni_443
    bind 0.0.0.0:${PORT}
EOF
    if [[ -s /proc/net/if_inet6 ]]; then
      printf '    bind [::]:%s v6only\n' "$PORT"
    fi
    cat <<EOF
    tcp-request inspect-delay 5s
    tcp-request content accept if { req.ssl_hello_type 1 }
    use_backend bk_xray_reality if { req.ssl_sni -i ${down_reality} }
    use_backend bk_caddy if { req.ssl_sni -i ${up_domain} }
    default_backend bk_caddy

backend bk_xray_reality
    server xray_reality 127.0.0.1:${REALITY_LOCAL_PORT}

backend bk_caddy
    server caddy_https 127.0.0.1:${CADDY_LOCAL_HTTPS_PORT}
EOF
  } >"$haproxy_tmp"

  info "校验 HAProxy 配置……"
  if ! validate_output="$(haproxy -c -f "$haproxy_tmp" 2>&1)"; then
    printf '%s\n' "$validate_output" >&2
    die "HAProxy 配置校验失败。"
  fi
  install -m 0644 "$haproxy_tmp" "$HAPROXY_FILE"
}

allow_geodata_updates() {
  local service_user service_group

  if [[ "$init_system" == "systemd" ]]; then
    service_user="$(systemctl show xray.service -p User --value 2>/dev/null || true)"
    [[ -n "$service_user" ]] || service_user="root"
  else
    service_user="nobody"
  fi
  if id "$service_user" >/dev/null 2>&1; then
    service_group="$(id -gn "$service_user")"
    chown "root:${service_group}" "$CONFIG_FILE"
    chmod 0640 "$CONFIG_FILE"
    chown -R "${service_user}:${service_group}" "$ASSET_DIR"
    chmod 0755 "$ASSET_DIR"
    chmod 0644 "${ASSET_DIR}/geoip.dat" "${ASSET_DIR}/geosite.dat"
  else
    warn "无法识别 Xray 服务用户，定时更新 geodata 时可能没有写权限。"
  fi
}

# 用法：open_firewall_ports <端口/协议>...
open_firewall_ports() {
  local rule

  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then
    for rule in "$@"; do
      ufw allow "$rule" >/dev/null
    done
    info "已在 UFW 放行：$*"
  elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
    for rule in "$@"; do
      firewall-cmd --permanent --add-port="$rule" >/dev/null
      firewall-cmd --add-port="$rule" >/dev/null
    done
    info "已在 firewalld 放行：$*"
  else
    warn "未检测到启用中的 UFW/firewalld；请确认云安全组和系统防火墙已放行：$*"
  fi
}

# 用法：open_firewall_port_from <来源IP或域名> <端口> <tcp|udp>
# 将隔离端口仅对指定转发机 IP 放行，避免公网测绘关联。
open_firewall_port_from() {
  local src="$1" port="$2" proto="$3"
  local fw="none" ips ip family
  local -a ip_list=()

  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q '^Status: active'; then
    fw="ufw"
  elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
    fw="firewalld"
  fi

  ips="$(resolve_host_ips "$src")"
  if [[ -n "$ips" ]]; then
    while IFS= read -r ip; do
      [[ -n "$ip" ]] && ip_list+=("$ip")
    done <<<"$ips"
  fi

  if [[ "$fw" == "none" ]]; then
    warn "未检测到启用中的 UFW/firewalld；请在云安全组中将 ${port}/${proto} 仅对转发机 ${src} 放行。"
    return 0
  fi

  if ((${#ip_list[@]} == 0)); then
    warn "无法解析转发机地址 ${src} 的 IP，暂时对全部来源放行 ${port}/${proto}；请在防火墙/云安全组中手动收紧为仅允许该转发机 IP。"
    open_firewall_ports "${port}/${proto}"
    return 0
  fi

  for ip in "${ip_list[@]}"; do
    if [[ "$fw" == "ufw" ]]; then
      ufw allow proto "$proto" from "$ip" to any port "$port" >/dev/null
    else
      family="ipv4"
      [[ "$ip" != *:* ]] || family="ipv6"
      firewall-cmd --permanent --add-rich-rule="rule family=\"${family}\" source address=\"${ip}\" port port=\"${port}\" protocol=\"${proto}\" accept" >/dev/null
      firewall-cmd --add-rich-rule="rule family=\"${family}\" source address=\"${ip}\" port port=\"${port}\" protocol=\"${proto}\" accept" >/dev/null
    fi
  done
  info "已在 ${fw} 仅对 ${ip_list[*]} 放行 ${port}/${proto}"
  if ! is_ip "$src"; then
    warn "转发机 ${src} 使用了域名；防火墙白名单按当前解析 IP（${ip_list[*]}）写入，若转发机 IP 变动请同步更新防火墙规则。"
  fi
}

configure_origin_firewall() {
  local -a public_rules=()

  if ! uses_any_relay; then
    if uses_haproxy; then
      open_firewall_ports 80/tcp "${PORT}/tcp"
    else
      open_firewall_ports 80/tcp "${PORT}/tcp" "${PORT}/udp"
    fi
    return 0
  fi

  # 1. 公网直接入口（若有）
  if origin_uses_local_443_caddy; then
    public_rules+=(80/tcp "${PORT}/tcp")
    if { ! uses_up_relay && [[ "$up_alpn" == "h3" ]]; } ||
      { [[ "$cdn_mode" != "full" ]] && ! uses_down_reality && ! uses_down_relay && [[ "$down_alpn" == "h3" ]]; }; then
      public_rules+=("${PORT}/udp")
    fi
  elif origin_uses_local_443_reality; then
    public_rules+=("${PORT}/tcp")
  fi

  if ((${#public_rules[@]} > 0)); then
    open_firewall_ports "${public_rules[@]}"
  fi

  # 2. 隔离端口白名单（仅对对应转发机 IP 放行）
  if uses_up_relay; then
    if ! origin_uses_local_443_caddy; then
      open_firewall_port_from "$up_relay" 80 tcp
    fi
    open_firewall_port_from "$up_relay" "$UP_ORIGIN_PORT" tcp
    [[ "$up_alpn" != "h3" ]] || open_firewall_port_from "$up_relay" "$UP_ORIGIN_PORT" udp
  fi

  if uses_down_relay; then
    if uses_down_reality; then
      open_firewall_port_from "$down_relay" "$REALITY_LOCAL_PORT" tcp
    else
      if ! origin_uses_local_443_caddy; then
        open_firewall_port_from "$down_relay" 80 tcp
      fi
      open_firewall_port_from "$down_relay" "$DOWN_ORIGIN_PORT" tcp
      [[ "$down_alpn" != "h3" ]] || open_firewall_port_from "$down_relay" "$DOWN_ORIGIN_PORT" udp
    fi
  fi
}

print_origin_firewall_summary() {
  uses_any_relay || return 0

  printf '落地机云安全组 / 防火墙放行清单：\n'
  if origin_uses_local_443_caddy; then
    if { ! uses_up_relay && [[ "$up_alpn" == "h3" ]]; } ||
      { [[ "$cdn_mode" != "full" ]] && ! uses_down_reality && ! uses_down_relay && [[ "$down_alpn" == "h3" ]]; }; then
      printf '  - 全部来源：TCP 80、TCP %s、UDP %s（本机直连 TLS 入口）\n' "$PORT" "$PORT"
    else
      printf '  - 全部来源：TCP 80、TCP %s（本机直连 TLS 入口）\n' "$PORT"
    fi
  elif origin_uses_local_443_reality; then
    printf '  - 全部来源：TCP %s（本机直连下行 REALITY）\n' "$PORT"
  fi
  if uses_up_relay; then
    local up_ports="TCP ${UP_ORIGIN_PORT}"
    [[ "$up_alpn" != "h3" ]] || up_ports+=", UDP ${UP_ORIGIN_PORT}"
    origin_uses_local_443_caddy || up_ports="TCP 80, ${up_ports}"
    printf '  - 仅上行转发机（%s）：%s\n' "$up_relay" "$up_ports"
  fi
  if uses_down_relay; then
    if uses_down_reality; then
      printf '  - 仅下行转发机（%s）：TCP %s\n' "$down_relay" "$REALITY_LOCAL_PORT"
    else
      local down_ports="TCP ${DOWN_ORIGIN_PORT}"
      [[ "$down_alpn" != "h3" ]] || down_ports+=", UDP ${DOWN_ORIGIN_PORT}"
      origin_uses_local_443_caddy || down_ports="TCP 80, ${down_ports}"
      printf '  - 仅下行转发机（%s）：%s\n' "$down_relay" "$down_ports"
    fi
  fi
  printf '\n'
}

# 用法：start_service <服务名>
start_service() {
  local name="$1"

  if [[ "$init_system" == "systemd" ]]; then
    systemctl daemon-reload
    systemctl enable "${name}.service" >/dev/null
    if ! systemctl restart "${name}.service"; then
      if [[ "$(systemctl show "${name}.service" -p Result --value 2>/dev/null || true)" == "dependency" ]]; then
        journalctl -u "${name}.service" -n 20 --no-pager >&2 || true
        systemctl list-units --failed --no-pager >&2 || true
        die "${name}.service 因依赖单元失败（Result=dependency）未能启动，请检查上方失败的依赖单元。"
      fi
      journalctl -u "${name}.service" -n 30 --no-pager >&2 || true
      die "${name} 启动失败，请根据上方日志排查。"
    fi
    systemctl is-active --quiet "${name}.service" || die "${name} 服务未处于运行状态。"
  else
    run_cmd rc-update add "$name" default >/dev/null
    if rc-service "$name" status >/dev/null 2>&1; then
      run_cmd rc-service "$name" restart || die "${name} 重启失败，请运行 rc-service ${name} status 排查。"
    else
      run_cmd rc-service "$name" start || die "${name} 启动失败，请运行 rc-service ${name} status 排查。"
    fi
    rc-service "$name" status >/dev/null 2>&1 || die "${name} 服务未处于运行状态。"
  fi
}

# 首次申请证书可能需要数十秒，这里只提醒、不中断。
# 伪装站点可能还是空目录（返回 404），所以只要求 TLS 握手成功并拿到 HTTP 响应。
# 所有域名合并在同一个 90 秒窗口内轮询，避免双域名 DNS 未就绪时累计阻塞数分钟。
verify_https() {
  local domain code deadline last_progress
  local -a pending=() next_pending=()

  for domain in "${site_domains[@]}"; do
    if [[ "$skip_https_check" == "true" ]]; then
      https_status["$domain"]="skipped"
    elif domain_is_relayed "$domain"; then
      https_status["$domain"]="pending_relay"
    else
      pending+=("$domain")
    fi
  done

  if [[ "$skip_https_check" == "true" ]]; then
    info "已跳过 HTTPS 证书就绪等待（--skip-https-check）。"
  else
    for domain in "${site_domains[@]}"; do
      if domain_is_relayed "$domain"; then
        info "${domain} 由转发机 $(domain_relay_addr "$domain") 承接；待转发机启动 realm 后，落地机 Caddy 将自动完成证书签发。"
      fi
    done

    if ((${#pending[@]} > 0)); then
      info "等待本机直连域名证书就绪（最多 90 秒）：${pending[*]}……"
      deadline=$((SECONDS + 90))
      last_progress="$SECONDS"

      while ((${#pending[@]} > 0)); do
        next_pending=()
        for domain in "${pending[@]}"; do
          code="$(curl -sS -o /dev/null -w '%{http_code}' --connect-timeout 3 --max-time 5 \
            --resolve "${domain}:${PORT}:127.0.0.1" "https://${domain}/" 2>/dev/null || true)"
          if [[ -n "$code" && "$code" != "000" ]]; then
            https_status["$domain"]="ready"
            info "${domain} 的 HTTPS 已可用。"
          else
            next_pending+=("$domain")
          fi
        done
        if ((${#next_pending[@]} == 0)); then
          pending=()
          break
        fi
        pending=("${next_pending[@]}")
        ((SECONDS >= deadline)) && break
        if ((SECONDS - last_progress >= 20)); then
          info "仍在等待证书就绪（剩余约 $((deadline - SECONDS)) 秒）：${pending[*]}……"
          last_progress="$SECONDS"
        fi
        sleep 5
      done

      for domain in "${pending[@]}"; do
        https_status["$domain"]="timeout"
        if [[ "$init_system" == "systemd" ]]; then
          warn "${domain} 的 HTTPS 暂不可用；请检查 DNS 解析、80/443 入站，并查看 journalctl -u caddy -n 50。"
        else
          warn "${domain} 的 HTTPS 暂不可用；请检查 DNS 解析、80/443 入站，并运行 rc-service caddy status 排查。"
        fi
      done
    fi
  fi

  if uses_h3 && command -v ss >/dev/null 2>&1; then
    local -a expected_udp_ports=()
    local uport all_udp_ok="true"
    if origin_uses_local_443_caddy && { { ! uses_up_relay && [[ "$up_alpn" == "h3" ]]; } || { [[ "$cdn_mode" != "full" ]] && ! uses_down_reality && ! uses_down_relay && [[ "$down_alpn" == "h3" ]]; }; }; then
      expected_udp_ports+=("$PORT")
    fi
    if uses_up_relay && [[ "$up_alpn" == "h3" ]]; then
      expected_udp_ports+=("$UP_ORIGIN_PORT")
    fi
    if uses_down_relay && ! uses_down_reality && [[ "$down_alpn" == "h3" ]]; then
      expected_udp_ports+=("$DOWN_ORIGIN_PORT")
    fi

    for uport in "${expected_udp_ports[@]}"; do
      if ss -H -lunp "sport = :${uport}" 2>/dev/null | grep -q '"caddy"'; then
        info "Caddy 已在 UDP ${uport} 监听（HTTP/3 可用）。"
      else
        all_udp_ok="false"
        warn "未检测到 Caddy 在 UDP ${uport} 上监听，ALPN h3 可能无法连通，请检查 Caddy 日志。"
      fi
    done
    if ((${#expected_udp_ports[@]} > 0)); then
      udp_443_listening="$all_udp_ok"
    fi
  fi
}

print_status_hint() {
  local svc
  if [[ "$init_system" == "systemd" ]]; then
    printf '查看状态：systemctl status %s --no-pager\n' "$*"
  else
    printf '查看状态：'
    local first="true"
    for svc in "$@"; do
      [[ "$first" == "true" ]] || printf ' && '
      first="false"
      printf 'rc-service %s status' "$svc"
    done
    printf '\n'
  fi
}

# 用法：xhttp_extra_json <split|split-cdn|split-reality|single>
# split：下行直连下行域名；split-cdn：下行经 CDN 连接下行域名（hybrid），带 Host、可选 ECH，
# 并固定用 IPv4 连接 Cloudflare；split-reality：下行经 REALITY 直连服务器；
# single：上下行同域（仅在启用 Padding 混淆时输出 extra）。
# 服务端只有一个 xhttp-in 入站，启用 Padding 混淆时上行与下行 downloadSettings 都必须带上一致参数。
xhttp_extra_json() {
  local layout="$1" address="$down_domain" tls_extra="" xhttp_extra="" sockopt=""
  local obfs_fields="" top_prefix=""

  if [[ "$xpadding_obfs" == "on" ]]; then
    obfs_fields="\"xPaddingObfsMode\":true,\"xPaddingMethod\":\"tokenish\",\"xPaddingPlacement\":\"header\",\"xPaddingHeader\":\"${xpadding_header}\",\"sessionIDPlacement\":\"header\",\"sessionIDKey\":\"${xsession_header}\",\"seqPlacement\":\"header\",\"seqKey\":\"${xseq_header}\""
    top_prefix="${obfs_fields},"
  fi

  if [[ "$layout" == "single" ]]; then
    [[ -n "$obfs_fields" ]] || return 0
    printf '{%s}' "$obfs_fields"
    return 0
  fi

  if [[ "$layout" == "split-reality" ]]; then
    [[ -z "$obfs_fields" ]] || xhttp_extra=",${obfs_fields}"
    printf '{%s"downloadSettings":{"address":"%s","port":%s,"network":"xhttp","security":"reality","realitySettings":{"serverName":"%s","fingerprint":"%s","publicKey":"%s","shortId":"%s"},"xhttpSettings":{"path":"%s"%s}}}' \
      "$top_prefix" "$server_address" "$PORT" "$down_reality" "$fingerprint" "$public_key" "$short_id" "$xhttp_path" "$xhttp_extra"
    return 0
  fi

  if [[ "$layout" == "split-cdn" ]]; then
    address="${cdn_address:-$down_domain}"
    [[ "$ech" != "true" ]] || tls_extra=",\"echConfigList\":\"${ech_config}\""
    xhttp_extra=",\"host\":\"${down_domain}\""
    sockopt=",\"sockopt\":{\"domainStrategy\":\"UseIPv4\"}"
  fi
  [[ -z "$obfs_fields" ]] || xhttp_extra+=",${obfs_fields}"
  # 显式写出指纹：Xray 系客户端留空时默认 chrome，mihomo 留空时却是原生 Go TLS。
  printf '{%s"downloadSettings":{"address":"%s","port":%s,"network":"xhttp","security":"tls","tlsSettings":{"serverName":"%s","alpn":["%s"],"fingerprint":"%s"%s},"xhttpSettings":{"path":"%s"%s}%s}}' \
    "$top_prefix" "$address" "$PORT" "$down_domain" "$down_alpn" "$fingerprint" "$tls_extra" "$xhttp_path" "$xhttp_extra" "$sockopt"
}

# 用法：xhttp_link <连接地址> <XHTTP 模式> <备注> <split|split-cdn|split-reality|single> [额外查询参数]
# split / split-cdn / split-reality 通过 extra.downloadSettings 拆分下行；single 上下行都走上行域名。
xhttp_link() {
  local address="$1" link_mode="$2" name="$3" layout="$4" extra_query="${5:-}"
  local extra_json="" extra_param="" flow_param=""

  [[ "$address" == *:* ]] && address="[${address}]"
  extra_json="$(xhttp_extra_json "$layout")"
  [[ -z "$extra_json" ]] || extra_param="&extra=$(urlencode "$extra_json")"
  [[ -z "$vless_flow" ]] || flow_param="&flow=${vless_flow}"
  printf 'vless://%s@%s:%s?encryption=%s%s&security=tls&sni=%s%s&alpn=%s&fp=%s&type=xhttp&path=%s&mode=%s%s#%s' \
    "$uuid" "$address" "$PORT" "$(urlencode "$vless_encryption")" "$flow_param" "$up_domain" \
    "$extra_query" "$up_alpn" "$fingerprint" "$(urlencode "$xhttp_path")" "$link_mode" "$extra_param" "$name"
}

# 上行经过 CDN 的链接的额外查询参数：Host 头，以及可选的 ECH。
cdn_query() {
  local query="&host=${up_domain}"

  if [[ "$ech" == "true" ]]; then
    query+="&ech=$(urlencode "$ech_config")"
  fi
  printf '%s' "$query"
}

build_links() {
  local uri_host cdn_host split_layout="split"

  link_types=()
  link_names=()
  link_uris=()

  if [[ "$mode" == "reality" ]]; then
    uri_host="$server_address"
    [[ "$uri_host" == *:* ]] && uri_host="[${uri_host}]"
    link_types+=("reality")
    link_names+=("Xray-REALITY")
    link_uris+=("vless://${uuid}@${uri_host}:${PORT}?encryption=none&security=reality&sni=${reality_domain}&fp=${fingerprint}&pbk=${public_key}&sid=${short_id}&type=tcp&flow=xtls-rprx-vision#Xray-REALITY")
    return 0
  fi

  ! uses_down_reality || split_layout="split-reality"
  cdn_host="${cdn_address:-$up_domain}"
  case "$cdn_mode" in
    none)
      link_types+=("direct")
      link_names+=("Xray-XHTTP")
      link_uris+=("$(xhttp_link "$up_domain" stream-up Xray-XHTTP "$split_layout")")
      ;;
    up)
      link_types+=("direct" "cdn_up" "cdn_full")
      link_names+=("Xray-XHTTP" "Xray-XHTTP-CDN" "Xray-XHTTP-CDN-Full")
      link_uris+=(
        "$(xhttp_link "$up_domain" stream-up Xray-XHTTP "$split_layout")"
        "$(xhttp_link "$cdn_host" packet-up Xray-XHTTP-CDN "$split_layout" "$(cdn_query)")"
        "$(xhttp_link "$cdn_host" packet-up Xray-XHTTP-CDN-Full single "$(cdn_query)")"
      )
      ;;
    full)
      link_types+=("cdn_full")
      link_names+=("Xray-XHTTP-CDN")
      link_uris+=("$(xhttp_link "$cdn_host" packet-up Xray-XHTTP-CDN single "$(cdn_query)")")
      ;;
    down)
      link_types+=("hybrid_main" "hybrid_test")
      link_names+=("Xray-Hybrid" "Xray-Hybrid-Test")
      link_uris+=(
        "$(xhttp_link "$up_domain" stream-up Xray-Hybrid split-cdn)"
        "$(xhttp_link "$up_domain" stream-up Xray-Hybrid-Test split)"
      )
      ;;
  esac
}

build_relay_commands() {
  local cmd udp_flag=""

  relay_cmd_roles=()
  relay_cmd_targets=()
  relay_cmd_ports=()
  relay_cmd_domains=()
  relay_cmd_https=()
  relay_cmd_udps=()
  relay_cmd_strings=()

  uses_any_relay || return 0

  if uses_up_relay; then
    udp_flag=""
    [[ "$up_alpn" != "h3" ]] || udp_flag=" --udp"
    cmd="curl -fsSL ${SCRIPT_RAW_URL} | sudo bash -s -- --non-interactive --mode relay --remote ${origin_address} --remote-port ${UP_ORIGIN_PORT} --domain ${up_domain}${udp_flag}"
    relay_cmd_roles+=("up")
    relay_cmd_targets+=("$up_relay")
    relay_cmd_ports+=("$UP_ORIGIN_PORT")
    relay_cmd_domains+=("$up_domain")
    relay_cmd_https+=("true")
    relay_cmd_udps+=("$([[ "$up_alpn" == "h3" ]] && echo true || echo false)")
    relay_cmd_strings+=("$cmd")
  fi

  if uses_down_relay; then
    if uses_down_reality; then
      cmd="curl -fsSL ${SCRIPT_RAW_URL} | sudo bash -s -- --non-interactive --mode relay --remote ${origin_address} --remote-port ${REALITY_LOCAL_PORT} --no-http"
      relay_cmd_roles+=("down")
      relay_cmd_targets+=("$down_relay")
      relay_cmd_ports+=("$REALITY_LOCAL_PORT")
      relay_cmd_domains+=("")
      relay_cmd_https+=("false")
      relay_cmd_udps+=("false")
      relay_cmd_strings+=("$cmd")
    else
      udp_flag=""
      [[ "$down_alpn" != "h3" ]] || udp_flag=" --udp"
      cmd="curl -fsSL ${SCRIPT_RAW_URL} | sudo bash -s -- --non-interactive --mode relay --remote ${origin_address} --remote-port ${DOWN_ORIGIN_PORT} --domain ${down_domain}${udp_flag}"
      relay_cmd_roles+=("down")
      relay_cmd_targets+=("$down_relay")
      relay_cmd_ports+=("$DOWN_ORIGIN_PORT")
      relay_cmd_domains+=("$down_domain")
      relay_cmd_https+=("true")
      relay_cmd_udps+=("$([[ "$down_alpn" == "h3" ]] && echo true || echo false)")
      relay_cmd_strings+=("$cmd")
    fi
  fi
}

print_install_json() {
  local i first="true" domain up_p="" down_p=""
  local -a site_dir_paths=()

  for domain in "${site_domains[@]}"; do
    site_dir_paths+=("${SITE_ROOT}/${domain}")
  done

  json_emitted="true"
  printf '{'
  printf '"action":%s,' "$(json_string "$(current_action)")"
  printf '"ok":true,'
  if [[ "$update_mode" == "true" ]]; then
    printf '"upgraded":%s,' "$(json_bool "$upgrade_binaries")"
    printf '"client_changed":%s,' "$(json_bool "$client_changed")"
    printf '"client_changes":%s,' "$(json_string_array "${client_changes[@]}")"
  fi
  printf '"mode":%s,' "$(json_string "$mode")"
  printf '"init_system":%s,' "$(json_string "$init_system")"
  printf '"config":{'
  if [[ "$mode" == "relay" ]]; then
    printf '"remote":%s,' "$(json_string "$relay_remote")"
    printf '"remote_port":%s,' "$relay_remote_port"
    printf '"port":%s,' "$PORT"
    printf '"domain":%s,' "$(json_nullable_string "$relay_domain")"
    printf '"http":%s,' "$(json_bool "$([[ "$relay_no_http" != "true" ]] && echo true || echo false)")"
    printf '"udp":%s' "$(json_bool "$relay_udp")"
  elif [[ "$mode" == "reality" ]]; then
    printf '"domain":%s,' "$(json_string "$reality_domain")"
    printf '"address":%s,' "$(json_string "$server_address")"
    printf '"port":%s,' "$PORT"
    printf '"fingerprint":%s' "$(json_string "$fingerprint")"
  else
    up_p="$(up_origin_port)"
    down_p="$(down_origin_port)"
    printf '"cdn_mode":%s,' "$(json_string "$cdn_mode")"
    printf '"up_domain":%s,' "$(json_string "$up_domain")"
    printf '"down_domain":%s,' "$(json_nullable_string "$down_domain")"
    printf '"down_reality":%s,' "$(json_nullable_string "$down_reality")"
    printf '"up_relay":%s,' "$(json_nullable_string "$up_relay")"
    printf '"down_relay":%s,' "$(json_nullable_string "$down_relay")"
    printf '"origin_address":%s,' "$(json_nullable_string "$origin_address")"
    printf '"up_origin_port":%s,' "$up_p"
    if [[ -n "$down_p" ]]; then
      printf '"down_origin_port":%s,' "$down_p"
    else
      printf '"down_origin_port":null,'
    fi
    printf '"address":%s,' "$(json_nullable_string "$(uses_down_reality && printf '%s' "$server_address" || true)")"
    printf '"cdn_address":%s,' "$(json_nullable_string "$cdn_address")"
    printf '"port":%s,' "$PORT"
    printf '"fingerprint":%s,' "$(json_string "$fingerprint")"
    printf '"up_alpn":%s,' "$(json_string "$up_alpn")"
    printf '"down_alpn":%s,' "$(json_string "$down_alpn")"
    printf '"ech":%s,' "$(json_bool "$([[ "$ech" == "true" ]] && echo true || echo false)")"
    printf '"ech_config":%s,' "$(json_nullable_string "$([[ "$ech" == "true" ]] && printf '%s' "$ech_config" || true)")"
    printf '"vless_enc":%s,' "$(json_bool "$([[ "$vless_enc" == "on" ]] && echo true || echo false)")"
    printf '"xpadding_obfs":%s' "$(json_bool "$([[ "$xpadding_obfs" == "on" ]] && echo true || echo false)")"
  fi
  printf '},'

  if [[ "$mode" != "relay" ]]; then
    printf '"credentials":{'
    printf '"uuid":%s,' "$(json_string "$uuid")"
    if [[ "$mode" == "reality" ]]; then
      printf '"public_key":%s,' "$(json_string "$public_key")"
      printf '"short_id":%s,' "$(json_string "$short_id")"
      printf '"sni":%s' "$(json_string "$reality_domain")"
    else
      printf '"xhttp_path":%s,' "$(json_string "$xhttp_path")"
      printf '"xpadding_header":%s,' "$(json_nullable_string "$xpadding_header")"
      printf '"xsession_header":%s,' "$(json_nullable_string "$xsession_header")"
      printf '"xseq_header":%s,' "$(json_nullable_string "$xseq_header")"
      printf '"vless_encryption":%s,' "$(json_nullable_string "$vless_encryption")"
      printf '"vless_flow":%s' "$(json_nullable_string "$vless_flow")"
      if uses_down_reality; then
        printf ',"public_key":%s' "$(json_string "$public_key")"
        printf ',"short_id":%s' "$(json_string "$short_id")"
        printf ',"reality_sni":%s' "$(json_string "$down_reality")"
      fi
    fi
    printf '},'

    printf '"links":['
    first="true"
    for i in "${!link_uris[@]}"; do
      [[ "$first" == "true" ]] || printf ','
      first="false"
      printf '{"type":%s,"name":%s,"uri":%s}' \
        "$(json_string "${link_types[i]}")" \
        "$(json_string "${link_names[i]}")" \
        "$(json_string "${link_uris[i]}")"
    done
    printf '],'

    if uses_any_relay; then
      printf '"relay_commands":['
      first="true"
      for i in "${!relay_cmd_roles[@]}"; do
        [[ "$first" == "true" ]] || printf ','
        first="false"
        printf '{"role":%s,"relay":%s,"remote":%s,"remote_port":%s,"domain":%s,"http":%s,"udp":%s,"command":%s}' \
          "$(json_string "${relay_cmd_roles[i]}")" \
          "$(json_string "${relay_cmd_targets[i]}")" \
          "$(json_string "$origin_address")" \
          "${relay_cmd_ports[i]}" \
          "$(json_nullable_string "${relay_cmd_domains[i]}")" \
          "$(json_bool "${relay_cmd_https[i]}")" \
          "$(json_bool "${relay_cmd_udps[i]}")" \
          "$(json_string "${relay_cmd_strings[i]}")"
      done
      printf '],'
    fi
  fi

  printf '"files":{'
  if [[ "$mode" == "relay" ]]; then
    printf '"realm_binary":%s,' "$(json_string "$REALM_BIN")"
    printf '"realm_config":%s,' "$(json_string "$REALM_FILE")"
    if [[ "$init_system" == "systemd" ]]; then
      printf '"realm_service":"/etc/systemd/system/realm.service",'
    else
      printf '"realm_service":"/etc/init.d/realm",'
    fi
    printf '"state_file":%s' "$(json_string "$(state_file_path)")"
  else
    printf '"xray_config":%s' "$(json_string "$CONFIG_FILE")"
    if [[ "$mode" != "reality" ]]; then
      printf ',"caddy_config":%s' "$(json_string "$CADDY_FILE")"
      if uses_haproxy; then
        printf ',"haproxy_config":%s' "$(json_string "$HAPROXY_FILE")"
      fi
      printf ',"site_dirs":%s' "$(json_string_array "${site_dir_paths[@]}")"
    fi
    printf ',"state_file":%s' "$(json_string "$(state_file_path)")"
  fi
  printf '},'

  printf '"checks":{'
  if [[ "$mode" == "relay" ]]; then
    if [[ "$relay_tcp_listening" == "true" || "$relay_tcp_listening" == "false" ]]; then
      printf '"tcp_443_listening":%s,' "$relay_tcp_listening"
    else
      printf '"tcp_443_listening":null,'
    fi
    if [[ "$relay_udp_listening" == "true" || "$relay_udp_listening" == "false" ]]; then
      printf '"udp_443_listening":%s,' "$relay_udp_listening"
    else
      printf '"udp_443_listening":null,'
    fi
    printf '"origin_reachable":%s' "$(json_string "$relay_origin_reachable")"
    if [[ -n "$relay_domain" ]]; then
      printf ',"https":{%s:%s}' "$(json_string "$relay_domain")" "$(json_string "${https_status[$relay_domain]:-unknown}")"
    fi
  elif [[ "$mode" == "reality" ]]; then
    printf '"reality_tls_ping":%s' "$(json_string "$reality_tls_ping_status")"
  else
    printf '"https":{'
    first="true"
    for domain in "${site_domains[@]}"; do
      [[ "$first" == "true" ]] || printf ','
      first="false"
      printf '%s:%s' "$(json_string "$domain")" "$(json_string "${https_status[$domain]:-unknown}")"
    done
    printf '}'
    if [[ "$udp_443_listening" == "true" || "$udp_443_listening" == "false" ]]; then
      printf ',"udp_443_listening":%s' "$udp_443_listening"
    else
      printf ',"udp_443_listening":null'
    fi
    if uses_down_reality; then
      printf ',"reality_tls_ping":%s' "$(json_string "$reality_tls_ping_status")"
    fi
  fi
  printf '},'

  printf '"warnings":%s' "$(json_string_array "${collected_warnings[@]}")"
  printf '}\n'
}

print_reality_result() {
  if [[ "$json_output" == "true" ]]; then
    print_install_json
    return 0
  fi

  if [[ "$update_mode" == "true" ]]; then
    if [[ "$upgrade_binaries" == "true" ]]; then
      printf '\n\033[1;32m更新完成，Xray 程序与配置模板已同步并正在运行。\033[0m\n\n'
    else
      printf '\n\033[1;32m更新完成，配置模板已同步，Xray 正在运行。\033[0m\n\n'
    fi
    if [[ "$client_changed" != "true" ]]; then
      printf '客户端配置：无变化，现有 vless:// 导入链接继续有效（无需重新导入）。\n\n'
      printf '服务端配置：%s\n' "$CONFIG_FILE"
      print_status_hint xray
      return 0
    fi
    printf '\033[1;33m[提示]\033[0m 客户端配置已变更（%s），请使用以下新链接更新客户端：\n\n' "$(join_by '、' "${client_changes[@]}")"
  else
    printf '\n\033[1;32m安装完成，Xray 正在运行。\033[0m\n\n'
  fi
  printf '服务器地址：%s\n' "$server_address"
  printf '端口：%s\n' "$PORT"
  printf 'UUID：%s\n' "$uuid"
  printf 'REALITY 公钥：%s\n' "$public_key"
  printf 'Short ID：%s\n' "$short_id"
  printf 'SNI：%s\n' "$reality_domain"
  printf '客户端指纹：%s\n\n' "$fingerprint"
  printf '客户端导入链接：\n%s\n\n' "${link_uris[0]}"
  printf '服务端配置：%s\n' "$CONFIG_FILE"
  print_status_hint xray
}

print_cdn_checklist() {
  local cdn_dom i
  cdn_dom="$(cdn_domain)"
  local -a steps=(
    "SSL/TLS 加密模式：Full (strict)（不要用 Flexible，否则会无限重定向）"
    "关闭 Always Use HTTPS（让证书续期的验证请求能到达源站 80 端口）"
    "关闭 Bot Fight Mode，或为路径 ${xhttp_path}* 添加 WAF 跳过规则"
  )

  if [[ "$ech" == "true" ]]; then
    steps+=("确认 SSL/TLS → 边缘证书 中的 Encrypted ClientHello (ECH) 为开启状态（免费套餐默认开启）")
  fi
  if cdn_uses_h3; then
    steps+=("确认 网络（Network）中的 HTTP/3 (with QUIC) 为开启状态（免费套餐默认开启）")
  fi
  case "$cdn_mode" in
    up) steps+=("可选：开启 gRPC 后，可把上行 CDN 链接中的 mode=packet-up 改为 mode=stream-up") ;;
    full) steps+=("可选：开启 gRPC 后，可尝试把链接中的 mode=packet-up 改为 mode=stream-one，减少请求数") ;;
    down) steps+=("${cdn_dom} 只保留 A 记录，不要添加 AAAA（让 Cloudflare 经 IPv4 回源）") ;;
  esac
  steps+=("最后把 ${cdn_dom} 切换为橙云（代理）")

  printf '接下来请在 Cloudflare 后台为 %s 完成：\n' "$cdn_dom"
  for i in "${!steps[@]}"; do
    printf '  %d. %s\n' "$((i + 1))" "${steps[i]}"
  done
  printf '  验证：curl -sI https://%s/ 的响应头中应包含 cf-ray\n' "$cdn_dom"
  if [[ "$ech" == "true" ]]; then
    printf '  注意：ECH 由 Cloudflare 终止，切换为橙云之前带 ECH 的链接无法连通。\n'
  fi
  if cdn_uses_h3 && [[ -n "$cdn_address" ]]; then
    printf '  注意：经过 CDN 的连接启用了 h3，请确认优选地址 %s 支持 UDP %s。\n' "$cdn_address" "$PORT"
  fi
  case "$cdn_mode" in
    up)
      if uses_up_relay; then
        printf '  注意：请先在转发机 %s 启动 realm 并确认 %s 证书签发完成，再切换为橙云。\n' "$up_relay" "$up_domain"
      fi
      if uses_down_reality; then
        if uses_down_relay; then
          printf '  注意：下行通过 REALITY 经转发机 %s:%s -> 本机隔离端口 %s（SNI：%s），不经过 Cloudflare。\n' \
            "$down_relay" "$PORT" "$REALITY_LOCAL_PORT" "$down_reality"
        else
          printf '  注意：下行通过 REALITY 直连本机 %s:%s（SNI：%s），不经过 Cloudflare。\n' "$server_address" "$PORT" "$down_reality"
        fi
      elif uses_down_relay; then
        printf '  注意：%s 必须保持灰云（仅 DNS）并指向下行转发机 %s。\n' "$down_domain" "$down_relay"
      else
        printf '  注意：%s 必须保持灰云（仅 DNS）并直连本机。\n' "$down_domain"
      fi
      ;;
    full)
      if uses_up_relay; then
        printf '  注意：请先在转发机 %s 启动 realm 并确认 %s 证书签发完成，再切换为橙云。\n' "$up_relay" "$up_domain"
      fi
      ;;
    down) printf '  注意：%s 必须保持灰云（仅 DNS），并且只配指向本机的 AAAA 记录。\n' "$up_domain" ;;
  esac
  printf '  注意：经过 CDN 的流量都由 Cloudflare 转发，免费套餐晚高峰可能较慢，大流量使用也可能违反其服务条款。\n'
}

print_xhttp_result() {
  local site_dirs="" domain i role_label

  if [[ "$json_output" == "true" ]]; then
    print_install_json
    return 0
  fi

  for domain in "${site_domains[@]}"; do
    site_dirs+="${site_dirs:+、}${SITE_ROOT}/${domain}"
  done

  if [[ "$update_mode" == "true" ]]; then
    if uses_haproxy; then
      if [[ "$upgrade_binaries" == "true" ]]; then
        printf '\n\033[1;32m更新完成，程序与配置模板已同步，Xray、Caddy 与 HAProxy 正在运行。\033[0m\n\n'
      else
        printf '\n\033[1;32m更新完成，配置模板已同步，Xray、Caddy 与 HAProxy 正在运行。\033[0m\n\n'
      fi
    else
      if [[ "$upgrade_binaries" == "true" ]]; then
        printf '\n\033[1;32m更新完成，程序与配置模板已同步，Xray 与 Caddy 正在运行。\033[0m\n\n'
      else
        printf '\n\033[1;32m更新完成，配置模板已同步，Xray 与 Caddy 正在运行。\033[0m\n\n'
      fi
    fi
    if [[ "$client_changed" != "true" ]]; then
      printf '客户端配置：无变化，现有 vless:// 导入链接继续有效（无需重新导入）。\n\n'
      if uses_any_relay && [[ "$up_relay" != "$state_up_relay" || "$down_relay" != "$state_down_relay" || "$origin_address" != "$state_origin_address" ]]; then
        printf '========== 转发机配置已变更：请在转发机上更新 realm ==========\n'
        printf '以下命令不含任何 UUID、私钥或加密密钥，请分别复制到对应转发机执行：\n\n'
        for i in "${!relay_cmd_roles[@]}"; do
          if [[ "${relay_cmd_roles[i]}" == "up" ]]; then
            role_label="上行转发机"
          else
            role_label="下行转发机"
          fi
          printf '[%s · %s]（转发至本机隔离端口 %s）：\n%s\n\n' \
            "$role_label" "${relay_cmd_targets[i]}" "${relay_cmd_ports[i]}" "${relay_cmd_strings[i]}"
        done
        print_origin_firewall_summary
      fi
      printf 'Xray 配置：%s\n' "$CONFIG_FILE"
      printf 'Caddy 配置：%s\n' "$CADDY_FILE"
      if uses_haproxy; then
        printf 'HAProxy 配置：%s\n' "$HAPROXY_FILE"
      fi
      printf '伪装站点目录：%s\n' "$site_dirs"
      if uses_haproxy; then
        print_status_hint xray caddy haproxy
      else
        print_status_hint xray caddy
      fi
      printf '\n'
      return 0
    fi
    printf '\033[1;33m[提示]\033[0m 客户端配置已变更（%s），请使用以下新链接更新客户端：\n\n' "$(join_by '、' "${client_changes[@]}")"
  elif uses_haproxy; then
    printf '\n\033[1;32m安装完成，Xray、Caddy 与 HAProxy 正在运行。\033[0m\n\n'
  else
    printf '\n\033[1;32m安装完成，Xray 与 Caddy 正在运行。\033[0m\n\n'
  fi
  if [[ "$cdn_mode" == "full" ]]; then
    if uses_up_relay; then
      printf '域名：%s（全程 Cloudflare CDN，经转发机 %s -> 本机隔离端口 %s）\n' "$up_domain" "$up_relay" "$UP_ORIGIN_PORT"
    else
      printf '域名：%s（上下行都经过 Cloudflare）\n' "$up_domain"
    fi
  elif [[ "$cdn_mode" == "down" ]]; then
    printf '上行域名：%s（IPv6 直连）\n' "$up_domain"
    printf '下行域名：%s（IPv4 经 Cloudflare）\n' "$down_domain"
  elif uses_down_reality; then
    if uses_up_relay; then
      printf '上行域名：%s（经转发机 %s -> 本机隔离端口 %s）\n' "$up_domain" "$up_relay" "$UP_ORIGIN_PORT"
    else
      printf '上行域名：%s\n' "$up_domain"
    fi
    if uses_down_relay; then
      printf '下行方式：REALITY（SNI：%s，经转发机 %s:%s -> 本机隔离端口 %s，免 HAProxy）\n' \
        "$down_reality" "$down_relay" "$PORT" "$REALITY_LOCAL_PORT"
    elif uses_haproxy; then
      printf '下行方式：REALITY 直连（SNI：%s，地址：%s，HAProxy 443 分流）\n' "$down_reality" "$server_address"
    else
      printf '下行方式：REALITY 直连（SNI：%s，地址：%s，Xray 直听 443，免 HAProxy）\n' "$down_reality" "$server_address"
    fi
  else
    if uses_up_relay; then
      printf '上行域名：%s（经转发机 %s -> 本机隔离端口 %s）\n' "$up_domain" "$up_relay" "$UP_ORIGIN_PORT"
    else
      printf '上行域名：%s\n' "$up_domain"
    fi
    if uses_down_relay; then
      printf '下行域名：%s（经转发机 %s -> 本机隔离端口 %s）\n' "$down_domain" "$down_relay" "$DOWN_ORIGIN_PORT"
    else
      printf '下行域名：%s\n' "$down_domain"
    fi
  fi
  printf '客户端连接端口：%s\n' "$PORT"
  printf 'UUID：%s\n' "$uuid"
  printf 'XHTTP 路径：%s\n' "$xhttp_path"
  if uses_down_reality; then
    printf 'REALITY 公钥：%s\n' "$public_key"
    printf 'REALITY Short ID：%s\n' "$short_id"
  fi
  if [[ "$xpadding_obfs" == "on" ]]; then
    printf 'XHTTP 混淆：已启用（Padding：%s，Session：%s，Seq：%s）\n' \
      "$xpadding_header" "$xsession_header" "$xseq_header"
  fi
  printf '客户端指纹：%s\n' "$fingerprint"
  printf 'ALPN：%s\n' "$(alpn_display)"
  if [[ "$vless_encryption" != "none" ]]; then
    printf 'VLESS Encryption（客户端）：%s\n' "$vless_encryption"
    printf 'Flow：%s\n' "$vless_flow"
  fi
  [[ "$ech" != "true" ]] || printf 'ECH（仅 CDN 连接）：%s\n' "$ech_config"

  case "$cdn_mode" in
    none)
      printf '传输模式：stream-up（上下行分离）\n\n'
      printf '客户端导入链接：\n%s\n\n' "${link_uris[0]}"
      ;;
    up)
      printf '传输模式：直连链接 stream-up；CDN 链接 packet-up\n\n'
      printf '直连链接（转发机与证书就绪后即可使用；CDN 出问题时也可作为备用）：\n%s\n\n' "${link_uris[0]}"
      printf '上行 CDN 链接（将 %s 切换为橙云后日常使用；下行不经 CDN）：\n%s\n\n' "$up_domain" "${link_uris[1]}"
      printf '全程 CDN 应急链接（下行不通时使用；所有流量经上行域名过 Cloudflare）：\n%s\n\n' "${link_uris[2]}"
      print_cdn_checklist
      printf '\n'
      ;;
    full)
      printf '传输模式：packet-up（上下行都经过 Cloudflare）\n\n'
      if [[ "$ech" == "true" || -n "$cdn_address" ]]; then
        printf '客户端导入链接（将 %s 切换为橙云后使用）：\n%s\n\n' "$up_domain" "${link_uris[0]}"
      else
        printf '客户端导入链接（灰云时直连源站，可先测试；切换为橙云后改为经过 Cloudflare）：\n%s\n\n' "${link_uris[0]}"
      fi
      print_cdn_checklist
      printf '\n'
      ;;
    down)
      printf '传输模式：上行 stream-up；下行 GET 流\n\n'
      printf '主链接（将 %s 切换为橙云后使用）：\n%s\n\n' "$down_domain" "${link_uris[0]}"
      printf '测试链接（下行不带 ECH；切换橙云前上下行都直连本机，用于确认服务端正常）：\n%s\n\n' "${link_uris[1]}"
      print_cdn_checklist
      printf '  客户端要求：较新的 Xray 内核（需支持 VLESS Encryption、XHTTP 上的 Vision、Padding 混淆、ECH 和 downloadSettings）；\n'
      printf '  客户端所在网络需同时有 IPv4 和 IPv6。\n\n'
      ;;
  esac

  if uses_any_relay; then
    printf '========== 下一步：在转发机上运行 realm ==========\n'
    printf '以下命令不含任何 UUID、私钥或加密密钥，请分别复制到对应转发机执行：\n\n'
    for i in "${!relay_cmd_roles[@]}"; do
      if [[ "${relay_cmd_roles[i]}" == "up" ]]; then
        role_label="上行转发机"
      else
        role_label="下行转发机"
      fi
      printf '[%s · %s]（转发至本机隔离端口 %s）：\n%s\n\n' \
        "$role_label" "${relay_cmd_targets[i]}" "${relay_cmd_ports[i]}" "${relay_cmd_strings[i]}"
    done
    print_origin_firewall_summary
  fi

  if [[ "$mode" == "xhttp" ]]; then
    if [[ "$vless_enc" == "on" && "$xpadding_obfs" == "on" ]]; then
      printf '客户端要求：所有链接都启用了 VLESS Encryption + Vision 和 XHTTP Padding 混淆，需要较新的 Xray 内核（2026-07+）。\n\n'
    elif [[ "$vless_enc" == "on" ]]; then
      printf '客户端要求：所有链接都启用了 VLESS Encryption + Vision，需要较新的 Xray 内核。\n\n'
    elif [[ "$xpadding_obfs" == "on" ]]; then
      printf '客户端要求：所有链接都启用了 XHTTP Padding 混淆，需要较新的 Xray 内核（2026-07+；旧客户端可加 --xpadding-obfs off 重装）。\n\n'
    fi
  fi
  if uses_h3; then
    if [[ "$mode" == "hybrid" && "$up_alpn" == "h3" ]]; then
      printf 'ALPN 提醒：已启用 h3（QUIC），请确认云安全组对 IPv6 放行 UDP %s（若使用测试链接或下行也用 h3，还需放行 IPv4 UDP %s）；uTLS 指纹对 h3 连接不生效。\n\n' "$PORT" "$PORT"
    else
      printf 'ALPN 提醒：已启用 h3（QUIC），请确认对应云安全组已放行 UDP 端口；uTLS 指纹对 h3 连接不生效。\n\n'
    fi
  fi
  printf 'Xray 配置：%s\n' "$CONFIG_FILE"
  printf 'Caddy 配置：%s\n' "$CADDY_FILE"
  if uses_haproxy; then
    printf 'HAProxy 配置：%s\n' "$HAPROXY_FILE"
  fi
  printf '伪装站点目录：%s\n' "$site_dirs"
  if uses_haproxy; then
    print_status_hint xray caddy haproxy
  else
    print_status_hint xray caddy
  fi
  printf '\n'
  if ((${#site_domains[@]} > 1)); then
    warn "伪装站点目录为空时首页返回 404；请为两个域名分别放入不同的静态站点（可用 skills/vless-deploy 让 agent 生成）。"
  else
    warn "伪装站点目录为空时首页返回 404；请放入一个静态站点（可用 skills/vless-deploy 让 agent 生成）。"
  fi
}

print_relay_result() {
  if [[ "$json_output" == "true" ]]; then
    print_install_json
    return 0
  fi

  if [[ "$update_mode" == "true" ]]; then
    if [[ "$upgrade_binaries" == "true" ]]; then
      printf '\n\033[1;32m更新完成，realm 程序与配置已同步并正在运行。\033[0m\n\n'
    else
      printf '\n\033[1;32m更新完成，realm 配置模板已同步，转发服务正在运行。\033[0m\n\n'
    fi
  else
    printf '\n\033[1;32m安装完成，realm 转发服务正在运行。\033[0m\n\n'
  fi
  printf '目标落地机：%s\n' "$(format_host_port "$relay_remote" "$relay_remote_port")"
  if [[ "$relay_no_http" == "true" ]]; then
    printf '转发端口：TCP %s -> %s（REALITY 转发，未监听 80）\n' "$PORT" "$(format_host_port "$relay_remote" "$relay_remote_port")"
  else
    if [[ "$relay_udp" == "true" ]]; then
      printf '转发端口：TCP 80 -> %s；TCP+UDP %s -> %s\n' \
        "$(format_host_port "$relay_remote" 80)" "$PORT" "$(format_host_port "$relay_remote" "$relay_remote_port")"
    else
      printf '转发端口：TCP 80 -> %s；TCP %s -> %s\n' \
        "$(format_host_port "$relay_remote" 80)" "$PORT" "$(format_host_port "$relay_remote" "$relay_remote_port")"
    fi
    if [[ -n "$relay_domain" ]]; then
      printf '验证域名：%s（HTTPS 状态：%s）\n' "$relay_domain" "${https_status[$relay_domain]:-unknown}"
    fi
  fi
  printf '落地机 TCP 连通性：%s\n' "$relay_origin_reachable"
  printf 'realm 程序：%s\n' "$REALM_BIN"
  printf 'realm 配置：%s\n' "$REALM_FILE"
  print_status_hint realm
  printf '\n'
}

main() {
  [[ "$(id -u)" -eq 0 ]] || die "请使用 root 权限运行，例如：sudo bash install.sh"
  [[ "$(uname -s)" == "Linux" ]] || die "本脚本仅支持 Linux。"

  detect_init_system
  select_mode

  if [[ "$mode" == "relay" ]]; then
    [[ "$update_mode" == "true" ]] || prompt_relay_options
    finalize_options
    run_preflight_checks

    if [[ "$check_only" == "true" ]]; then
      handle_check_mode
    fi

    confirm_and_authorize_execution

    install_dependencies
    if [[ "$public_ips_probed" != "true" ]]; then
      check_domain_dns
    fi
    install_realm
    write_realm_config
    write_realm_service
    if [[ "$relay_no_http" == "true" ]]; then
      open_firewall_ports "${PORT}/tcp"
    elif [[ "$relay_udp" == "true" ]]; then
      open_firewall_ports 80/tcp "${PORT}/tcp" "${PORT}/udp"
    else
      open_firewall_ports 80/tcp "${PORT}/tcp"
    fi
    start_service realm
    verify_relay
    write_install_state
    print_relay_result
    return 0
  fi

  validate_fingerprint

  if [[ "$update_mode" != "true" ]]; then
    if [[ "$mode" == "reality" ]]; then
      prompt_domain
      if [[ "$address_cli" == "true" && -n "$server_address" ]]; then
        validate_address "$server_address" || die "服务器地址格式不正确：${server_address}"
      fi
      # 提前探测公网 IP（若已有 curl），方便交互高级选项与总览直接显示探测结果。
      probe_public_ips
    else
      [[ "$mode" == "hybrid" ]] || prompt_cdn_mode
      prompt_xhttp_domains
      prompt_xhttp_relays
      validate_fingerprint
      prompt_cdn_options
      prompt_vless_enc
      configure_xpadding_obfs
      configure_alpn
    fi

    prompt_advanced_options
  fi
  finalize_options
  run_preflight_checks

  if [[ "$check_only" == "true" ]]; then
    handle_check_mode
  fi

  confirm_and_authorize_execution

  install_dependencies
  if [[ "$mode" == "reality" ]]; then
    resolve_server_address
  else
    if [[ "$public_ips_probed" != "true" ]]; then
      [[ "$mode" != "hybrid" ]] || require_public_ipv6
      check_domain_dns
      ! uses_down_reality || check_reality_target_preflight
    fi
    if uses_down_reality && ! uses_down_relay; then
      resolve_server_address
    fi
    resolve_origin_address
  fi

  install_xray
  if [[ "$mode" != "reality" ]]; then
    install_caddy
    patch_caddy_unit
    if uses_haproxy; then
      install_haproxy
      configure_selinux_haproxy
    fi
  fi
  download_geodata
  generate_credentials
  write_config
  allow_geodata_updates
  if [[ "$mode" == "reality" ]]; then
    open_firewall_ports "${PORT}/tcp"
  else
    prepare_site_dirs
    write_caddy_config
    ! uses_haproxy || write_haproxy_config
    configure_origin_firewall
  fi

  if [[ "$mode" == "reality" ]]; then
    start_service xray
    if "$XRAY_BIN" tls ping "${reality_domain}:443" >/dev/null 2>&1; then
      reality_tls_ping_status="ok"
    else
      reality_tls_ping_status="failed"
      warn "Xray 未能确认伪装站点的 TLS 可用性；节点可能仍能启动，但建议更换支持 TLS 1.3 的目标域名。"
    fi
    if [[ "$update_mode" != "true" || "$client_changed" == "true" ]]; then
      build_links
    fi
    write_install_state
    print_reality_result
  else
    # 方案 2（上行远端转发 + 本机下行 REALITY）：Caddy 不占 443，先重启 Caddy 释放可能旧占的 443 再启 Xray；
    # 其余 XHTTP 方案 Xray 不占 443，先重启 Xray 释放可能旧占的 443 再启 Caddy（与 HAProxy）。
    if origin_uses_local_443_reality; then
      start_service caddy
      start_service xray
    else
      start_service xray
      start_service caddy
      ! uses_haproxy || start_service haproxy
    fi
    if uses_down_reality; then
      if "$XRAY_BIN" tls ping "${down_reality}:443" >/dev/null 2>&1; then
        reality_tls_ping_status="ok"
      else
        reality_tls_ping_status="failed"
        warn "Xray 未能确认下行 REALITY 目标站点的 TLS 可用性；节点可能仍能启动，但建议更换支持 TLS 1.3 的目标域名。"
      fi
    fi
    verify_https
    if [[ "$update_mode" != "true" || "$client_changed" == "true" ]]; then
      build_links
    fi
    build_relay_commands
    write_install_state
    print_xhttp_result
  fi
}

main

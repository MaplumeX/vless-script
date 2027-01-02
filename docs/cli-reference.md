# CLI 参数与自动化接口参考

本文面向**命令行非交互安装、自动化脚本和 AI Agent**。如果只是手动在 VPS 上搭一个节点，直接运行
`sudo bash install.sh` 按菜单操作即可，无需记住下面这些参数。

返回 [README](../README.md)。

## 常用非交互命令

```bash
URL=https://raw.githubusercontent.com/MaplumeX/vless-script/main/install.sh

# 1. 只读预检（不装包、不改配置，以 JSON 输出环境、端口、已有配置和 DNS 状态）
curl -fsSL "$URL" | sudo bash -s -- --check --json --mode xhttp \
  --up-domain up.example.com --down-domain down.example.com

# 2. REALITY
curl -fsSL "$URL" | sudo bash -s -- --non-interactive --mode reality --domain www.example.com

# 3. XHTTP（上下行分离直连）
curl -fsSL "$URL" | sudo bash -s -- --non-interactive --mode xhttp \
  --up-domain up.example.com --down-domain down.example.com

# 4. XHTTP（上行 Cloudflare CDN + 下行 REALITY 偷外部站点，HAProxy 443 按 SNI 分流）
curl -fsSL "$URL" | sudo bash -s -- --non-interactive --mode xhttp \
  --cdn up --up-domain up.example.com --down-reality www.example.com

# 5. XHTTP（全程 Cloudflare CDN，默认启用 ECH、VLESS Encryption 和混淆）
curl -fsSL "$URL" | sudo bash -s -- --non-interactive --mode xhttp \
  --cdn full --domain cdn.example.com

# 6. hybrid（上行 IPv6 直连，下行 IPv4 经 Cloudflare + ECH）
curl -fsSL "$URL" | sudo bash -s -- --non-interactive --mode hybrid \
  --up-domain up.example.com --down-domain down.example.net
```

## 参数列表

### 1. 基础参数

| 参数 | 适用方案 | 说明 |
| --- | --- | --- |
| `-m, --mode` | 全部 | `reality`、`xhttp` 或 `hybrid` |
| `-d, --domain` | REALITY、XHTTP | REALITY 的外部目标域名；XHTTP 且 `--cdn full` 时为经 Cloudflare 的域名 |
| `-a, --address` | REALITY、XHTTP（`--down-reality`） | 客户端直连 REALITY 时的服务器公网 IP 或域名（默认自动探测） |
| `--up-domain` | XHTTP、hybrid | 上行域名（hybrid 仅配 AAAA） |
| `--down-domain` | XHTTP、hybrid | 下行域名，必须与上行域名不同（hybrid 仅配 A；与 `--down-reality` 互斥） |
| `--down-reality` | XHTTP | 让下行直连走 REALITY，填借用的外部目标域名（不得与 `--up-domain` 相同）；由 HAProxy 在 TCP 443 按 SNI 分流复用端口 |
| `--cdn` | XHTTP | `none`（默认）、`up`（上行经 Cloudflare）、`full`（单域名全程经 Cloudflare） |
| `--cdn-address` | XHTTP、hybrid | CDN 链接使用的优选 IP 或优选域名；hybrid 不接受 IPv6 |

### 2. 传输、混淆与 TLS 选项

| 参数 | 适用方案 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `--ech` / `--no-ech` | XHTTP | 走 CDN 时启用 | 开关 ECH；`--ech` 保留以兼容旧命令；hybrid 固定启用 |
| `--ech-config` | XHTTP、hybrid | `cloudflare-ech.com+https://dns.alidns.com/dns-query` | DoH 配置来源或 base64 `ECHConfigList`；指定时自动启用 ECH |
| `--vless-enc` | XHTTP | 走 CDN 时 `on`，直连时 `off` | `on` / `off`，开关 VLESS Encryption + Vision；hybrid 固定 `on` |
| `--xpadding-obfs` | XHTTP | `on` | `on` / `off`，开关 XHTTP Padding 与会话头混淆；hybrid 固定 `on` |
| `--alpn` | XHTTP、hybrid | `h2` | `h2` 或 `h3`，同时设置上下行 ALPN；`h3` 走 QUIC / UDP 443；`--down-reality` 时仅支持 `h2` |
| `--up-alpn` | XHTTP、hybrid | 跟随 `--alpn` | 仅覆盖上行 ALPN（`h2` / `h3`）；`--down-reality` 时仅支持 `h2` |
| `--down-alpn` | XHTTP、hybrid | 跟随 `--alpn` | 仅覆盖下行 ALPN（`h2` / `h3`）；`--cdn full` 或 `--down-reality` 时不可用 |
| `--fingerprint` | 全部 | `chrome` | 客户端 TLS 指纹；可选值见 `bash install.sh --help`。`unsafe`（原生 Go TLS）仅限非 REALITY 的 XHTTP / hybrid，经过 CDN 时不建议 |

### 3. 自动化、预检与覆盖控制

| 参数 | 适用方案 | 说明 |
| --- | --- | --- |
| `--non-interactive` | 全部 | 禁止所有交互提示；未传的可选参数取默认值，缺必填项或需授权覆盖时直接报错退出 |
| `--check` | 全部 | 只读预检：检查参数、端口、已有配置、公网 IPv6、DNS 和目标站，不装包、不改系统 |
| `--json` | 全部 | stdout 仅输出单个 JSON 对象，日志全部输出到 stderr；**自动启用 `--non-interactive`** |
| `-f, --force` | 全部 | 无交互覆盖已有 Xray 配置、非本脚本生成的 `/etc/caddy/Caddyfile` 与 `/etc/haproxy/haproxy.cfg`（不备份） |
| `--force-xray` | 全部 | 仅允许无交互覆盖已有 Xray 配置，保留对非托管 Caddyfile / HAProxy 配置的保护 |
| `--force-caddy` | XHTTP、hybrid | 仅允许无交互覆盖非本脚本生成的 Caddyfile |
| `--force-haproxy` | XHTTP（`--down-reality`） | 仅允许无交互覆盖非本脚本生成的 `/etc/haproxy/haproxy.cfg` |
| `--skip-https-check` | XHTTP、hybrid | 跳过安装完成后等待 Caddy HTTPS 证书就绪的轮询（默认合并最多等 90 秒） |
| `-h, --help` | — | 显示帮助信息 |

## 模式推断与校验规则

- **交互与半交互**：在交互终端且未传 `--non-interactive` / `--json` 时，命令行已传入的参数直接生效，其余项仍通过向导询问，最后展示总览并等待确认。
- **省略 `--mode` 时的推断**：
  - 传入了 `--cdn`、`--up-domain`、`--down-domain` 或 `--down-reality` → 视为 `xhttp`；
  - 仅传入 `--domain` → 视为 `reality`；
  - `hybrid` 必须显式指定 `--mode hybrid`。
- **严格冲突检查**：与当前方案冲突的参数**直接报错退出**，不会静默忽略。例如：
  - `reality` 传入任何 XHTTP 参数（含 `--down-reality`）或 `--fingerprint unsafe`；
  - `hybrid` 传入 `--cdn`、`--down-reality`、`--no-ech`、`--vless-enc off`、`--xpadding-obfs off` 或 IPv6 的 `--cdn-address`；
  - `xhttp` 同时传入 `--down-domain` 和 `--down-reality`，或非 `--down-reality` 时传入 `--address`；
  - `--down-reality` 与 `--cdn full`、`--down-alpn`、`--alpn h3`、`--up-alpn h3`、`--fingerprint unsafe` 同传，或与 `--up-domain` 相同；
  - `--cdn full` 传入 `--down-domain` 或 `--down-alpn`。
- **细粒度覆盖检查**：如果已存在 Xray 配置、非本脚本生成的 Caddyfile 或非本脚本生成的 `/etc/haproxy/haproxy.cfg`（首行不含 `# Managed by vless-reality install.sh`），非交互模式会一次性检出所有缺失的授权并报错退出，需按需传入 `--force-xray`、`--force-caddy`、`--force-haproxy` 或 `--force`。

## JSON 输出契约（`--json`）

启用 `--json` 后：

- 所有人类可读日志和告警输出到 `stderr`；
- `stdout` 只输出一行合法 JSON；
- 发生致命错误（参数错误、未授权覆盖、安装失败等）时以非 0 状态码退出，并在 `stdout` 返回：

  ```json
  {"action":"check|install","ok":false,"error":"..."}
  ```

### 只读预检（`--check --json`）

退出码：`blockers` 为空时返回 `0`（`ok: true`），非空时返回 `1`（`ok: false`）。

核心字段：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `action` / `ok` / `mode` / `init_system` | 基础元信息 | `action` 为 `"check"`，`init_system` 为 `systemd` 或 `openrc` |
| `config` | object | 解析并补齐默认值后的最终配置参数 |
| `detected` | object | `public_ipv4`、`public_ipv6`、`reality_target`（目标站 TLS 1.3/H2 预检状态） |
| `existing` | object | `xray_config`（bool）、`caddy_config`（`none` / `managed` / `unmanaged`）、`haproxy_config`（`none` / `managed` / `unmanaged`）、`non_empty_site_dirs`（string[]） |
| `overwrite_required` | object | `xray`（bool）、`caddy`（bool）、`haproxy`（bool），分别指示是否需要 `--force-xray` / `--force-caddy` / `--force-haproxy` |
| `blockers` | string[] | 阻止安装的硬错误（如端口被占、hybrid 缺少公网 IPv6） |
| `warnings` | string[] | 非阻断提醒（如 DNS 尚未解析到本机） |

### 安装结果（`--json`）

成功时退出码为 `0`，核心字段：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `action` / `ok` / `mode` / `init_system` | 基础元信息 | `action` 为 `"install"`，`ok` 为 `true` |
| `config` | object | 实际写入的生效配置 |
| `credentials` | object | 生成的凭据（REALITY：`uuid`、`public_key`、`short_id`、`sni`；XHTTP/hybrid：`uuid`、`xhttp_path`、`xpadding_header`、`xsession_header`、`xseq_header`、`vless_encryption`、`vless_flow`；使用 `--down-reality` 时另含 `public_key`、`short_id`、`reality_sni`） |
| `links` | object[] | 每项含 `type`、`name`、`uri`（完整 `vless://` 链接） |
| `files` | object | `xray_config`；XHTTP/hybrid 另含 `caddy_config`、`site_dirs`；使用 `--down-reality` 时另含 `haproxy_config` |
| `checks` | object | REALITY 含 `reality_tls_ping`；XHTTP/hybrid 含 `https`（按域名标注 `ready` / `timeout` / `skipped`）与 `udp_443_listening`；使用 `--down-reality` 时另含 `reality_tls_ping` |
| `warnings` | string[] | 安装期间产生的所有提醒 |

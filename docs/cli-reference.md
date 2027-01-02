# CLI 参数与自动化接口参考

本文面向**命令行非交互安装、自动化脚本和 AI Agent**。如果只是手动在 VPS 上搭一个节点，直接运行
`sudo bash install.sh` 按菜单操作即可，无需记住下面这些参数。

返回 [README](../README.md)。

## 常用非交互命令

```bash
URL=https://raw.githubusercontent.com/MaplumeX/vless-xhttp-script/main/install.sh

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

# 7. XHTTP 多机分流（方案 1：B 机落地 + A 机转发下行 REALITY，B 机免 HAProxy 且上行可用 h3）
curl -fsSL "$URL" | sudo bash -s -- --non-interactive --mode xhttp \
  --up-domain up.example.com --down-reality www.example.com \
  --down-relay 198.51.100.10

# 8. XHTTP 多机分流（方案 3：C 机纯落地 + A/B 两台转发机，隔离端口 20443 / 20444）
curl -fsSL "$URL" | sudo bash -s -- --non-interactive --mode xhttp \
  --up-domain up.example.com --up-relay 198.51.100.10 \
  --down-domain down.example.com --down-relay 198.51.100.20

# 9. 转发机（realm 端口转发：TLS 域名转发 TCP 80/443，按需加 --udp 支持 h3；REALITY 转发加 --no-http）
curl -fsSL "$URL" | sudo bash -s -- --non-interactive --mode relay \
  --remote 203.0.113.10 --remote-port 20443 --domain up.example.com
curl -fsSL "$URL" | sudo bash -s -- --non-interactive --mode relay \
  --remote 203.0.113.10 --remote-port 10443 --no-http

# 10. 同步最新配置模板（默认不升级程序、保留现有凭据；仅在存在破坏性变更时重新输出 vless:// 链接）
curl -fsSL "$URL" | sudo bash -s -- --update --non-interactive
# 同时升级 Xray 与路由数据（relay 模式升级 realm）
curl -fsSL "$URL" | sudo bash -s -- --update --upgrade --non-interactive
# 旧版脚本部署的节点（尚无状态文件）：带原参数加 --keep-credentials 跑一次即可保留凭据并建立状态文件
curl -fsSL "$URL" | sudo bash -s -- --non-interactive --force-xray --keep-credentials \
  --mode xhttp --up-domain up.example.com --down-domain down.example.com
```

## 参数列表

### 1. 基础参数

| 参数 | 适用方案 | 说明 |
| --- | --- | --- |
| `-m, --mode` | 全部 | `reality`、`xhttp`、`hybrid` 或 `relay` |
| `-d, --domain` | REALITY、XHTTP、relay | REALITY 的外部目标域名；XHTTP 且 `--cdn full` 时为经 Cloudflare 的域名；`relay` 模式下为承接的 TLS 域名（用于 DNS 预检与端到端 HTTPS 验证，与 `--no-http` 互斥） |
| `-a, --address` | REALITY、XHTTP（本机 `--down-reality`） | 客户端直连 REALITY 时的服务器公网 IP 或域名（默认自动探测；与 `--down-relay` 互斥） |
| `--up-domain` | XHTTP、hybrid | 上行域名（单机解析到本机，使用 `--up-relay` 时解析到转发机；hybrid 仅配 AAAA） |
| `--down-domain` | XHTTP、hybrid | 下行域名，必须与上行域名不同（单机解析到本机，使用 `--down-relay` 时解析到转发机；hybrid 仅配 A；与 `--down-reality` 互斥） |
| `--down-reality` | XHTTP | 让下行直连走 REALITY，填借用的外部目标域名（不得与 `--up-domain` 相同）；单机时由 HAProxy 在 TCP 443 按 SNI 分流复用端口，使用 `--up-relay` 或 `--down-relay` 时端口隔离免 HAProxy |
| `--up-relay` | XHTTP | 声明上行由外部转发机（`realm`）承接，填转发机公网 IP 或域名；落地机将上行 TLS 隔离到端口 `20443` 并按来源 IP 收紧防火墙 |
| `--down-relay` | XHTTP | 声明下行由外部转发机（`realm`）承接，填转发机公网 IP 或域名；落地机将下行 TLS 隔离到端口 `20444`（`--down-reality` 隔离到端口 `10443` 且客户端直连地址自动指向该转发机；与 `--cdn full` 互斥） |
| `--origin-address` | XHTTP（配合 `--up-relay` / `--down-relay`） | 写入“转发机一键命令”的落地机公网 IP 或域名（默认自动探测本机公网 IP） |
| `--remote` | relay | 目标 XHTTP 落地机的公网 IP 或域名 |
| `--remote-port` | relay | 目标 XHTTP 落地机的隔离端口（上行 TLS `20443`、下行 TLS `20444`、下行 REALITY `10443`） |
| `--no-http` | relay | 不转发 TCP 80（用于转发 `--down-reality`，与 `--domain`、`--udp` 互斥） |
| `--udp` | relay | 同时转发 UDP 443（用于客户端启用 `h3` / HTTP/3，与 `--no-http` 互斥） |
| `--cdn` | XHTTP | `none`（默认）、`up`（上行经 Cloudflare）、`full`（单域名全程经 Cloudflare） |
| `--cdn-address` | XHTTP、hybrid | CDN 链接使用的优选 IP 或优选域名；hybrid 不接受 IPv6 |

### 2. 传输、混淆与 TLS 选项

| 参数 | 适用方案 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `--ech` / `--no-ech` | XHTTP | 走 CDN 时启用 | 开关 ECH；`--ech` 保留以兼容旧命令；hybrid 固定启用 |
| `--ech-config` | XHTTP、hybrid | `cloudflare-ech.com+https://dns.alidns.com/dns-query` | DoH 配置来源或 base64 `ECHConfigList`；指定时自动启用 ECH |
| `--vless-enc` | XHTTP | 走 CDN 时 `on`，直连时 `off` | `on` / `off`，开关 VLESS Encryption + Vision；hybrid 固定 `on` |
| `--xpadding-obfs` | XHTTP | `on` | `on` / `off`，开关 XHTTP Padding 与会话头混淆；hybrid 固定 `on` |
| `--alpn` | XHTTP、hybrid | `h2` | `h2` 或 `h3`，同时设置上下行 ALPN；`h3` 走 QUIC / UDP；`--down-reality` 时不可设为 `h3` |
| `--up-alpn` | XHTTP、hybrid | 跟随 `--alpn` | 仅覆盖上行 ALPN（`h2` / `h3`）；单机 `--down-reality` 时仅支持 `h2`，使用 `--up-relay` 或 `--down-relay` 时可用 `h3` |
| `--down-alpn` | XHTTP、hybrid | 跟随 `--alpn` | 仅覆盖下行 ALPN（`h2` / `h3`）；`--cdn full` 或 `--down-reality` 时不可用 |
| `--fingerprint` | 全部 | `chrome` | 客户端 TLS 指纹；可选值见 `bash install.sh --help`。`unsafe`（原生 Go TLS）仅限非 REALITY 的 XHTTP / hybrid，经过 CDN 时不建议 |

### 3. 自动化、预检与覆盖控制

| 参数 | 适用方案 | 说明 |
| --- | --- | --- |
| `--non-interactive` | 全部 | 禁止所有交互提示；未传的可选参数取默认值，缺必填项或需授权覆盖时直接报错退出 |
| `--check` | 全部 | 只读预检：检查参数、端口、已有配置、公网 IPv6、DNS 和目标站，不装包、不改系统 |
| `--json` | 全部 | stdout 仅输出单个 JSON 对象，日志全部输出到 stderr；**自动启用 `--non-interactive`** |
| `-f, --force` | 全部 | 无交互覆盖已有 Xray 配置、非本脚本生成的 `/etc/caddy/Caddyfile`、`/etc/haproxy/haproxy.cfg` 与 `/etc/realm/config.toml`（不备份） |
| `--force-xray` | 全部 | 仅允许无交互覆盖已有 Xray 配置，保留对非托管 Caddyfile / HAProxy 配置的保护 |
| `--force-caddy` | XHTTP、hybrid | 仅允许无交互覆盖非本脚本生成的 Caddyfile |
| `--force-haproxy` | XHTTP（单机 `--down-reality`） | 仅允许无交互覆盖非本脚本生成的 `/etc/haproxy/haproxy.cfg` |
| `--force-realm` | relay | 仅允许无交互覆盖非本脚本生成的 `/etc/realm/config.toml` |
| `--skip-https-check` | XHTTP、hybrid、relay | 跳过安装完成后等待 HTTPS 证书就绪的轮询（默认合并最多等 90 秒） |
| `--update` | 全部 | 同步最新配置模板到已部署节点：自动读取上次保存的非敏感部署状态（`/usr/local/etc/xray/.install-state` 或 `/etc/realm/.install-state`），默认**仅更新配置模板（不升级程序）**并保留现有凭据；允许顺带传参覆盖个别选项。无破坏性变更时旧 `vless://` 链接继续有效；若脚本客户端契约版本号（`XHTTP_PATH_REV` / `XHTTP_OBFS_REV` / `VLESS_ENC_REV`）升级或参数变化导致破坏性更新，仅重建受影响部分并重新输出新链接 |
| `--upgrade` | 全部（仅配合 `--update`） | 在 `--update` 同步配置模板的同时升级 Xray 程序与 GeoIP/GeoSite 路由数据（`relay` 模式升级 `realm`） |
| `--keep-credentials` | REALITY、XHTTP、hybrid | 常规重装时从已有 `/usr/local/etc/xray/config.json` 保留兼容凭据（UUID、REALITY 密钥与 Short ID、XHTTP 路径与混淆头、VLESS Encryption），适合为旧版部署补建状态文件；不适用于 `relay` 模式 |
| `--rotate` | REALITY、XHTTP、hybrid（仅配合 `--update`） | 在 `--update` 时强制轮换全部客户端凭据（UUID、密钥、路径与混淆头）并输出新 `vless://` 链接 |
| `-h, --help` | — | 显示帮助信息 |

## 模式推断与校验规则

- **交互与半交互**：在交互终端且未传 `--non-interactive` / `--json` 时，命令行已传入的参数直接生效，其余项仍通过向导询问，最后展示总览并等待确认。
- **省略 `--mode` 时的推断**：
  - 传入了 `--remote`、`--remote-port`、`--no-http` 或 `--udp` → 视为 `relay`；
  - 传入了 `--cdn`、`--up-domain`、`--down-domain`、`--down-reality`、`--up-relay`、`--down-relay` 或 `--origin-address` → 视为 `xhttp`；
  - 仅传入 `--domain` → 视为 `reality`；
  - `hybrid` 必须显式指定 `--mode hybrid`。
- **严格冲突检查**：与当前方案冲突的参数**直接报错退出**，不会静默忽略。例如：
  - `reality` 传入任何 XHTTP 或 relay 参数（含 `--down-reality`、`--up-relay`、`--remote`）或 `--fingerprint unsafe`；
  - `hybrid` 传入 `--cdn`、`--down-reality`、`--up-relay`、`--down-relay`、`--origin-address`、任何 relay 参数、`--no-ech`、`--vless-enc off`、`--xpadding-obfs off` 或 IPv6 的 `--cdn-address`；
  - `xhttp` 传入任何 relay 专用参数（`--remote`、`--remote-port`、`--no-http`、`--udp`）；未指定 `--up-relay`/`--down-relay` 时传入 `--origin-address`；同时传入 `--down-domain` 和 `--down-reality`；非本机 `--down-reality` 时传入 `--address`（含与 `--down-relay` 同传）；
  - `--down-reality` 与 `--cdn full`、`--down-alpn`、`--alpn h3`、`--fingerprint unsafe` 同传，或与 `--up-domain` 相同；单机未用 relay 时额外拒绝 `--up-alpn h3`；
  - `--cdn full` 传入 `--down-domain`、`--down-relay` 或 `--down-alpn`；
  - `relay` 传入任何非 relay 参数，或 `--no-http` 与 `--domain` / `--udp` 同传。
- **更新与凭据参数冲突**：
  - `--upgrade` 与 `--rotate` 仅允许与 `--update` 同时使用；
  - `--keep-credentials` 与 `--rotate` 互斥，且两者均不适用于 `relay` 模式；
  - `--update` 不允许跨方案切换（传入与已保存状态不同的 `--mode` 会报错退出；切换方案请直接重新安装，按需加 `--keep-credentials`）。
- **细粒度覆盖检查**：如果已存在 Xray 配置、非本脚本生成的 Caddyfile、非本脚本生成的 `/etc/haproxy/haproxy.cfg` 或非本脚本生成的 `/etc/realm/config.toml`（首行不含 `# Managed by vless-reality install.sh`），非交互模式会一次性检出所有缺失的授权并报错退出，需按需传入 `--force-xray`、`--force-caddy`、`--force-haproxy`、`--force-realm` 或 `--force`。（`--update` 模式下更新已部署的 Xray 配置无需 `--force-xray`，但对非托管 Caddy / HAProxy / realm 配置仍保持保护。）

## JSON 输出契约（`--json`）

启用 `--json` 后：

- 所有人类可读日志和告警输出到 `stderr`；
- `stdout` 只输出一行合法 JSON；
- 发生致命错误（参数错误、未授权覆盖、安装失败等）时以非 0 状态码退出，并在 `stdout` 返回：

  ```json
  {"action":"check|install|update","ok":false,"error":"..."}
  ```

### 只读预检（`--check --json`）

退出码：`blockers` 为空时返回 `0`（`ok: true`），非空时返回 `1`（`ok: false`）。

核心字段：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `action` / `ok` / `mode` / `init_system` | 基础元信息 | `action` 为 `"check"`，`init_system` 为 `systemd` 或 `openrc` |
| `update` / `upgrade` / `client_changed` / `client_changes` | 更新预检字段（仅 `--check --update`） | `update` 为 `true`，`upgrade` 指示是否升级程序，`client_changed`（bool）与 `client_changes`（string[]）提前预告是否需要更换客户端 `vless://` 链接 |
| `config` | object | 解析并补齐默认值后的最终配置参数 |
| `detected` | object | `public_ipv4`、`public_ipv6`、`reality_target`（目标站 TLS 1.3/H2 预检状态） |
| `existing` | object | `xray_config`（bool）、`caddy_config` / `haproxy_config` / `realm_config`（`none` / `managed` / `unmanaged`）、`non_empty_site_dirs`（string[]） |
| `overwrite_required` | object | `xray` / `caddy` / `haproxy` / `realm`（bool），分别指示是否需要 `--force-xray` / `--force-caddy` / `--force-haproxy` / `--force-realm` |
| `blockers` | string[] | 阻止安装的硬错误（如端口被占、hybrid 缺少公网 IPv6） |
| `warnings` | string[] | 非阻断提醒（如 DNS 尚未解析到本机或转发机） |

### 安装与更新结果（`--json`）

成功时退出码为 `0`，核心字段：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `action` / `ok` / `mode` / `init_system` | 基础元信息 | `action` 为 `"install"` 或 `"update"`，`ok` 为 `true` |
| `upgraded` / `client_changed` / `client_changes` | 更新状态（仅 `--update`） | `upgraded`（bool）表示是否执行了程序升级；`client_changed`（bool）与 `client_changes`（string[]）标明客户端配置是否变化及变动项 |
| `config` | object | 实际写入的生效配置（XHTTP 另含 `up_relay`、`down_relay`、`origin_address`、`up_origin_port`、`down_origin_port`；`relay` 含 `remote`、`remote_port`、`port`、`domain`、`http`、`udp`） |
| `credentials` | object | 当前生效凭据（`relay` 模式不含此字段；REALITY：`uuid`、`public_key`、`short_id`、`sni`；XHTTP/hybrid：`uuid`、`xhttp_path`、`xpadding_header`、`xsession_header`、`xseq_header`、`vless_encryption`、`vless_flow`；使用 `--down-reality` 时另含 `public_key`、`short_id`、`reality_sni`） |
| `links` | object[] | 每项含 `type`、`name`、`uri`（完整 `vless://` 链接；`relay` 模式不含此字段；`--update` 且 `client_changed` 为 `false` 时为空数组 `[]`） |
| `relay_commands` | object[] | 仅 XHTTP 启用 `--up-relay` / `--down-relay` 时出现；每项含 `role`（`up` / `down`）、`relay`、`remote`、`remote_port`、`domain`、`http`、`udp`、`command`（不含凭据，可直接复制到转发机执行） |
| `files` | object | REALITY/XHTTP/hybrid 含 `xray_config`、`state_file`（XHTTP/hybrid 另含 `caddy_config`、`site_dirs`，单机 `--down-reality` 另含 `haproxy_config`）；`relay` 含 `realm_binary`、`realm_config`、`realm_service`、`state_file` |
| `checks` | object | REALITY 含 `reality_tls_ping`；XHTTP/hybrid 含 `https`（按域名标注 `ready` / `pending_relay` / `timeout` / `skipped`）、`udp_443_listening` 及可选 `reality_tls_ping`；`relay` 含 `tcp_443_listening`、`udp_443_listening`、`origin_reachable` 及可选 `https` |
| `warnings` | string[] | 安装期间产生的所有提醒 |

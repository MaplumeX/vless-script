# 运维与排障

返回 [README](../README.md)。

## 文件位置

| 用途 | 路径 | 适用方案 |
| --- | --- | --- |
| Xray 程序 | `/usr/local/bin/xray` | 全部 |
| Xray 配置 | `/usr/local/etc/xray/config.json` | 全部 |
| GeoIP / GeoSite | `/usr/local/share/xray/geoip.dat`、`geosite.dat` | 全部 |
| Caddy 配置 | `/etc/caddy/Caddyfile` | XHTTP、hybrid |
| HAProxy 配置 | `/etc/haproxy/haproxy.cfg` | XHTTP（单机 `--down-reality`） |
| realm 程序与配置 | `/usr/local/bin/realm`、`/etc/realm/config.toml` | relay（转发机模式） |
| 部署状态文件 | `/usr/local/etc/xray/.install-state`、`/etc/realm/.install-state`（`0600`，不含私钥和链接） | 全部（`--update` 使用） |
| 伪装站点目录 | `/var/www/<域名>/` | XHTTP、hybrid |
| 服务单元 | systemd：`xray.service`、`caddy.service`、`haproxy.service`、`realm.service`；OpenRC：`/etc/init.d/xray`、`/etc/init.d/caddy`、`/etc/init.d/haproxy`、`/etc/init.d/realm` | 对应方案 |

> 重装时不保留旧配置备份；OpenRC 下会先清理旧的多文件 JSON 目录再写入单个 `config.json`。已有伪装站目录里的文件不会被改动。

## 常用服务与校验命令

**systemd：**

```bash
systemctl status xray caddy haproxy --no-pager   # 落地机（未用 HAProxy 时省略 haproxy）
systemctl status realm --no-pager                # 转发机（relay 模式）
systemctl restart xray
journalctl -u xray -n 100 --no-pager
journalctl -u caddy -n 100 --no-pager
journalctl -u haproxy -n 100 --no-pager
journalctl -u realm -n 100 --no-pager
```

**OpenRC（Alpine）：**

```bash
rc-service xray status
rc-service xray restart
rc-service caddy status
rc-service haproxy status   # 仅单机 --down-reality
rc-service realm status     # 仅 relay 模式
```

**配置语法校验与版本查看：**

```bash
/usr/local/bin/xray run -test -config /usr/local/etc/xray/config.json
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
haproxy -c -f /etc/haproxy/haproxy.cfg   # 仅 --down-reality
/usr/local/bin/xray version
```

## 默认路由规则

脚本生成的路由顺序如下（Geo 数据来自 Loyalsoldier，每周一 04:30 自动更新）：

1. REALITY 回落流量仅放行目标域名，其余回落阻断（仅 REALITY 及 XHTTP `--down-reality`）；
2. `geosite:category-ads-all` **阻断**（拦截常见广告与追踪域名）；
3. `geosite:google`、`geosite:google-cn` 直连；
4. `geosite:cn`、`geoip:cn` **阻断**（默认不代理中国大陆站点和 IP）；
5. 其余流量直连。

如果希望关闭广告拦截或放开大陆流量，编辑 `/usr/local/etc/xray/config.json` 删掉对应规则，跑完 `xray run -test` 后重启 Xray 即可。

## 同步脚本新模板（保留客户端链接）

如果你更新了脚本里的路由规则、Caddy / HAProxy 模板或服务配置，直接运行 `--update` 即可同步，无需重建节点：

```bash
# 仅同步配置模板（默认不升级程序，保留现有 UUID / 密钥 / XHTTP 路径与混淆头）
sudo bash install.sh --update

# 同步配置模板并同时升级 Xray 与路由数据（relay 节点升级 realm）
sudo bash install.sh --update --upgrade
```

- **无破坏性变更**（例如只改路由规则、Caddy/HAProxy 模板或升级程序）：保留全部现有凭据，客户端**无需重新导入链接**；
- **破坏性变更**（例如修改了脚本顶部的客户端契约版本号 `XHTTP_PATH_REV` / `XHTTP_OBFS_REV` / `VLESS_ENC_REV`，或在 `--update` 时主动调整了 `--alpn` / `--vless-enc` / `--rotate` 等参数）：未受影响的密钥继续保留，仅重建必须变更的部分，并在结束时重新输出新的 `vless://` 链接；
- **旧版脚本安装的机器**（尚无 `.install-state`）：带原安装参数加 `--keep-credentials` 运行一次即可保留现有凭据并生成状态文件，之后就能直接使用 `--update`。

---

## 常见问题排查

### 1. 端口被占用，脚本拒绝继续

查看谁占着 80 或 443：

```bash
ss -lntp 'sport = :443'
ss -lntp 'sport = :80'
ss -lunp 'sport = :443'   # 使用 HTTP/3（h3）时查 UDP 443
```

如果是从 XHTTP / hybrid 切回 REALITY，或从单机 XHTTP `--down-reality` / 转发机模式切回其他方案，443 或 80 被 Caddy、HAProxy 或 realm 占着，先停用不再需要的服务再重跑脚本：

```bash
systemctl disable --now caddy                          # systemd（停 Caddy）
systemctl disable --now haproxy                        # systemd（停 HAProxy）
systemctl disable --now realm                          # systemd（停 realm）
rc-service caddy stop && rc-update del caddy default   # OpenRC（停 Caddy）
rc-service haproxy stop && rc-update del haproxy default # OpenRC（停 HAProxy）
rc-service realm stop && rc-update del realm default   # OpenRC（停 realm）
```

### 2. 服务正常，但客户端连不上

先查三件通用项：

1. 云厂商安全组是否放行了所需端口（hybrid 要分别看 IPv4 和 IPv6 规则；`h3` 还要看 UDP 443）；
2. 本机防火墙（UFW / firewalld / nftables / iptables）是否放行；
3. 直接导入脚本输出的完整 `vless://` 链接，不要手抄参数。

再按方案排查：

- **REALITY**：
  - 客户端需支持 REALITY + Vision；
  - 在服务器上跑 `xray tls ping <目标域名>:443`，确认能正常连到目标站。
- **XHTTP**：
  - **HTTPS 证书没签下来**：九成是 DNS 没生效、80/443 入站被拦，或装之前就开了 Cloudflare 橙云。
  - **Xray 日志报 `invalid padding`（HTTP 400）或连不上**：客户端内核太老（不支持 2026-07+ 的新混淆字段或 VLESS Encryption），重跑脚本并在高级选项里关闭混淆/加密（或传 `--xpadding-obfs off` / `--vless-enc off`）。
  - **用 mihomo 手动配置**：别忘了把 `client-fingerprint` 设为和链接里 `fp` 一致的值（默认 `chrome`），mihomo 留空会退回原生 Go TLS。
  - **用了 `h3`**：确认云安全组和防火墙放行了 UDP 443、`ss -lunp 'sport = :443'` 能看到 Caddy，且本地网络没拦截 UDP/QUIC。
  - **用了 `--down-reality`**：单机模式确认 `haproxy` 正在运行并监听 443（`ss -lntp 'sport = :443'`）；多机转发模式确认落地机 `xray` 监听 `10443`（或方案 2 监听 `443`）且转发机 `realm` 监听 `443`；跑 `xray tls ping <目标域名>:443` 确认目标站正常，并确认客户端内核支持 XHTTP `downloadSettings` + REALITY。SELinux Enforcing 下若 HAProxy 无法连本机 8443/10443，执行 `setsebool -P haproxy_connect_any 1`。
  - **用了多机 `realm` 转发（`--up-relay` / `--down-relay` + `--mode relay`）**：
    - 确认落地机云安全组已对对应转发机 IP 放行隔离端口（上行 TLS `20443`、下行 TLS `20444`、下行 REALITY `10443`；启用 `h3` 同步放行对应 UDP 端口；方案 3 或方案 2+REALITY 时还需对转发机 IP 放行 `TCP 80`）；
    - 确认转发机云安全组放行 `TCP 443`（TLS 转发加 `TCP 80`，启用 `--udp` 加 `UDP 443`）；
    - 转发机 `realm` 报连不上落地机时，在转发机执行 `curl -vk --connect-timeout 5 https://<落地机IP>:<隔离端口>/` 确认网络与白名单已通；
    - 远端 TLS 域名证书迟迟不签发时，确认 DNS 已指向转发机（灰云）且 `转发机:80 -> 落地机:80` 畅通，再查看落地机 `journalctl -u caddy -n 50`。
- **经过 Cloudflare CDN**：
  - 死循环重定向 → Cloudflare SSL 模式被设成了 Flexible，改成 **Full (strict)**；
  - 返回 403 或质询页 → 关闭 **Bot Fight Mode** 或给 XHTTP 路径加 WAF 跳过规则；
  - 开着 ECH 连不上 → 确认域名已切橙云、Cloudflare ECH 开关打开、客户端支持 ECH 且能访问 `dns.alidns.com`。删掉链接里的 `ech` 参数可快速二分定位；
  - 开了 `h3` 连不上 → 确认 Cloudflare 的 **HTTP/3 (with QUIC)** 打开，且优选 IP 支持 UDP 443；
  - 手动把模式改成 `stream-up` / `stream-one` 后连不上 → 在 Cloudflare 打开 **gRPC** 开关。
- **hybrid**：
  - 用 `curl -6 https://api64.ipify.org` 确认客户端网络确实有 IPv6，且同时有 IPv4；
  - 确认上行域名只有 `AAAA` 记录且保持灰云；
  - 如果**测试链接能通、主链接不通**，问题一定在 Cloudflare 这一段（按上面的 Cloudflare 清单逐项核对）。

### 3. 服务器重启后 Caddy 没启动（`Dependency failed`）

官方 Caddy 的 systemd 单元默认带硬依赖 `Requires=network-online.target`。部分 VPS 重启时该目标会超时失败，
导致 `caddy.service` 直接被跳过启动且没有自身日志。

新版脚本已自动覆写 `/etc/systemd/system/caddy.service` 移除该硬依赖。老版本装过的机器重跑一次脚本即可，
也可以用下面命令确认状态：

```bash
systemctl cat caddy.service
systemctl list-units --failed --no-pager
```

### 4. Xray 日志刷屏 `X-Forwarded-For` 警告

如果日志不断打印：

```text
[Warning] common/protocol/http: received "X-Forwarded-For" from 127.0.0.1:... but "sockopt.trustedXForwardedFor" is not configured
```

这不影响连通性，只是旧版配置里没配信任 XFF。重跑新版脚本会自动修好；也可以手动在 `config.json` 的
`xhttp-in` → `streamSettings` 中加上并重启 Xray：

```json
"sockopt": {
  "trustedXForwardedFor": ["X-Forwarded-Proto"]
}
```

### 5. REALITY 自动探测的公网 IP 不对

NAT 或多出口服务器（`reality` 方案或 `xhttp --down-reality`）请用 `--address` 显式指定客户端应连的地址或域名，例如：

```bash
sudo bash install.sh --mode reality --domain www.example.com --address node.example.net
```

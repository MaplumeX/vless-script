# XHTTP 方案

**VLESS + XHTTP + TLS**。由 Caddy 在 443 端口用你自己的域名和真实证书终止 TLS，把指定路径的
XHTTP 请求转给只监听本机的 Xray，其他所有路径都返回你放好的静态网页。

返回 [README](../README.md)。

## 流量怎么走？

XHTTP 支持三种 CDN 方式；在存在独立直连下行时（不走 CDN 或 `--cdn up`），下行默认走第二个自有域名（Caddy TLS），也可以改用 **`--down-reality` 让下行直连走 REALITY**（通过前置 HAProxy 在 TCP 443 按 SNI 分流，省去下行域名和第二个伪装站）：

```mermaid
flowchart LR
    subgraph M1["1. 上下行分离直连（默认 · 两个域名）"]
        C1["客户端"] -->|"上行数据 · up.example.com"| D1["本机 Caddy"]
        D1 -->|"下行数据 · down.example.com"| C1
        D1 <-->|"h2c"| X1["本机 Xray"]
    end

    subgraph M2["2. 上行 CDN、下行直连（--cdn up · 两个域名）"]
        C2["客户端"] -->|"上行数据 · up.example.com"| CF2["Cloudflare CDN"]
        CF2 --> D2["本机 Caddy"]
        D2 -->|"下行数据 · down.example.com"| C2
        D2 <-->|"h2c"| X2["本机 Xray"]
    end

    subgraph M3["3. 上行 CDN、下行 REALITY（--cdn up --down-reality · 一个自有域名）"]
        C3["客户端"] -->|"上行 · up.example.com"| CF3["Cloudflare CDN"]
        CF3 -->|"TCP 443"| H3["本机 HAProxy (SNI 分流)"]
        H3 -->|"SNI=上行域名"| D3["本机 Caddy (8443)"]
        D3 -->|"h2c"| X3["本机 Xray (xhttp-in)"]
        X3 -->|"fallbacks ← reality-down-in (10443)"| H3
        H3 -->|"下行 · SNI=外部大站"| C3
    end

    subgraph M4["4. 全程 CDN（--cdn full · 一个域名）"]
        C4["客户端"] <-->|"上下行数据 · cdn.example.com"| CF4["Cloudflare CDN"]
        CF4 <--> D4["本机 Caddy"]
        D4 <-->|"h2c"| X4["本机 Xray"]
    end
```

| 方式 | 需要几个自有域名 | 输出的链接 | 适合什么场景 |
| --- | --- | --- | --- |
| 不走 CDN（默认） | 2 个（都灰云） | 分离直连 | 线路本身好，只想用真实证书并拆分上下行 |
| 上行 CDN、下行直连（`--cdn up`） | 2 个（上行橙云、下行灰云） | 分离直连 + 上行 CDN + 全程 CDN 应急 | 上下行目标 IP 和路径都不同，大流量仍直连；IP 被封还能切应急链接 |
| **上行 TLS/CDN、下行 REALITY（`--down-reality`）** | **1 个**（另借 1 个外部大站 SNI） | 同上（不走 CDN 输出 1 条，`--cdn up` 输出 3 条） | 上行过 CDN 或直连 TLS，大流量下行直连 REALITY，省去第二个域名和伪装站 |
| 全程 CDN（`--cdn full`） | 1 个（橙云） | 全程 CDN | 服务器 IP 已被封，或不想暴露真实 IP |

---

## 部署步骤

### 1. 准备域名和端口

- **域名解析**：准备两个不同的域名（可以是同一主域名下的两个子域名，如 `up.example.com` 和
  `down.example.com`；全程 CDN 或使用 `--down-reality` 时只需一个自有域名），添加指向服务器 IP 的 `A` 或 `AAAA` 记录。若下行走 REALITY，再选一个支持 TLS 1.3 + HTTP/2 的外部目标域名（不要解析到本机，且不能与上行域名相同）。
- **先保持灰云**：如果域名托管在 Cloudflare，**安装前必须设为灰云（仅 DNS）**，否则 Caddy 无法完成
  ACME 验证签发证书。
- **安全组端口**：放行 **TCP 80、TCP 443**（若准备使用 HTTP/3，再放行 **UDP 443**；使用 `--down-reality` 时仅支持 `h2`，不需要 UDP 443）。80 和 443 不能被
  Caddy / HAProxy 以外的程序占用（原来装了 REALITY 时，脚本会自动把 Xray 迁到本机端口）。

### 2. 运行安装

```bash
curl -fsSL https://raw.githubusercontent.com/MaplumeX/vless-xhttp-script/main/install.sh | sudo bash
```

选 **2（XHTTP）**，按提示选 CDN 方式、下行方式（自有域名 TLS 或 REALITY 偷外部站点）并填入域名。脚本会检查 DNS、装好 Xray 和 Caddy（下行选 REALITY 时一并装好 HAProxy），等待 HTTPS 证书就绪，最后输出 `vless://` 导入链接。

### 3. 放置伪装站点

脚本只为每个自有域名创建一个空目录 `/var/www/<域名>/`（首页直接访问会返回 404）；如果目录里已有文件，
脚本不会改动。

为了避免所有用户共享同一套可识别的默认模板，伪装页需要你自己放（或交给 AI Agent 生成）：

- 双域名时放**风格与主题完全不同**的多页面静态站点，且不要互相链接；全程 CDN 或下行 REALITY 只需放一个；
- 放完后确保 Caddy 用户有读取权限：

  ```bash
  chmod -R u=rwX,go=rX /var/www/up.example.com /var/www/down.example.com
  ```

### 4. 配置 Cloudflare（仅使用 CDN 时）

如果选了 `--cdn up` 或 `--cdn full`，拿到证书后再按脚本打印的清单设置 Cloudflare：

1. **SSL/TLS 加密模式** → 选 **Full (strict)**（选 Flexible 会死循环重定向）；
2. **Always Use HTTPS** → **关闭**（避免挡住 Caddy 后续续期证书的 HTTP-01 验证）；
3. **Bot Fight Mode** → **关闭**，或为脚本生成的 XHTTP 路径添加 WAF 跳过规则（否则 POST 会被拦成 403）；
4. **Encrypted ClientHello (ECH)** → 确认已打开（免费套餐默认开启）；
5. **HTTP/3 (with QUIC)** → 仅当你启用了 `h3` 时确认已打开，且优选 IP 支持 UDP 443；
6. 最后把需要经过 CDN 的域名切换为 **橙云**（`--cdn up` 时，下行域名必须保持灰云）。

验证切换成功：执行 `curl -sI https://<CDN域名>/`，响应头里出现 `cf-ray` 即可用 CDN 链接实测。

> [!TIP]
> 关于 CDN 的几点提醒：
> - `--cdn up` 的下行仍然直连服务器，**并不会隐藏服务器 IP**，目的是让上下行难以关联；
> - 全程 CDN 的大流量全部经过 Cloudflare 免费套餐，晚高峰可能较慢，长期大流量也可能触发风控或违反条款；
> - 日后如果某次证书自动续期失败，临时切回灰云等 Caddy 续期完成再切回橙云即可；
> - 想把 `--cdn up` 的 `packet-up` 改为 `stream-up`（或全程改为 `stream-one`），需在 Cloudflare 中打开 **gRPC** 开关。

---

## 进阶玩法：只靠 DNS 让上下行分走 IPv4 / IPv6

如果不走 CDN，两个域名都指到同一个 IPv4，外部仍可能按“同一客户端 + 同一目标 IP + 同时建连”把两条流关联起来。
只要服务器有公网 IPv6，**无需改任何服务端配置**，只改 DNS 就能把两条连接分到不同协议栈：

```text
up.example.com.    A     203.0.113.10      # 上行固定走 IPv4
down.example.com.  AAAA  2001:db8::10      # 下行固定走 IPv6（两者也可以反过来）
```

> 切记每个域名**只配一种记录**（不要都配双栈 A+AAAA，否则客户端大概率全走同一协议）。

使用这种分流前需要满足三点：

1. 云安全组对 **IPv6** 也放行了 TCP 80、443（很多厂商的 IPv4 / IPv6 规则是分开的），否则 Let's Encrypt 无法通过 IPv6 签发或续期证书；
2. **客户端网络必须有 IPv6**——只配 AAAA 的那一侧无法回退到 IPv4，在没有 IPv6 的公司/酒店 Wi-Fi 下节点会不可用；
3. IPv6 通常不经 NAT、更容易对应到具体设备，把单方向放在 IPv6 上属于折中方案。

想进一步把下行也放到 Cloudflare + ECH 上，可以直接看 [hybrid 方案](hybrid.md)。

---

## 多机部署：用 realm 端口转发拆分上下行

如果你有多台 VPS，可以把上行入口、下行入口和 Xray 落地拆分到不同服务器上。脚本通过**落地机独立端口隔离 + 转发机 `realm` 端口转发**，一套支持三种常见拓扑：

```mermaid
flowchart LR
    subgraph R1["方案 1：B 落地 + A 转发下行（--down-relay）"]
        C1["客户端"] -->|"上行 · 443 直连"| B1["落地机 B (Caddy + Xray)"]
        C1 <-->|"下行 · 443"| A1["转发机 A (realm)"]
        A1 <-->|"隔离端口 20444 / 10443"| B1
    end

    subgraph R2["方案 2：B 落地 + A 转发上行（--up-relay）"]
        C2["客户端"] -->|"上行 · 443"| A2["转发机 A (realm)"]
        A2 -->|"隔离端口 20443"| B2["落地机 B (Caddy + Xray)"]
        B2 -->|"下行 · 443 直连"| C2
    end

    subgraph R3["方案 3：C 落地 + A/B 双转发（--up-relay + --down-relay）"]
        C3["客户端"] -->|"上行 · 443"| A3["转发机 A (realm)"]
        A3 -->|"隔离端口 20443"| O3["落地机 C (Caddy + Xray)"]
        C3 <-->|"下行 · 443"| B3["转发机 B (realm)"]
        B3 <-->|"隔离端口 20444 / 10443"| O3
    end
```

> 转发 TLS 域名时，`realm` 还会同步将 `TCP 80` 转发到落地机 `80` 端口以完成 ACME 自动签发与续期证书（转发下行 REALITY 时不监听 80）；各转发侧同样兼容上行 Cloudflare CDN 与 `h3`（UDP 443）。

| 拓扑 | 落地机（跑 Xray + Caddy） | 转发机（跑 `realm`） | 落地机隔离端口 |
| --- | --- | --- | --- |
| **方案 1**：B 落地 + A 转发下行 | B 机（承接上行 + 落地） | A 机（转发下行到 B） | 下行 TLS `20444` 或 REALITY `10443` |
| **方案 2**：B 落地 + A 转发上行 | B 机（承接下行 + 落地） | A 机（转发上行到 B） | 上行 TLS `20443` |
| **方案 3**：C 落地 + A/B 双转发 | C 机（纯落地，对外不暴露 443） | A 机（上行）+ B 机（下行） | 上行 `20443`、下行 TLS `20444` 或 REALITY `10443` |

**为什么用独立隔离端口？**

- **防止测绘关联**：落地机启用 UFW / firewalld 时，隔离端口（及方案 3 的 80 端口）会自动收紧为**仅放行对应转发机 IP**；落地机还会对隔离端口覆写/隐藏 `Alt-Svc` 并禁用 TLS-ALPN-01，外部扫描不会在两台机之间泄露对方的域名证书或内部端口。
- **搭配 `--down-reality` 免装 HAProxy**：只要上行或下行交给远端转发机，上行 Caddy 与下行 REALITY 不再争抢落地机的 443 端口，落地机无需 HAProxy，上行还可继续启用 HTTP/3（`--up-alpn h3`），而转发下行 REALITY 的转发机完全不需要域名、80 端口或伪装站。

### 两步部署流程

1. **先配 DNS**：将每条 TLS 域名指向**实际面对客户端的那台机器**（如果该侧由转发机承接，就解析到转发机 IP；走 CDN 时同样先保持灰云）。
2. **先在落地机运行 `install.sh`**：选 XHTTP，在向导里选择需要交给转发机承接的方向并填入转发机 IP（非交互用 `--up-relay` / `--down-relay`）。
   - 落地机直接生成最终的 `vless://` 客户端链接，并打印一条（或两条）**不含任何 UUID/私钥的转发机一键命令**，以及需要放行的云安全组白名单清单。
   - 由转发机承接的域名证书会等转发机启动后自动签发，落地机不会卡住等待。
3. **把命令复制到转发机执行**：转发机以 `--mode relay` 自动安装静态 `musl` 版 `realm`（同时支持 TCP 和按需 UDP 443），启动后会在本机轮询确认落地机已完成证书签发且端到端转发通畅。
4. **收尾**：在落地机放好伪装站（若走了 CDN，确认证书就绪后再在 Cloudflare 切橙云），导入落地机输出的 `vless://` 链接即可。

---

## 默认开启的保护项与兼容性

为了让节点开箱即用且尽量减少特征，脚本默认打开了几项较新的 Xray 特性。**大多数情况不用改**；只有当你用的是老版本客户端或 mihomo 等第三方内核连不上时，才需要调整对应开关。

| 特性 | 默认状态 | 作用 | 不兼容怎么关 |
| --- | --- | --- | --- |
| **XHTTP 混淆** | 默认开启 | 替换 XHTTP 默认的 `x_padding=XXXX…`，并把路径里的 Session ID / Seq 移入每次安装随机生成的 HTTP 头，降低被 CDN/防火墙识别的风险 | 需要 Xray **2026-07+** 内核；旧客户端或 mihomo 报错时加 `--xpadding-obfs off` |
| **ECH** | 走 CDN 时默认开启 | 通过阿里 DoH（`dns.alidns.com`）拉取 Cloudflare 公钥，加密握手中的真实域名（外部只看到 `cloudflare-ech.com`） | 灰云阶段不可用；客户端或网络不支持 ECH 时加 `--no-ech`（或删掉链接里的 `ech` 参数） |
| **VLESS Encryption + Vision** | 走 CDN 时默认开启，直连时关闭 | Cloudflare 终止 TLS 后无法窥探 VLESS 头部（UUID 与目标地址），同时由 Vision 填充内层 TLS 握手 | 需要较新 Xray 内核；旧客户端可加 `--vless-enc off`（直连想用也可手动 `--vless-enc on`） |
| **ALPN（`h2` / `h3`）** | 默认 `h2` | 默认走 TCP 上的 HTTP/2；想试 QUIC 可在高级选项或用 `--alpn` / `--up-alpn` / `--down-alpn` 改为 `h3` | 启用 `h3` 需放行 UDP 443，且 uTLS 指纹对 `h3` 不生效，部分网络会限速 UDP |
| **TLS 指纹** | 默认 `chrome` | 写死在链接里（Xray 留空默认 `chrome`，mihomo 留空却用原生 Go TLS） | 握手异常可试 `--fingerprint firefox`；`unsafe`（原生 Go TLS）不建议用于 CDN |

> 以上所有开关均作用于整个 `xhttp-in` 入站（同一次安装输出的直连与 CDN 链接同步生效），也可以在交互模式的“修改高级选项”里直接切换。完整参数说明见 [CLI 参数参考](cli-reference.md)。

---

## 服务端技术细节

<details>
<summary>展开查看 Caddy / Xray 内部配置约定</summary>

- **Caddy 安装来源**：Debian/Ubuntu 用官方 apt 源，Fedora/RHEL 用官方 COPR，Alpine / openSUSE 用系统源。
- **反代回源**：普通 XHTTP 下 Caddy 直接监听 80 / 443，将 XHTTP 路径以 `h2c`（`flush_interval -1`）转给仅监听 `127.0.0.1:30001` 的 Xray。
- **下行 REALITY 与 443 分流（`--down-reality`）**：单机同时跑上行 TLS 与下行 REALITY 时，HAProxy 监听 TCP 443 做四层 SNI 透传（不解密 TLS），按 `req.ssl_sni` 将上行域名转给仅监听 `127.0.0.1:8443` 的 Caddy（Caddy 仍监听公网 TCP 80 完成 ACME HTTP-01 自动续期），将外部目标域名转给本机 `127.0.0.1:10443` 的 Xray `reality-down-in` 入站；该入站验签解密后通过 `fallbacks` 把 HTTP/2 流汇聚到同一个 `127.0.0.1:30001` 的 `xhttp-in`（未鉴权探测流量经 `127.0.0.1:4431` `reality-fallback` 严格按 `full:<目标域名>` 回落至真实大站）。单机复用 443 时仅支持 `h2`；当上行或下行交给远端 `realm` 转发机（`--up-relay` / `--down-relay`）时，上行 Caddy（`20443`）与下行 REALITY（`443` 或 `10443`）端口天然分离，免装 HAProxy 且上行可用 `--up-alpn h3`。
- **多机隔离端口与 `realm` 转发**：远端转发侧在落地机 Caddy 使用独立端口（上行 `20443`、下行 `20444`），禁用 TLS-ALPN-01 仅经 80 完成 ACME HTTP-01 并显式把 HTTP 301 回标准 443；未启用 `h3` 时在该端口关闭 `h3`，启用 `h3` 时覆写 `Alt-Svc` 为 `:443`。转发机通过 `zhboner/realm`（静态 `musl` 版）转发 TCP 80/443（及按需 UDP 443），转发 REALITY 时使用 `--no-http` 仅转发 TCP 443。
- **真实来源 IP**：Xray 配置了 `sockopt.trustedXForwardedFor: ["X-Forwarded-Proto"]`，直连时日志记录真实客户端地址，过 Cloudflare 时记录 Cloudflare 边缘节点地址。
- **XHTTP 模式**：服务端为 `mode: auto`；直连链接用 `stream-up`，CDN 链接用 `packet-up`（带 `host` 参数，直接换优选 IP 也可用）。
- **混淆字段**：开启 `--xpadding-obfs on` 时，服务端和客户端 `extra`（含 `downloadSettings.xhttpSettings`）同步写入 `xPaddingObfsMode: true`、`xPaddingMethod: "tokenish"`、`xPaddingPlacement: "header"`、`sessionIDPlacement: "header"`、`seqPlacement: "header"` 及 3 个随机普通风格请求头名。
- **加密算法**：开启 VLESS Encryption 时采用 `mlkem768x25519plus`（X25519 认证、`xorpub` 外观）搭配 `xtls-rprx-vision`。
- **测试范围说明**：上述直连、`packet-up`、VLESS Encryption 及阿里 DoH 拉取 ECH 配置均在本地环境完成验证；Cloudflare 控制台开关项来自社区实践，未用真实 Cloudflare 生产域名做全链路压测。

</details>

# hybrid 方案

**VLESS Encryption + Vision + XHTTP**。服务端结构与 [XHTTP 方案](xhttp.md) 相同（Caddy 前置终止 TLS，
Xray 仅监听本机 `127.0.0.1:30001`），但把上行和下行彻底拆到两条互不相干的通道上：

```mermaid
flowchart LR
    subgraph UP["上行数据（小流量 · IPv6 直连）"]
        direction LR
        C1["客户端（IPv6）"] -->|"上行域名"| D1["本机 Caddy"] -->|"h2c"| X1["本机 Xray"]
    end

    subgraph DOWN["下行数据（大流量 · IPv4 + ECH）"]
        direction RL
        X2["本机 Xray"] -->|"h2c"| D2["本机 Caddy"] -->|"IPv4"| CF["Cloudflare CDN"] -->|"IPv4 + ECH · 下行域名"| C2["客户端（IPv4）"]
    end
```

> 整个会话在客户端与本机 Xray 之间启用 VLESS Encryption + Vision 端到端加密。

返回 [README](../README.md)。

## 为什么用它，代价是什么？

**优势：**

- **上下行极难关联**：两条连接的目标（本机 vs Cloudflare）、IP 协议栈（IPv6 vs IPv4）和外部可见 SNI
  （上行域名 vs `cloudflare-ech.com`）全不相同；
- **Cloudflare 看不见敏感信息**：请求头（UUID、访问目标）只在直连上行里发送，经过 Cloudflare 的下行流也由
  VLESS Encryption 端到端加密；
- **抗 TLS-in-TLS 特征**：全程搭配 Vision 填充内层握手长度。

**代价：**

- 大流量的下行全部走 Cloudflare 免费套餐，晚高峰可能较慢，长期大流量有服务条款与风控风险；
- 上行直连本机 IPv6，本机 IPv6 不通时节点不可用；
- 对网络和客户端要求最高（必须同时有 IPv4 + IPv6，且需最新 Xray 内核）。

---

## 部署步骤

### 1. 准备域名、IPv6 与 DNS

1. **两个不同的域名**（建议用不同的主域名，如 `a.example.com` 和 `b.example.net`，让证书和 DNS 上看不出关联），其中下行域名托管在 Cloudflare。
2. **服务器公网 IPv6 与防火墙**：服务器必须有公网 IPv6（脚本探测不到会直接退出），并且云安全组对
   **IPv4 和 IPv6 都放行 TCP 80、443**（若准备使用 `h3`，同步放行对应协议栈的 UDP 443）。
3. **配置 DNS（安装前都保持灰云）**：
   - 上行域名：**只配 `AAAA`**，指向服务器公网 IPv6；
   - 下行域名：**只配 `A`**，指向服务器公网 IPv4。

   ```text
   up.example.com.    AAAA  2001:db8::10
   down.example.net.  A     203.0.113.10
   ```

### 2. 运行安装

```bash
curl -fsSL https://raw.githubusercontent.com/MaplumeX/vless-xhttp-script/main/install.sh | sudo bash
```

选 **3（hybrid）**，依次输入上行域名、下行域名（可选填 IPv4 优选 IP 或优选域名）。

安装完成后会输出**两条链接**：

| 链接 | 什么时候用 | 区别 |
| --- | --- | --- |
| **测试链接** | 下行域名还是**灰云**时 | 下行直连服务器、不带 ECH，用来先确认服务端正常 |
| **主链接** | 下行域名切换**橙云**后 | 下行经 Cloudflare（强制走 IPv4）并启用 ECH，日常使用这条 |

### 3. 放伪装站并切换 Cloudflare

1. 分别为 `/var/www/<上行域名>/` 和 `/var/www/<下行域名>/` 放上两个完全不同的静态站点（做法见
   [XHTTP · 放置伪装站点](xhttp.md#3-放置伪装站点)）。
2. 先用**测试链接**在客户端测通。
3. 登录 Cloudflare，按脚本打印的清单只对**下行域名**完成设置（详细说明见
   [XHTTP · 配置 Cloudflare](xhttp.md#4-配置-cloudflare仅使用-cdn-时)）：
   - SSL/TLS 选 **Full (strict)**；
   - 关闭 **Always Use HTTPS**；
   - 关闭 **Bot Fight Mode**（或给 XHTTP 路径加 WAF 跳过规则）；
   - 确认 **Encrypted ClientHello (ECH)** 已打开；
   - 如果下行用了 `h3`，确认 **HTTP/3 (with QUIC)** 已打开；
   - 确认只保留 `A` 记录，将下行域名切为 **橙云**（上行域名始终保持灰云；下行是 GET 流，无需开 gRPC）。
4. 切完橙云后，改用**主链接**正式连接。

---

## 客户端与选项说明

- **客户端要求**：必须使用较新的 Xray 内核（**2026-07 及以上**，如新版 v2rayN / v2rayNG），才能完整支持
  VLESS Encryption、XHTTP 上的 Vision、Padding 混淆和 ECH；mihomo 等其他内核未经验证。
- **网络要求**：客户端所在网络必须**同时具备 IPv4 和 IPv6**，缺一侧就无法建连。
- **固定项与可调项**：hybrid 固定启用 ECH、VLESS Encryption、Vision 和 XHTTP 混淆，无法关闭；
  ALPN（上下行可分别选 `h2`/`h3`）、TLS 指纹和 `--ech-config` 可在高级选项或命令行里调整，详见
  [CLI 参数参考](cli-reference.md)。

> 注：本方案生成的配置、链接及 IPv4/IPv6 分流均已在本地环境验证，但尚未在真实公网 IPv6 + 真实 Cloudflare 生产域名下做全链路压测。

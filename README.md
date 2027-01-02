# VLESS 一键安装脚本

一条命令在 Linux 服务器上部署 Xray VLESS 节点，并生成可直接导入客户端的 `vless://` 链接。
支持主流 systemd 发行版（Debian、Ubuntu、CentOS / RHEL / Fedora、openSUSE）和 Alpine Linux（OpenRC）。

## 选哪种方案？

| | REALITY | XHTTP | hybrid |
| --- | --- | --- | --- |
| 协议栈 | VLESS + REALITY + Vision | VLESS + XHTTP + TLS | VLESS Encryption + Vision + XHTTP |
| 域名 | 不需要 | 两个自有域名（全程 CDN 或下行 REALITY 时仅需一个） | 两个自有域名 |
| 流量形态 | 单条连接，Xray 直听 443 | 上下行拆成两条连接，Caddy 终止 TLS（下行可选 REALITY，可配合多机 `realm` 转发） | 上行 IPv6 直连，下行 IPv4 经 Cloudflare + ECH |
| Cloudflare CDN | 不支持 | 可选（上行或全程经过） | 下行固定经过 |
| 额外前提 | 无 | 无（多机转发需额外 VPS 跑 `--mode relay`） | 服务器有公网 IPv6；客户端同时有 IPv4 和 IPv6 |

**一句话选型：**

- **没域名、想最快用上** → 选 [REALITY](docs/reality.md)
- **有自有域名、想用真实证书并拆分上下行（或套 Cloudflare、或多台 VPS 分流转发）** → 选 [XHTTP](docs/xhttp.md)
- **服务器有 IPv6、想把上下行彻底拆开且不介意下行过 Cloudflare** → 选 [hybrid](docs/hybrid.md)

## 运行前准备

- root 或 `sudo` 权限，已安装 `bash` 和 `curl`，服务器能访问 GitHub；
- 云安全组放行端口：
  - **REALITY**：TCP 443
  - **XHTTP / hybrid**：TCP 80、443（如果手动改用 HTTP/3，还需放行 UDP 443）
- 上述端口未被其他程序占用（XHTTP / hybrid 允许端口正由 Caddy 占用）。

> [!IMPORTANT]
> 部署 **XHTTP** 或 **hybrid** 之前，先把域名解析到服务器，并在 Cloudflare 保持 **灰云（仅 DNS）**，
> 等脚本签完 HTTPS 证书再按提示切换橙云。

## 快速开始

在服务器上运行：

```bash
curl -fsSL https://raw.githubusercontent.com/MaplumeX/vless-xhttp-script/main/install.sh | sudo bash
```

Alpine Linux 默认没有 `bash` 和 `curl`，先补装：

```bash
sudo apk add --no-cache bash curl &&
  curl -fsSL https://raw.githubusercontent.com/MaplumeX/vless-xhttp-script/main/install.sh | sudo bash
```

也可以先克隆仓库再运行：

```bash
git clone https://github.com/MaplumeX/vless-xhttp-script.git
cd vless-xhttp-script
sudo ./install.sh
```

运行后按提示选 1 / 2 / 3 / 4，填入域名或目标地址即可（域名只填 `example.com`，不要带 `https://` 或路径）：

- **1. REALITY**：填一个借用的外部目标域名；
- **2. XHTTP**：选择是否走 Cloudflare、下行用自有域名 TLS 还是 REALITY，以及是否把上行/下行交给另一台转发机；
- **3. hybrid**：填上行域名、下行域名（可选填优选地址）；
- **4. 转发机（`realm`）**：直接粘贴落地机最后打印的一键命令，或在向导里填落地机 IP 与隔离端口。

所有高级选项（混淆、加密、ALPN、指纹、ECH）都已设好推荐默认值，直接回车即可；如果需要自定义，
可在向导的“修改高级选项”里调整。脚本在动系统前会先列出配置与检查结果，等你确认后再安装。

## 安装完成后

脚本结束时会打印节点信息和 `vless://` 导入链接。

> [!WARNING]
> 导入链接包含节点的全部连接凭据，请勿公开分享。

接下来按方案收尾：

- **REALITY**：把链接导入客户端就能直接连。
- **XHTTP / hybrid**：
  1. **放伪装站**：脚本只为每个域名创建空目录 `/var/www/<域名>/`，直接访问会返回 404，请放上互不相同的静态页面（详见 [XHTTP · 放置伪装站点](docs/xhttp.md#3-放置伪装站点)）；
  2. **配 Cloudflare**（如果走了 CDN）：按脚本最后打印的清单配好 SSL、WAF、ECH 等开关，再把需要代理的域名切为橙云。

**客户端版本提醒**：推荐带最新 Xray 内核的客户端（如 v2rayN、v2rayNG）。XHTTP 默认开启的混淆和
hybrid 所需的特性依赖较新的 Xray 内核（2026-07+）；旧客户端或 mihomo 若连不上，可在安装时关闭混淆或加密，
详见 [XHTTP 方案](docs/xhttp.md#默认开启的保护项与兼容性)。

## 同步模板、重装或切换方案

- **同步新模板（不让客户端链接失效）**：如果只是想同步脚本里更新的路由规则、Caddy / HAProxy 模板或 systemd 补丁，直接运行：

  ```bash
  curl -fsSL https://raw.githubusercontent.com/MaplumeX/vless-xhttp-script/main/install.sh | sudo bash -s -- --update
  ```

  默认**只同步配置模板、不升级程序**，并保留现有 UUID、密钥和 XHTTP 路径/混淆头；无破坏性变更时旧链接继续有效，只有在算法版本号升级或主动改动客户端参数时才会按最小范围更新并重新输出新的 `vless://` 链接。需要顺带升级 Xray / 路由数据（或转发机的 `realm`）时再加 `--upgrade`。
- **全新重装**：直接重跑脚本（不加 `--update` / `--keep-credentials`）会生成新的 UUID 和密钥，旧链接会失效；覆盖已有配置时**不保留备份**（交互模式下会先请你确认）。
- **REALITY → XHTTP / hybrid**，或 **XHTTP ↔ hybrid**：直接重跑脚本选新方案，然后按新方案改 DNS。
- **XHTTP / hybrid → REALITY**（或从 **XHTTP 下行 REALITY** / **转发机** 切回其他方案）：443 或 80 正被 Caddy、HAProxy 或 realm 占用，先停掉不再需要的服务再重跑脚本：

  ```bash
  systemctl disable --now caddy haproxy realm            # systemd（按需只停对应服务）
  rc-service caddy stop && rc-update del caddy default   # OpenRC / Alpine（haproxy / realm 同理）
  ```

## 脚本会改动什么

- 用官方脚本安装或更新 Xray，并按需通过系统包管理器安装 Caddy（systemd 下会移除 Caddy 对 `network-online.target` 的硬依赖，避免重启后起不来）；单机 XHTTP 下行 REALITY 时安装 HAProxy 做 443 四层 SNI 分流；转发机模式（`--mode relay`）下载静态 `musl` 版 `realm` 并注册 systemd / OpenRC 服务；
- 下载 Loyalsoldier 的 `geoip.dat` / `geosite.dat`，每周一 04:30 自动更新；
- 写入配置前自动做语法校验与端口检查；若本机启用了 UFW 或 firewalld，自动放行所需端口；
- 默认路由规则：**阻断常见广告域名**与**中国大陆域名和 IP**，Google 域名直连，其余流量直连（需要放开可自行修改配置中的 `routing.rules`）。

## 更多文档

- **按方案阅读**：[REALITY 方案](docs/reality.md) · [XHTTP 方案](docs/xhttp.md) · [hybrid 方案](docs/hybrid.md)
- **日常维护与排障**：[运维与排障](docs/operations.md)（文件路径、服务日志、常见连不上排查）
- **命令行参数与自动化**：[CLI 参数与 JSON 接口参考](docs/cli-reference.md)（非交互安装、`--check` 预检、`--json` 输出）

## 用 AI Agent 自动部署

仓库提供了给 AI Agent 使用的执行说明 [`skills/vless-deploy/SKILL.md`](skills/vless-deploy/SKILL.md)，
可由 Agent 完成预检、安装、为每个域名编写不同的伪装站以及后续排障：

- 读取 `AGENTS.md` 的工具（Codex、Cursor、GitHub Copilot 等）会自动找到这份说明；
- Claude Code 等支持 skill 目录的工具，可链接或复制 `skills/vless-deploy/`；
- 其他 Agent 可以直接把 raw 链接发给它：`https://raw.githubusercontent.com/MaplumeX/vless-xhttp-script/main/skills/vless-deploy/SKILL.md`。

之后直接告诉 Agent：“帮我在 `<服务器>` 上部署 XHTTP 节点，域名是 `...`”。覆盖已有配置或停用 Caddy 前，
Agent 都会先征得你同意。

---

请在遵守所在地法律法规及服务商使用条款的前提下使用本项目。不要公开分享导入链接、UUID 或私钥。

---
name: vless-deploy
description: 使用本仓库的 install.sh 在 Linux 服务器上部署、重装或切换 VLESS 节点（REALITY + Vision；XHTTP + TLS，可上下行分离或经过 Cloudflare CDN、可选 ECH；或 hybrid：VLESS Encryption + Vision + XHTTP，上行 IPv6 直连、下行 IPv4 经 Cloudflare + ECH），并为 XHTTP / hybrid 方案的每个域名各写一个不同的静态伪装站。当用户要求搭建/安装/重装节点、选择或切换 REALITY、XHTTP 与 hybrid 方案、生成或更换伪装站、排查节点连不上时使用。
---

# 用 install.sh 部署 VLESS 节点（Agent 执行手册）

本文档只定义 **Agent 的执行流程、安全红线和伪装站创作要求**。
完整参数列表、冲突规则和 `--json` 字段契约见 [`docs/cli-reference.md`](../../docs/cli-reference.md)（手边没有仓库时运行 `bash install.sh --help`）；常见故障排查细节见 [`docs/operations.md`](../../docs/operations.md)。

## 硬性红线

1. **禁止未授权破坏**：只有在用户明确同意后，才能传 `--force` / `--force-xray` / `--force-caddy` / `--force-haproxy` / `--force-realm`，或停用 Caddy / HAProxy / realm；不要擅自杀占用端口的进程；不要覆盖非空的 `/var/www/<域名>` 目录。
2. **凭据零落盘**：`--json` 输出包含 `vless://` 链接和密钥，**禁止写入文件、仓库、记忆或日志，禁止发给第三方**；只把 `links` 中的导入链接原样交给用户。
3. **禁止索要 Cloudflare 凭据**：不要向用户索要 Cloudflare 账号或 API Token，由用户自行按清单在控制台操作。
4. **不在本机误跑**：不确定目标主机时先问用户，绝不在本地开发机上执行安装。

---

## 0. 确认执行环境与非交互提权

- **就在目标服务器上**：直接执行 `sudo bash ./install.sh --json …`（`--json` 自动启用 `--non-interactive`）。
- **经 SSH 管理远端服务器**：始终加 `-o BatchMode=yes` 防止卡在主机指纹确认或密码提示，并通过 stdin 传入当前检出的脚本，保证版本一致：

  ```bash
  ssh -o BatchMode=yes <host> 'sudo bash -s -- --json --mode xhttp --up-domain … --down-domain …' < install.sh
  ```

  首次连接因未信任主机指纹失败时，先向用户确认指纹或让其自行加入 `~/.ssh/known_hosts`，不要跳过校验。
- **手边只有本文档、没有仓库检出**：先下载 `https://raw.githubusercontent.com/MaplumeX/vless-xhttp-script/main/install.sh` 并通读确认后再执行。
- **检查免密提权**：通过 stdin 管道跑 `sudo bash -s` 无法输入密码。先检查 `id -u; [ "$(id -u)" -eq 0 ] || sudo -n true`；失败则直接告知用户改用 root、配置免密 sudo 或由用户自己执行，不要硬跑卡死。

---

## 1. 确认方案、客户端兼容性与参数

用户没指定方案时，用三句话帮其选择：
- **REALITY**（`--mode reality`）：无域名、最快，借用外部站点 TLS；
- **XHTTP**（`--mode xhttp`）：自有真实证书、上下行可拆两域名，可选 `--cdn up` 或 `--cdn full`（Cloudflare）；下行也可改用 `--down-reality` 借用外部大站（单机由 HAProxy 在 TCP 443 按 SNI 分流）；还可通过 `--up-relay` / `--down-relay` 配合转发机（`--mode relay` 安装 `realm`）将上行、下行或双侧拆分到其他 VPS（落地机自动端口隔离 `20443`/`20444`/`10443` 并按来源 IP 收紧防火墙，搭配 `--down-reality` 时免 HAProxy）；
- **hybrid**（`--mode hybrid`）：上行 IPv6 直连、下行 IPv4 经 Cloudflare + ECH，上下行最难关联，但下行全走 CF 免费套餐且要求服务器有公网 IPv6、客户端同时有 IPv4 和 IPv6。

收集参数时的关键确认项（详细参数见 `docs/cli-reference.md`）：

- **REALITY**：需要一个外部目标域名 `--domain`（不需要解析到本机）；NAT / 多出口环境可用 `--address` 指定连接地址；不能用 `--fingerprint unsafe`。
- **XHTTP / hybrid 部署前必问**：
  1. **客户端与内核版本**：默认启用 XHTTP 混淆（`--xpadding-obfs on`），走 CDN 时还默认启用 ECH 与 VLESS Encryption + Vision，需要较新的 Xray 内核（**2026-07+**，如新版 v2rayN / v2rayNG）。如果用户用旧客户端或 mihomo，XHTTP 应提前确认是否加 `--xpadding-obfs off` / `--vless-enc off` / `--no-ech`（关闭 `--vless-enc` 时提醒用户 Cloudflare 可见 UUID 和目标地址）；hybrid 固定启用上述全部特性，不支持关闭。
  2. **DNS 准备**：执行前所有自有域名必须保持 **灰云（仅 DNS）**。使用 `--down-reality` 时只需解析上行域名，另选一个与上行域名不同的外部目标域名（不要解析到本机），仅支持 `h2` 且不能用 `--fingerprint unsafe`；`hybrid` 上行域名只配 `AAAA`、下行域名只配 `A`（建议不同主域名），可选 IPv4 `--cdn-address`。
  3. **ALPN 与指纹（仅用户主动提出时提醒）**：启用 `h3`（`--alpn`/`--up-alpn`/`--down-alpn`）时提醒放行 UDP 443，且 uTLS 指纹对 `h3` 不生效；要求 `--fingerprint unsafe` 时提醒官方不推荐且走 CDN 易被风控。

---

## 2. 只读预检（`--check --json`）

安装或更新前先跑只读预检，不装包、不改系统，一次拿到环境、端口、已有配置、公网 IP 和 DNS 状态：

```bash
sudo bash ./install.sh --check --json --mode <reality|xhttp|hybrid> <已确定的参数>
# 已部署节点同步最新模板前预检（默认不升级程序，会提前返回 client_changed 与 client_changes）
sudo bash ./install.sh --check --update --json
```

按返回的 JSON 处理（stderr 为日志，stdout 为单行 JSON）：

- `blockers` 非空（退出码 1）：必须先向用户汇报并解决：
  - 443 或 80 被 Caddy、HAProxy、realm 或 Xray 占着（如切换方案）：征得用户明确同意后才执行对应的停用命令（systemd：`systemctl disable --now <服务>`；OpenRC：`rc-service <服务> stop && rc-update del <服务> default`）；
  - `hybrid` 缺公网 IPv6 或端口被其他程序占用：告知用户具体原因/进程，不要擅自杀进程。
- `overwrite_required` 与 `existing`：
  - `overwrite_required.xray` 为 `true`：已有 Xray 配置；
  - `overwrite_required.caddy` 为 `true`：存在**非本脚本生成**的 `/etc/caddy/Caddyfile`（可能跑着用户其他网站，必须单独重点提醒）；
  - `overwrite_required.haproxy` 为 `true`：存在**非本脚本生成**的 `/etc/haproxy/haproxy.cfg`（可能跑着用户其他转发规则，必须单独重点提醒）；
  - `overwrite_required.realm` 为 `true`：存在**非本脚本生成**的 `/etc/realm/config.toml`（可能跑着用户其他转发规则，必须单独重点提醒）；
  - `existing.non_empty_site_dirs` 非空：已有伪装站目录内有文件，不要擅自覆盖。
- `warnings` 与 `detected`：把 DNS 不匹配、REALITY 目标站检查提醒，以及需要放行的云安全组端口（REALITY：TCP 443；XHTTP：TCP 80/443；hybrid：IPv4 + IPv6 的 TCP 80/443；启用 `h3` 时加对应 UDP 443）一并告知用户。

---

## 3. 执行安装（`--json`）

始终传 `--json`（自动启用 `--non-interactive`，stdout 只返回单行 JSON）：

```bash
sudo bash ./install.sh --json --mode <reality|xhttp|hybrid> <参数...>
```

- **细粒度覆盖授权**：只在用户明确同意后才加覆盖参数，不要自动重试追加：
  - 仅同意覆盖 Xray、保留非托管 Caddy / HAProxy → 只加 `--force-xray`；
  - 仅同意覆盖非托管 Caddyfile → 加 `--force-caddy`；
  - 仅同意覆盖非托管 HAProxy 配置 → 加 `--force-haproxy`；
  - 仅同意覆盖非托管 realm 配置 → 加 `--force-realm`；
  - 全部明确同意 → 加 `--force`。
- **多机转发顺序**：先在落地机安装（带 `--up-relay` / `--down-relay`），从落地机 JSON 的 `relay_commands` 取出对应的 `--mode relay` 参数，再在各转发机上先跑 `--check --json` 预检并执行 `--json` 安装（`relay_commands` 不含任何密钥）；转发机启动后会自动验证落地机证书签发与端到端连通性。
- **跳过证书等待**：若已知 DNS 未生效或仅预部署，可加 `--skip-https-check` 避免等待 90 秒，并在汇报时明确说明证书状态。
- **同步已部署节点模板（`--update --json`）**：用户只要求同步最新模板（如路由规则、Caddy/HAProxy 模板）且尽量不破坏客户端链接时，先跑 `--check --update --json` 确认 `client_changed` 与 `client_changes`；若存在客户端破坏性变更或需要 `--upgrade` / `--rotate`，先征得用户同意再执行 `--update --json`（`client_changed` 为 `false` 时 `links` 为空，无需让用户重导链接；为 `true` 时将新 `links` 原样交给用户）。
- **直接读取 JSON 结果**：从 `links`、`relay_commands`、`credentials.xhttp_path`、`files.site_dirs`、`checks.https`、`checks.udp_443_listening`、`warnings`（以及更新时的 `client_changed`、`client_changes`）获取结果，无需解析终端文本或额外 `grep` 配置。

---

## 4. XHTTP / hybrid：创作与验证伪装站

脚本只创建空目录 `/var/www/<域名>`（访问首页返回 404）；若目录非空，先问用户是否更换，不擅自覆盖。

### 选题原则

最容易露馅的不是流量画像，而是**页面一看就是空壳**。目标只有一个：**内容真实自洽、所见即所得**。

- **只选纯文本与站内小文件就能自然成立的题材**：
  - 个人博客、随笔、读书/观影笔记、游记或生活爱好（厨艺、园艺、木工、骑行、无线电等），首页列表点进去都是完整正文；
  - 个人技术备忘、课程笔记、配置清单、排坑记录；
  - 小型命令行脚本/工具发布页，附带真实存在的小文件（`.sh`、`.py`、`.conf`、`.txt`、`.csv`、`.patch` 和真实 `sha256sum`）；
  - 极简个人主页或专题资料归档。
- **明确避坑**：
  - 不冒充大平台（视频站、网盘、CDN、知名软件官网）；
  - 不做没有真实照片的摄影站（绝不用几何 SVG 冒充照片），不做没音频的播客站，不写“大包按需提供”或假的无鉴权上传 API 文档；
  - 贴合域名字面意思、每次部署随机选不同领域（用户指定了题材时按用户要求）。

### 硬性创作要求

- **所见即所得，拒绝空壳与元叙事**：列出的每篇文章、笔记、下载项必须真实可点开/下载，校验和必须对真实文件跑 `sha256sum`；**不要对着访客解释网站设定**（不要写“本站纯静态手写无后台”“非商业手工维护”“为什么首页这么短”之类的话）。
- **两个站点彻底不同**：不仅主题、配色、文案不同，**网站形态、信息架构和口吻**也要明显错开（例如一个按时间排的博客 + 完整长文，另一个带侧边目录或纯单栏的小工具/资料归档），不共用 CSS 模板，绝不互相链接。
- **自然克制（去 AI 味）**：不要大号 Hero 横幅、三列圆角阴影卖点卡片、状态绿点/徽章、渐变按钮、装饰性 Emoji；不要“轻量高效、安全可靠、零依赖”式排比、不要强塞文艺金句、不要字数严格对齐或编造整齐的日期序列。语言随用户或域名语种。
- **每次重新创作**：不复用历史站点或固定模板。
- **多页、纯静态、自包含**：至少 1 个首页 + 2～4 个内容扎实的子页面，相对链接互通；仅用 HTML/CSS（加极简内联 SVG favicon 和站内真实小文件），不加载外部字体/CDN/统计，不写 JS。
- **禁止出现**：冒充真实品牌/机构/个人；照搬第三方内容；登录/注册/支付表单或虚构商品评价；代理/VPN/Xray 等字眼；XHTTP 路径（`credentials.xhttp_path`）或其链接；`lorem ipsum` / “建设中”占位符。
- **修复权限**：写完后务必执行 `sudo chmod -R u=rwX,go=rX /var/www/<域名>`，确保 Caddy 可读。

### 必做验证

对每个域名执行（证书未就绪时 `curl` 可临时加 `-k`；`path` 取第 3 节 JSON 的 `credentials.xhttp_path`）：

```bash
d=<域名>
for p in / /<子页面1> /<子页面2>; do
  curl -s -o /dev/null -w "$p %{http_code} %{content_type}\n" --resolve "$d:443:127.0.0.1" "https://$d$p"
done
curl -s -o /dev/null -w '%{http_code}\n' --resolve "$d:443:127.0.0.1" "https://$d/no-such-page"   # 期望 404
grep -rlF "$path" /var/www/<上行域名> /var/www/<下行域名> && echo "泄露了 XHTTP 路径！"
sha256sum /var/www/<上行域名>/index.html /var/www/<下行域名>/index.html                              # 双域名时必须不同
```

校验站内所有相对链接无死链（无输出即通过）：

```bash
cd /var/www/<域名> && find . -name '*.html' | while read -r f; do
  grep -oE '(href|src)="[^"]*"' "$f" | cut -d'"' -f2 |
    grep -vE '^([A-Za-z][A-Za-z0-9+.-]*:|#|$)' | sed 's/[?#].*//' |
    while read -r p; do
      case "$p" in /*) t=".$p" ;; *) t="$(dirname "$f")/$p" ;; esac
      [[ "$t" == */ ]] && t="${t}index.html"
      [[ -e "$t" ]] || echo "$f → 缺失：$p"
    done
done
```

要求：所有页面返回 `200` 且 HTML 为 `text/html`，站内文件返回 `200`，不存在路径返回 `404`，零死链，零路径泄露。

---

## 5. 经过 CDN 时的收尾配合（`--cdn up` / `--cdn full` / `hybrid`）

1. **灰云阶段先测源站**：
   - `--cdn up`：让用户先测直连链接；
   - `--cdn full`：默认开了 ECH，灰云阶段无法用主链接测，由 Agent 用 `curl --resolve <域名>:443:127.0.0.1 https://<域名>/` 确认 Caddy 正常（仅 `--no-ech` 且无 `--cdn-address` 时灰云阶段可直连测）；
   - `hybrid`：让用户先用**测试链接**确认服务端通畅。
2. **引导用户在 Cloudflare 控制台配置**：Full (strict)、关闭 Always Use HTTPS、关闭 Bot Fight Mode 或加 WAF 跳过规则、确认 ECH 已开（若用 `h3` 确认 HTTP/3 已开），再把经 CDN 的域名切为橙云（`--cdn up` 和 `hybrid` 的直连域名保持灰云）。
3. **验证切换生效**（Alpine/musl 上 `getent ahosts` 可能不可用，退回 `getent hosts`）：
   - `{ getent ahosts <CDN域名> || getent hosts <CDN域名>; }` 返回 Cloudflare IP；
   - `curl -sI https://<CDN域名>/` 响应头包含 `cf-ray`；
   - `--cdn up` 时确认下行域名仍解析到本机 IP。
4. **让用户实测 CDN / 主链接**。若不通，按 [`docs/operations.md`](../../docs/operations.md) 对应条目定位。

---

## 6. 部署后健康检查与汇报

确认服务运行且配置有效：
- `systemctl status xray caddy haproxy --no-pager`（未用 `--down-reality` 时省略 `haproxy`；OpenRC 分别运行 `rc-service <服务> status`）；
- `/usr/local/bin/xray run -test -config /usr/local/etc/xray/config.json`；
- XHTTP / hybrid 再跑 `caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile`；使用 `--down-reality` 时另跑 `haproxy -c -f /etc/haproxy/haproxy.cfg`；
- 若本地测 XHTTP 反代，`curl --resolve <域名>:443:127.0.0.1 https://<域名><path>/x` 返回 502 说明 Xray 未启动。

最后简明向用户汇报：
- 采用的方案和域名；
- 脚本输出的全部 `vless://` 链接（原样给出，标清各自用途，以及哪些链接要等切橙云后才可用）；
- 每个伪装站的主题与页面清单；
- 预检与安装中的提醒（DNS、证书状态、需用户自行放行的云安全组端口）；
- 尚未验证的部分（例如未用真实客户端实测连接）。

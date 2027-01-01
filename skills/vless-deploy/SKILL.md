---
name: vless-deploy
description: 使用本仓库的 install.sh 在 Linux 服务器上部署、重装或切换 VLESS 节点（REALITY + Vision；XHTTP + TLS，可上下行分离或经过 Cloudflare CDN、可选 ECH；或 hybrid：VLESS Encryption + Vision + XHTTP，上行 IPv6 直连、下行 IPv4 经 Cloudflare + ECH），并为 XHTTP / hybrid 方案的每个域名各写一个不同的静态伪装站。当用户要求搭建/安装/重装节点、选择或切换 REALITY、XHTTP 与 hybrid 方案、生成或更换伪装站、排查节点连不上时使用。
---

# 用 install.sh 部署 VLESS 节点

本仓库的 `install.sh` 支持三种方案：

| 方案 | `--mode` | 需要用户提供 | 前端 |
| --- | --- | --- | --- |
| VLESS + REALITY + Vision | `reality` | 一个 REALITY 目标域名（别人的站点，不需要解析到本机） | Xray 直接监听 443 |
| VLESS + XHTTP + TLS | `xhttp` | 两个不同的、已解析到本机的自有域名（`--cdn full` 时一个） | Caddy 监听 80/443，Xray 只监听 `127.0.0.1:30001` |
| VLESS Encryption + Vision + XHTTP（上行 IPv6 直连，下行 IPv4 经 Cloudflare + ECH） | `hybrid` | 两个不同的自有域名（上行只配 AAAA，下行只配 A 且托管在 Cloudflare）；本机公网 IPv6 | 同 `xhttp` |

脚本的完整行为见仓库根目录的 `README.md`，以及 `docs/` 下各方案的详细说明（`reality.md`、`xhttp.md`、
`hybrid.md`、`operations.md`）；本文档只规定 agent 怎样安全地执行它，以及
怎样完成脚本刻意留给人做的部分：XHTTP 和 hybrid 方案的伪装站。

## 0. 先弄清楚在哪台机器上执行

- agent 就运行在目标服务器上：直接 `sudo bash ./install.sh --json …`（`--json` 自动启用 `--non-interactive`）。
- agent 在本地、服务器通过 SSH 访问：始终加 `-o BatchMode=yes` 避免 SSH 卡在首次连接的主机指纹确认或密码提示；把本仓库的脚本通过标准输入传过去，保证执行的是当前检出的版本，而不是 GitHub 上的版本：

  ```bash
  ssh -o BatchMode=yes <host> 'sudo bash -s -- --json --mode xhttp --up-domain … --down-domain …' < install.sh
  ```

  后续的检查和写伪装站文件同样通过 `ssh -o BatchMode=yes <host> '…'` 执行。
  如果首次连接主机导致 `BatchMode=yes` 因未信任主机指纹而报错，先向用户确认服务器指纹或让用户自行将其加入 `~/.ssh/known_hosts`，不要盲目跳过校验。
- 手边没有本仓库的检出（例如只拿到了这份说明）：先下载脚本并通读一遍，确认内容后再执行：

  ```bash
  curl -fsSL https://raw.githubusercontent.com/MaplumeX/vless-script/main/install.sh -o install.sh
  ```

- 确认非交互提权可用：通过标准输入管道执行 `sudo bash -s` 时无法交互输入密码。如果登录用户不是 `root`（`id -u` 不为 0），先检查 `sudo -n true`；失败时说明远端 `sudo` 需要密码，直接告知用户（让用户改用 root、配置免密 sudo 或由用户自己执行命令），不要硬跑导致卡死。
- 不知道目标主机时询问用户；不要猜测，也不要在本地开发机上执行安装。

## 1. 确定方案和参数

用户没说用哪种方案时，用一两句话说明区别后让用户选：

- REALITY：无需域名，部署最快；依赖 uTLS 指纹模拟和借用目标站点。
- XHTTP：需要两个域名，使用自己的真实证书，上行和下行拆到两条连接；
  多一层 Caddy，开销略高。
- hybrid：在 XHTTP 的基础上，上行走 IPv6 直连，下行走 IPv4 经 Cloudflare 并启用 ECH，VLESS 层
  固定启用 Encryption 和 Vision。上下行最难关联，Cloudflare 也看不到 VLESS 头部；代价是大流量的
  下行经过 Cloudflare 免费套餐（晚高峰可能慢、有服务条款风险），并且需要本机公网 IPv6、客户端网络
  同时有 IPv4 和 IPv6，以及较新的 Xray 内核。

然后收集参数。REALITY 要一个目标域名。XHTTP 先问清楚 CDN 方式（只支持 Cloudflare），
再按方式收集域名：

| 用户的诉求 | 参数 | 域名 |
| --- | --- | --- |
| 不经过 CDN（默认） | 不加，或 `--cdn none` | `--up-domain`、`--down-domain`，两者必须不同 |
| 上下行更难关联，大流量仍直连 | `--cdn up` | 同上；上行域名之后切橙云，下行保持灰云 |
| 本机 IP 已被封，或不想暴露 IP | `--cdn full` | 只要一个，用 `--domain` 传入 |

经过 CDN 时：
- 用户有优选 IP 或优选域名，就加 `--cdn-address`；
- 脚本默认启用 ECH（握手中隐藏真实域名，避免 SNI 暴露触发举报）。要告诉用户：客户端必须支持
  ECH，否则连不上；ECH 只作用于经过 Cloudflare 的那一段。用户的客户端或网络不支持 ECH 时，
  加 `--no-ech` 关闭；
- 脚本默认启用 VLESS Encryption + Vision（`--vless-enc on`），所有链接都会带上 `encryption=` 和
  `flow=`，需要较新的 Xray 内核。用户的客户端不支持时，加 `--vless-enc off`，并告诉用户这样
  Cloudflare 能看到 UUID 和访问目标；
- 执行脚本前，所有域名都必须是灰云，否则证书签不下来。

全部 XHTTP 方案默认启用混淆（`--xpadding-obfs on`，用随机自定义请求头和 `tokenish` 替换默认的
`x_padding=XXXX…`，并把 Session ID 和 Seq 从 URL 路径移入随机请求头），需要较新的 Xray 内核
（2026-07+）。部署 XHTTP / hybrid 前，**先向用户确认客户端软件和内核版本**（例如使用最新 Xray 内核的
v2rayN/v2rayNG，还是旧客户端 / mihomo）：旧客户端或第三方内核不支持时，XHTTP 可提前加
`--xpadding-obfs off`（以及按需加 `--vless-enc off` / `--no-ech`），避免装完连不上再重装。

不经过 CDN 时默认不启用 VLESS Encryption；用户明确想要 Vision 的填充时，可以加 `--vless-enc on`。

hybrid 收集 `--up-domain` 和 `--down-domain`（建议用不同的主域名），可选 `--cdn-address`（不能是
IPv6）。它固定启用 ECH、VLESS Encryption、Vision 和 Padding 混淆，传入 `--cdn`、`--no-ech`、
`--vless-enc off` 或 `--xpadding-obfs off` 会**直接报错退出**。执行前要和用户确认 DNS：上行域名只配指向本机 IPv6 的 AAAA，
下行域名只配指向本机 IPv4 的 A，两者都先保持灰云。
REALITY 方案在 NAT 或多出口环境下，可以额外用 `--address` 指定客户端实际连接的地址。

XHTTP 和 hybrid 方案的 ALPN 默认在上下行都为 `h2`（TCP + TLS），可用命令行参数调整：
`--alpn h2|h3` 同时设置上下行，`--up-alpn h2|h3` 与 `--down-alpn h2|h3` 可分别覆盖上行和下行
（`--cdn full` 时传入 `--down-alpn` 会直接报错）。用户要求启用 `h3` 时，要提醒其确认云安全组放行 UDP 443，
并说明 uTLS 指纹（`--fingerprint`）对 `h3` 连接不生效、部分网络可能对 UDP/QUIC 限速。

客户端 TLS 指纹默认是 `chrome`，这是 Xray 官方推荐的主流做法，一般不用改。用户明确
希望不用 uTLS 时，XHTTP / hybrid 方案可以加 `--fingerprint unsafe`（原生 Go TLS）。这时要告诉
用户：Xray 官方不推荐这样做，非 Xray 内核的客户端也可能不认识这个值，经过 Cloudflare CDN 时
更不建议使用。REALITY 方案不能用 `unsafe`（传入会直接报错）。连接出现握手卡顿时，可以试试 `--fingerprint firefox`。

## 2. 部署前检查（只读）

先确认具备 root 或免密 sudo，然后直接调用 `install.sh` 内置的只读预检模式（`--check --json`）。
它不会安装软件包，也不会改动任何文件或服务，一次返回环境、端口占用、已有配置、公网 IP、DNS 和
REALITY 目标站点的完整结构化结果：

```bash
id -u; [ "$(id -u)" -eq 0 ] || sudo -n true
# 本地执行（远端则用 ssh -o BatchMode=yes <host> 'sudo bash -s -- --check --json …' < install.sh）
sudo bash ./install.sh --check --json --mode <reality|xhttp|hybrid> <已确定的参数>
```

检查返回的 JSON（stderr 为人类可读日志，stdout 为单个 JSON 对象）：

- `blockers` 非空（退出码为 1）：存在阻止安装的硬错误，先告诉用户并解决后再继续：
  - 443 被 Caddy 占用而用户要装 REALITY（从 XHTTP / hybrid 切回 REALITY）：先征得用户同意，
    再执行 `systemctl disable --now caddy`（OpenRC：`rc-service caddy stop && rc-update del caddy default`）。
    Caddy 上可能还托管着别的站点，不要擅自停掉；
  - `hybrid` 未检测到本机公网 IPv6：无法部署 hybrid，需先开启公网 IPv6 或改选其他方案；
  - 其他进程占用了 TCP 80 / 443 / 30001（或启用 `h3` 时的 UDP 443）：告知用户具体进程，不要擅自杀进程。
- `overwrite_required`（含 `xray` 和 `caddy` 两个独立布尔值）与 `existing`：
  - `overwrite_required.xray` 为 `true`：存在已有 Xray 配置；
  - `overwrite_required.caddy` 为 `true`：存在**非本脚本生成**的 `/etc/caddy/Caddyfile`（其中可能运行着用户的其他业务站点，风险更高，必须单独说明）；
  - `existing.non_empty_site_dirs` 非空：已有伪装站目录内已有文件，脚本和 agent 都不要擅自覆盖。
- `warnings` 与 `detected`：把其中的 DNS 不匹配、REALITY 目标站检查告警（`detected.reality_target`）告知用户，并按方案提醒云安全组需放行的端口（REALITY：TCP 443；XHTTP：TCP 80/443，启用 `h3` 时加 UDP 443；hybrid：IPv4 与 IPv6 的 TCP 80/443，对应协议栈启用 `h3` 时加 UDP 443）。

## 3. 执行脚本

agent 执行时**推荐始终加上 `--json`**（自动启用 `--non-interactive`）。即使工具分配了 PTY（存在 `/dev/tty`），
也不会触发任何交互提示；安装日志全部输出到 stderr，stdout 只输出单个合法 JSON 对象（出错时同样返回
`{"action":"install","ok":false,"error":"..."}` 并以非 0 退出）：

```bash
sudo bash ./install.sh --json --mode reality --domain <目标域名> [--address <地址>]
sudo bash ./install.sh --json --mode xhttp --up-domain <上行域名> --down-domain <下行域名> \
  [--cdn up [--cdn-address <优选地址>] [--no-ech]] [--vless-enc on|off] [--xpadding-obfs on|off] \
  [--alpn h2|h3] [--up-alpn h2|h3] [--down-alpn h2|h3] [--skip-https-check]
sudo bash ./install.sh --json --mode xhttp --cdn full --domain <域名> [--cdn-address <优选地址>] [--no-ech] \
  [--vless-enc on|off] [--xpadding-obfs on|off] [--alpn h2|h3] [--up-alpn h2|h3] [--skip-https-check]
sudo bash ./install.sh --json --mode hybrid --up-domain <上行域名> --down-domain <下行域名> \
  [--cdn-address <IPv4 优选地址>] [--alpn h2|h3] [--up-alpn h2|h3] [--down-alpn h2|h3] [--skip-https-check]
```

- **细粒度覆盖授权**：
  - 只有用户明确同意覆盖已有配置后，才能传覆盖参数；不要自行重试添加。
  - 若用户只同意覆盖旧 Xray 配置、未同意覆盖非本脚本生成的 `/etc/caddy/Caddyfile`，**只加 `--force-xray`**（保留对非托管 Caddy 配置的保护）；
  - 若仅需覆盖非托管 Caddyfile，加 `--force-caddy`；两者都经用户明确同意覆盖时，再加 `--force`。
- **结构化结果读取**：从 stdout 的 JSON 直接获取 `links`（含每条链接的 `type`、`name`、`uri`）、`credentials.xhttp_path`、`files.site_dirs`、`checks.https`（逐域名标注 `ready` / `timeout` / `skipped`）、`checks.udp_443_listening` 与 `warnings`，无需再解析带颜色文本或额外 `sudo grep` 读取 `config.json`。
- `--skip-https-check`：XHTTP / hybrid 安装完成后默认会合并等待最多 90 秒确认所有域名的 HTTPS 证书就绪；如果已知 DNS 尚未生效或仅预部署服务器，可以加上此参数跳过等待，避免拖长执行时间。若跳过等待，写完伪装站后要明确向用户汇报证书是否已就绪。
- 脚本会安装软件包、改防火墙规则、启动服务，这些都在用户要求部署的范围内。除此之外
  不要改动机器上的其他配置。
- 脚本 stdout 输出的 JSON 中包含 `vless://` 导入链接与密钥凭据：**不要把这段输出重定向写入任何文件、仓库、记忆或日志，也不要发给第三方服务**；只把 `links` 中的导入链接原样交给用户。

## 4. XHTTP / hybrid 方案：写伪装站

脚本只为每个域名创建一个空目录 `/var/www/<域名>`（通常是上行和下行两个；`--cdn full`
时只有一个），Caddy 把它们作为各自的站点根目录。目录为空时首页返回 404，伪装站需要 agent 来写。
目录已经存在且有内容时，脚本不会动它；agent 也不要覆盖，先问用户。

### 选题方向

伪装页只对主动探测有用，最先暴露问题的往往不是流量画像，而是**页面本身一看就像空壳**。
因此首要目标是**内容真实自洽、所见即所得**，而不是为了迎合上行/下行流量特征去硬凹不存在的接口或离线大文件。

- **只选纯文本和站内小文件就能自然成立的题材**：
  - 个人博客、随笔、读书/观影记录、游记或生活爱好笔记（厨艺、园艺、木工、骑行、无线电等），首页是文章列表，点进去是完整可读的正文；
  - 个人技术备忘、课程复习笔记、配置清单或排坑记录；
  - 小型命令行工具或脚本的说明与发布页，附带站内真实存在的小文件（如 `.sh`、`.py`、`.conf`、`.txt`、`.csv`、`.patch`、更新日志和由这些真实文件算出的校验和）；
  - 极简个人主页、项目索引或专题资料整理。
- **不要装成大型高流量平台**，例如视频站、网盘、CDN、知名软件的官方下载站。
- **不要做依赖真实大媒体文件或后端的空壳站**：
  - 不要做没有真实照片的摄影作品集（绝对不要用几何 SVG 假装照片缩略图），也不要做没有真实音频的播客站；
  - 不要真的托管大文件（会招来真实下载流量和版权风险），但也不要写“大包不常驻在线、按需提供”这类自相矛盾的说辞；
  - 不要为了圆“上行 POST 流量”而硬编一个公开的无鉴权上传 API 文档（实际请求不通，反而露馅）。
- **呼应域名、随机选材**：题材要和域名的字面意思自然贴合（例如 `blog.` 就写真正有完整文章的博客，`file.`/`dl.` 可放真实可用的小脚本或纯文本资料归档）。每次部署随机挑选不同领域；用户指定了题材时，以用户的为准。

### 要求

- **所见即所得，拒绝空壳与元叙事**：
  - 页面上列出的每一篇文章、笔记、脚本或下载项，都必须真实存在、能点开完整阅读或下载；不要放点不开的“草稿标题列表”，不要手编截断的假哈希（如 `7f1c9a2e…1b`），如果要给校验和就对真实文件跑 `sha256sum`。
  - **不要对着访客自我解释**：不要写“为什么首页这么短”“本站全部是手写静态页、没有数据库和后台”“非商业用途、页面手工更新”“几点克制”这类解释网站设定的内容。真实站长直接放作品或文章，不会反复强调自己是个纯静态小站。
- **两个站点在“形态”上彻底区分**：
  - 不仅主题、配色、文案、文件名不同，**网站形态、信息架构和写作口吻**也要明显不同，不共用 CSS 或模板，也不互相链接。
  - 不要把两个站写成同一个骨架（例如都是“顶部站名+副标题+4 个横排导航 → 导语+表格+`<pre>`+列表 → `站名 · xxx · xxx` 页脚”）。可以把不同形态错开组合，比如一个做按时间排列的完整文章博客（首页列表 + 几篇完整长文），另一个做带侧边目录或纯单栏的工具/资料归档页（直接提供可下载的小文件与用法说明）。
- **克制排版与自然文风（去 AI 味）**：
  - 避免 SaaS/展示页套路：不要动辄做大号 Hero 横幅、三列圆角阴影卖点卡片、状态绿点/徽章、渐变按钮或装饰性 Emoji。真实个人小站的 CSS 通常很克制，几十行干净的排版样式就够了。
  - 避免宣传腔与工整排比（如“轻量高效、安全可靠、零依赖”）、不要每页硬插一句文艺金句、不要让每个列表项或卡片字数严格对齐、不要编造整齐规律的日期序列。
  - 语言按用户的偏好；没有偏好时，跟域名或用户的交流语言保持一致。
- **每次部署都重新创作**：不要复用以前写过的站点，也不要套用固定模板。否则所有用这个
  仓库部署的节点首页都一样，扫描时就成了一眼可识别的特征。
- **多页面且内容扎实**：至少一个首页和 2～4 个子页面（例如几篇真正写完的文章、说明页或主题分页），页面之间用相对链接互相导航；正文要有具体、完整的信息，而不是几句空泛概括。
- **纯静态、完全自包含**：只用 HTML 和 CSS（以及站内真实存在的纯文本/脚本等小文件）；favicon 可用极简内联 SVG。不加载外部字体、CDN 或统计脚本，不需要 JavaScript。
- **以下内容禁止出现**：
  - 冒充真实的公司、品牌、机构或个人（名称、Logo、商标、版权声明都不行）；
  - 照搬第三方网站的内容；
  - 登录框、注册或支付表单，虚构的商品、价格或评价；
  - 与代理、翻墙、VPN、Xray 相关的任何字眼；
  - XHTTP 路径或指向它的链接（路径在 `/usr/local/etc/xray/config.json` 的
    `xhttpSettings.path`）；
  - lorem ipsum、"建设中"之类的占位文本。
- **权限**：脚本设置了 `umask 077`，agent 用 `root` / `sudo` 写文件时也要注意权限。
  写完后执行 `sudo chmod -R u=rwX,go=rX /var/www/<域名>`，保证 Caddy 用户能读到。

### 验证

每个域名都要检查（只有一个域名时，跳过下面“两者必须不同”那一行）。证书未就绪时，可以先带 `-k` 测试内容；
`path` 可直接取第 3 节 JSON 返回的 `credentials.xhttp_path`（单独更换伪装站时，再通过 `sudo grep` 从
`/usr/local/etc/xray/config.json` 读取）：

```bash
d=<域名>
for p in / /<子页面1> /<子页面2>; do
  curl -s -o /dev/null -w "$p %{http_code} %{content_type}\n" --resolve "$d:443:127.0.0.1" "https://$d$p"
done
curl -s -o /dev/null -w '%{http_code}\n' --resolve "$d:443:127.0.0.1" "https://$d/no-such-page"   # 期望 404
# path 使用第 3 节 JSON 中的 credentials.xhttp_path；单独更换伪装站时可用下一行读取：
# path=$(sudo grep -o '"path": *"[^"]*"' /usr/local/etc/xray/config.json | cut -d'"' -f4)
grep -rlF "$path" /var/www/<上行域名> /var/www/<下行域名> && echo "泄露了 XHTTP 路径！"
sha256sum /var/www/<上行域名>/index.html /var/www/<下行域名>/index.html                    # 两者必须不同
```

站内的相对链接也要逐个检查，确认所有页面与站内文件都能打开：

```bash
cd /var/www/<域名> && find . -name '*.html' | while read -r f; do
  grep -oE '(href|src)="[^"]*"' "$f" | cut -d'"' -f2 |
    grep -vE '^([A-Za-z][A-Za-z0-9+.-]*:|#|$)' | sed 's/[?#].*//' |
    while read -r p; do
      case "$p" in /*) t=".$p" ;; *) t="$(dirname "$f")/$p" ;; esac
      [[ "$t" == */ ]] && t="${t}index.html"
      [[ -e "$t" ]] || echo "$f → 缺失：$p"
    done
done   # 没有输出即全部正常
```

所有 HTML 页面都要返回 200 且内容类型为 `text/html`，引用的站内小文件都要真实存在并返回 200；
不存在的页面返回 404；XHTTP 路径没有出现在任何文件里。

## 4.5 XHTTP / hybrid 方案：经过 CDN 时的收尾工作

使用 `--cdn up`、`--cdn full` 或 hybrid 方案时，脚本会打印一份 Cloudflare 设置清单，并输出以下链接：

- `--cdn up`：直连链接、上行 CDN 链接、全程 CDN 应急链接；
- `--cdn full`：一条全程 CDN 链接；
- hybrid：主链接（下行经 Cloudflare + ECH）和测试链接（下行直连、不带 ECH）。

agent 不需要、也不应该向用户索要 Cloudflare 账号或 API Token。按下面的顺序带用户完成：

1. 先确认服务端正常：
   - `--cdn up`：把直连链接交给用户，让用户确认能连上；
   - `--cdn full`：默认启用 ECH，域名在灰云阶段无法用主链接测试，先用
     `curl --resolve <域名>:443:127.0.0.1 https://<域名>/` 确认 Caddy 正常；仅在显式加了 `--no-ech`
     且没指定 `--cdn-address` 时，CDN 链接会在灰云阶段直连本机，可以先测一次；
   - hybrid：在下行域名还是灰云时，让用户用测试链接确认能连上。
2. 让用户按清单逐项完成 Cloudflare 设置：Full (strict)、关闭 Always Use HTTPS、关闭
   Bot Fight Mode 或添加 WAF 跳过规则；启用 ECH 时，确认边缘证书中的 ECH 开关已打开。
   最后把经过 CDN 的域名切换为橙云。`--cdn up` 时下行域名必须保持灰云。
3. 用户切换完成后，由 agent 验证（Alpine/musl 的 `getent` 可能不支持 `ahosts`，失败时退回 `getent hosts`）：
   - `{ getent ahosts <经过 CDN 的域名> || getent hosts <经过 CDN 的域名>; }` 应返回 Cloudflare 的 IP；
   - `curl -sI https://<经过 CDN 的域名>/` 的响应头中应有 `cf-ray`；
   - `--cdn up` 时，`{ getent ahosts <下行域名> || getent hosts <下行域名>; }` 仍应返回本机 IP。
4. 让用户用 CDN 链接实际连接测试。连不上时，依次排查：
   - SSL 模式是否为 Flexible：如果是，会出现重定向循环；
   - Bot Fight Mode 或 WAF 是否拦截了 POST 请求：会返回 403 或质询页；
   - 启用了 ECH 时（CDN 模式默认启用）：客户端是否支持 ECH；客户端能否访问 DoH 地址（默认
     `dns.alidns.com`）；Cloudflare 的 ECH 开关是否打开。可以删掉链接里的 `ech` 参数对比测试，
     或加 `--no-ech` 重装；
   - 经过 CDN 的连接启用了 `h3` 时：确认 Cloudflare 的 HTTP/3 (with QUIC) 开关已打开，且优选 IP 支持 UDP 443；
   - 如果用户把模式改成了 `stream-up` 或 `stream-one`：Cloudflare 的 gRPC 开关是否已经打开。

## 5. 部署后检查与排障

- 服务状态：`systemctl status xray caddy --no-pager`（OpenRC：`rc-service xray status`、
  `rc-service caddy status`）。
- 配置校验：`/usr/local/bin/xray run -test -config /usr/local/etc/xray/config.json`；
  XHTTP 方案再执行 `caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile`。
- 日志：`journalctl -u xray -n 100 --no-pager`、`journalctl -u caddy -n 100 --no-pager`。
- REALITY 连不上时：
  - 确认云安全组放行了 443；
  - 确认客户端支持 REALITY 和 Vision；
  - 用 `xray tls ping <目标域名>:443` 检查目标站点。
- XHTTP 连不上时：
  - 重启后 443 无响应且 Caddy 无自身日志时，检查 `systemctl status caddy --no-pager` 与
    `systemctl list-units --failed --no-pager`；若报 `Dependency failed` / `Result=dependency`，
    通常是 `caddy.service` 仍保留了 `Requires=network-online.target`（新版 `install.sh` 会自动覆写
    `/etc/systemd/system/caddy.service` 移除该依赖）；
  - 证书没签下来，通常是 DNS 没生效，或 80/443 入站没放行；
  - 用 `curl --resolve <域名>:443:127.0.0.1 https://<域名><路径>/x` 测试，返回 502 说明
    Xray 没在运行；
  - 客户端需要支持 xhttp、混淆字段（`xPaddingObfsMode`、`sessionIDPlacement`、`seqPlacement`）和
    `extra.downloadSettings`；若 Xray 日志报 `invalid padding`（HTTP 400）或会话无法建立，通常是
    客户端内核过老（需 2026-07+）或手动配置漏掉了混淆字段，旧客户端可加 `--xpadding-obfs off` 重装；
    在 mihomo 中手动配置时还要设置 `client-fingerprint`，值与链接里的 `fp` 一致（默认 `chrome`），
    mihomo 留空时会用原生 Go TLS；
  - 启用了 `h3` 时，确认云安全组放行 UDP 443、Caddy 正在监听 UDP 443（`ss -lunp 'sport = :443'`），并排除客户端网络的 UDP/QUIC 限速或阻断。
- 启用了 VLESS Encryption（链接里有 `encryption=mlkem768…`）的节点连不上时：先确认客户端内核
  足够新，能识别 `encryption=` 和 `flow=xtls-rprx-vision`；旧客户端可以改用 `--vless-enc off` 重装。
- hybrid 连不上时，除上面几项外：
  - 客户端内核是否足够新（2026-07+），能识别链接里的 `encryption=`、`flow=xtls-rprx-vision`、
    XHTTP 混淆字段和 ECH；
  - 客户端网络是否同时有 IPv4 和 IPv6（`curl -6 https://api64.ipify.org`）；
  - 上行域名是否只有 AAAA、仍是灰云；云安全组是否对 IPv6 放行了 443；
  - 测试链接能用、主链接不能用时，问题在 Cloudflare 这一段（橙云、SSL 模式、WAF、ECH 开关）。

## 6. 向用户汇报

用几行说明：

- 采用的方案和域名；
- 导入链接（原样给出脚本输出的全部链接，并说明各自的用途；CDN 链接要等域名切换为橙云后
  才经过 Cloudflare，带 ECH 的链接在此之前连不通）；
- XHTTP / hybrid 方案中每个伪装站的主题和页面清单；
- 检查中发现的提醒，例如 DNS 不匹配、证书尚未签发、需要用户自己放行的云安全组端口；
- 没能验证的部分要明说，例如没有用真实客户端测试连接。

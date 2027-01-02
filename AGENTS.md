# AGENTS.md

本仓库是一个 Bash 一键安装脚本 `install.sh`，在 Linux 服务器上部署 VLESS 节点，有四种模式：

- `reality`：VLESS + REALITY + Vision，Xray 直接监听 443；
- `xhttp`：VLESS + XHTTP + TLS，由 Caddy 在前面终止 TLS。上行和下行通常分别走两个域名，
  也可以让上行或全程经过 Cloudflare CDN（`--cdn up|full`），并可选 ECH；
  存在独立直连下行时还可用 `--down-reality` 让下行直连走 REALITY（单机由 HAProxy 在 TCP 443 按 SNI 分流）；
  还可通过 `--up-relay` / `--down-relay` 将上行、下行或双侧拆分到其他 VPS（落地机端口隔离 `20443`/`20444`/`10443`，搭配 `--down-reality` 免 HAProxy）；
- `hybrid`：服务端结构同 `xhttp`，VLESS 层固定启用 VLESS Encryption 和 Vision；上行经 IPv6 直连，
  下行经 IPv4 走 Cloudflare 并启用 ECH；
- `relay`：转发机模式，安装静态 `musl` 版 `realm` 将 TCP 443/80（及按需 UDP 443）转发至 XHTTP 落地机隔离端口。

## 文档职责划分

修改文档时保持**人类阅读**与**CLI/Agent 契约**分离，避免把机器接口细节倒灌回入门文档：

- **面向人类的入门与指南**：`README.md`、`docs/reality.md`、`docs/xhttp.md`、`docs/hybrid.md`、`docs/operations.md`。按使用流程写，保持简洁直白，不在 README 中平铺完整参数表或 `--json` 协议细节。
- **CLI 与自动化接口事实源**：`docs/cli-reference.md`。集中维护完整参数表、模式推断与冲突规则、非交互示例以及 `--check` / `--json` 输出契约。
- **AI Agent 执行手册**：`skills/vless-deploy/SKILL.md`。只写 Agent 的工作流、安全红线、伪装站创作与验证规则；参数详情和排障细节引用 `docs/cli-reference.md` 与 `docs/operations.md`，不整段复抄。

## 部署、重装、切换方案或写伪装站

如果用户要你在服务器上搭建或重装节点、在几种方案之间切换、为 XHTTP / hybrid 域名制作伪装站，
或者排查节点连不上的问题：**先完整阅读 [`skills/vless-deploy/SKILL.md`](skills/vless-deploy/SKILL.md)，
再按其中的步骤执行**。其中几条硬性要求：

- 只有用户明确同意后，才能使用 `--force` / `--force-xray` / `--force-caddy` / `--force-haproxy` / `--force-realm` 或停用 Caddy / HAProxy / realm；
- `vless://` 导入链接属于凭据，只交给用户本人，不要写入任何文件、记忆或日志；
- 两个域名的伪装站必须各不相同，并且每次部署都要重新创作。

## 修改脚本时

- 保持 `set -Eeuo pipefail` 和 `umask 077`。新建需要被其他用户读取的文件或目录时，
  显式指定权限，例如 `install -m 0644`、`install -d -m 0755`。
- 兼容 Alpine 上的 BusyBox 和 OpenRC：`mktemp` 模板的 `XXXXXX` 必须放在末尾；
  不要依赖 GNU 专有的参数。
- 面向用户的输出使用中文，统一经过 `info` / `warn` / `die` 打印。
- 改完至少运行 `bash -n install.sh`。生成的配置应当可以通过 `xray run -test`、
  `caddy validate --adapter caddyfile` 和（启用 `--down-reality` 时）`haproxy -c -f` 的校验。
- 新增或修改参数和行为时，按上面的文档职责分别更新对应文件（一般先更新 `docs/cli-reference.md`，
  再按需同步人类指南和 `skills/vless-deploy/SKILL.md`）。

# REALITY 方案

**VLESS + REALITY + Vision**。不需要自己的域名和证书，Xray 直接监听 443，握手时借用一个外部
HTTPS 站点的 TLS 证书；非授权探测会被原样转发给该站点。

```mermaid
flowchart LR
    C["客户端"] -->|"TCP 443 · 伪装访问目标域名"| X["本机 Xray"]
    X -->|"认证通过"| P["代理流量"]
    X -->|"认证失败"| T["转发到外部目标站点"]
```

返回 [README](../README.md)。

## 第一步：挑一个目标域名

目标域名是你借用的**别人家的正常网站**——**不需要解析到你的服务器，也不要填你自己的节点域名**。

好的目标域名满足几点：

- 支持 **TLS 1.3** 和 **HTTP/2**，使用标准 443 端口；
- 从你服务器所在机房访问稳定、延迟低；
- 没有把域名套在大型 CDN 上（REALITY 会把认证失败的连接转发给目标站，选 CDN 容易被滥用成转发器）；
- 不是来源不明或容易失效的小站。

安装前脚本会先帮你测一下目标域名是否支持 TLS 1.3 和 HTTP/2，装完还会用 `xray tls ping` 复验一次；
即使检查给出提醒，也不会中断或删掉已生成的配置。

## 第二步：运行安装

执行一键脚本，菜单选 **1**，输入目标域名即可：

```bash
curl -fsSL https://raw.githubusercontent.com/MaplumeX/vless-xhttp-script/main/install.sh | sudo bash
```

完成后脚本会打印服务器地址、UUID、公钥、Short ID、SNI 和一条 `vless://` 链接，直接导入客户端就能用。

### 服务器公网地址识别不准怎么办？

脚本默认会自动探测服务器公网 IP 并写进导入链接。如果你的 VPS 处于 NAT、多出口或带代理的环境，
探测出的地址可能不是客户端实际能连的那个：

- **交互模式**：在“修改高级选项”里直接改掉自动探测出的地址；
- **命令行指定**：

  ```bash
  sudo bash install.sh --mode reality --domain www.example.com --address node.example.net
  ```

## 配置细节

| 项目 | 值 |
| --- | --- |
| 协议 / 传输 / 安全 | VLESS · RAW/TCP · REALITY |
| Flow | `xtls-rprx-vision` |
| 监听端口 | `[::]:443`（回落入口 `127.0.0.1:4431`） |
| 链接参数 | 使用 `type=tcp`（与服务端 `network: raw` 兼容，客户端识别率更高） |
| 客户端指纹 | 默认 `chrome`；可用 `--fingerprint` 修改（不支持 `unsafe`） |

路由规则与其他方案一致，额外多一条：**REALITY 回落只允许访问所配目标域名**，其余回落流量阻断。
修改路由或排查连不上，见 [运维与排障](operations.md)；完整命令行参数见 [CLI 参数参考](cli-reference.md)。

# 部署布局与运维

基于上游桥 [unable-byte/qq-muse-bridge](https://github.com/unable-byte/qq-muse-bridge)（MIT，commit `63fd267`）的实测部署记录，2026-12-21 在 Muse 云端接通。

## 布局

```
~/workspace/qq-muse-bridge/
├── qq_gateway.py        # 网关：官方机器人 WebSocket 长连接，消息写 inbox
├── qq_qr_bind.py        # 腾讯官方 connector 扫码绑定
├── qq_claim.py          # worker 原子领取待处理消息
├── qq_reply.py          # 被动回复（约5分钟窗口）
├── qq_send.py           # 主动推送
├── qq_health.py         # 健康检查
├── qr/                  # 扫码绑定 Node 依赖（connector 钉死 1.2.0）
├── systemd/qq-gateway.service   # systemd 单元模板
├── .env                 # 机器人凭据（600，勿外发、勿提交、勿备份）
├── send-owner.sh        # 主动推送脚本（本仓库 scripts/）
└── data/
    ├── inbox.jsonl      # 入站消息队列
    ├── owner.json       # 绑定的 Owner（600）
    ├── proxy.env        # 代理变量（600，见坑1）
    └── pending_media/   # 待浏览器看图的图片链接（600，见坑2）
```

## 组件

| 组件 | 周期 | 职责 |
|---|---|---|
| systemd `qq-gateway` | 常驻 | 官方机器人长连接，收消息写 inbox，崩溃5秒自动拉起 |
| Hook `qq-inbox` | 每5秒 | 有 Owner 新消息时唤醒 Muse 处理并回复 |
| Hook `qq-patrol` | 每60秒 | 巡检积压与网关健康，异常告警主对话 |
| Hook `qq-watchdog` | 每60秒 | 网关/unit 被环境刷新清掉时自动重装拉起，防双开 |
| `send-owner.sh` | 按需 | 定时任务交付时把文本主动推到 Owner 的 QQ |

## 部署顺序（实测）

1. 克隆上游桥，建 Python venv（实测依赖：`websockets`、`requests`、`qrcode`），跑上游离线契约测试。
2. `qr/` 目录 `npm ci`，确认 `@tencent-connect/qqbot-connector` 为 `1.2.0` 并钉死，不自动升级。
3. 预置 `.env`（权限600）：沙箱 `QQ_API_BASE=https://sandbox.api.sgroup.qq.com`、`QQ_NO_PROXY_REFRESH=1`。此时还没有凭据。
4. 注册 Hook `qq-inbox` 并启用；`qq-patrol`、`qq-watchdog` 先注册不启用，避免无凭据重启循环。
5. 在 [q.qq.com](https://q.qq.com) 创建机器人、沙箱加入自己的 QQ 号；跑 `qq_qr_bind.py` 生成二维码，手机 QQ 扫码选机器人。凭据经腾讯官方 connector AES 加密回传、本地解密写入 `.env`，扫码者预绑定为 Owner。
6. 渲染 systemd 单元模板（替换桥目录与运行用户），安装启用；写好 `data/proxy.env` 与 CA 变量（坑1）后重启，日志出现 `READY`。
7. 启用 `qq-patrol`、`qq-watchdog`，验收：私聊收发、主动推送、发图看图、陌生号不唤醒。

## 坑1：systemd 不继承代理，网关取 token 失败

Muse 云端出网走代理，变量只在交互 shell 环境里。systemd 服务拿不到，网关首启直连取 access token 会 SSL 报错。

解法两件套：

- 把代理变量写入 `data/proxy.env`（权限600），unit 里 `EnvironmentFile` 引用；
- unit 里加 egress CA 证书变量，否则代理路由证书校验失败：

```ini
Environment=QQ_NO_PROXY_REFRESH=1
Environment=REQUESTS_CA_BUNDLE=/run/hatch/egress-tls/ca-bundle.pem
Environment=SSL_CERT_FILE=/run/hatch/egress-tls/ca-bundle.pem
```

`QQ_NO_PROXY_REFRESH=1` 关掉上游的代理自动刷新，避免它改写你手工维护的 `proxy.env`。

## 坑2：图片 CDN shell 拉不动，走浏览器看图

入站图片附件是 `multimedia.nt.qq.com.cn` 的签名链接。在 Muse 云端 shell 出口，这个域名被黑洞：代理 CONNECT 成功但响应停滞超时，直连 SSL 失败；换协议版本、UA 都没用。同一台机器的实时浏览器（不同出口路径）能秒开。

解法（改动点见 [patches/pending-media.patch](patches/pending-media.patch)）：

- 网关遇到 `multimedia.nt.qq.com.cn` 附件不再尝试 shell 下载，直接把链接存 `data/pending_media/<时间>_<消息后缀>.json`（权限600），inbox 记录只带 `pending_media` 路径，链接本身不进 inbox 和日志；
- 其他附件 shell 下载失败时同样落 pending；
- 处理消息的 worker 读 pending 文件，用 `browser.browse` 实时浏览器打开截图看图，**看清才删 pending 文件**，看不清保留并如实回复；
- 不要用 `browser.open` 文本抓取或 curl 试这个域名，只会烧被动回复窗口；
- 预期图片回复延迟1到3分钟，仍在约5分钟被动回复窗口内。

## 运维要点

- **被动回复窗口约5分钟**：worker 优先快速回复；长任务先回一句确认，结论走主动推送。
- **主动推送有配额**：提醒合并发送，别一条任务拆多条推。
- **离线消息不补发**：云端换机/网关停机期间的 QQ 消息会丢；watchdog 恢复后巡检积压，重要指令让用户重发。
- **健康检查**：`qq_health.py` 看网关状态、inbox 总数/已处理/积压；积压不为0且长时间不动先查 Hook。
- **更新上游**：不要盲目自动更新；先看变更、备份桥目录（不含凭据的备份也要防泄漏），connector 保持钉死版本，升级前人工审查。
- **静默原则**：正常轮次不汇报；只有异常、积压、掉线恢复时才在主对话提醒。

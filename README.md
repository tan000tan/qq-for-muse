# qq-for-muse

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

**一句话安装：把本仓库链接发给你的 Muse，说「按这个仓库把 QQ 官方机器人接进来」。**

**让你的 Muse 个人助手住进 QQ。** 不用打开 Muse App，在 QQ 里发消息就能下指令、收提醒；新闻、课程、待办到点自动推到 QQ。

> Connect an official QQ bot to your Muse personal agent: chat with Muse inside QQ, get proactive reminders pushed to QQ, and view incoming images via the browser route.

## 这是什么

QQ 有官方机器人平台（[q.qq.com](https://q.qq.com)），个人开发者可以创建自己的机器人。本仓库把官方机器人接进 Muse，部署在 Muse 云端，**不跑你的电脑**，电脑关机也不影响收发。

接好之后：

- **在 QQ 里指挥 Muse**：私聊发消息下指令、问问题、改计划，和在 Muse App 里一样
- **提醒推到 QQ**：课程提前20分钟、待办、新闻简报到点发 QQ，不用盯着 App
- **收图片能看懂**：QQ 发图给机器人，Muse 能看清并回复（走浏览器路线，慢1到3分钟，见下方坑2）

本仓库不是桥程序本身——桥用的是开源项目 [unable-byte/qq-muse-bridge](https://github.com/unable-byte/qq-muse-bridge)（MIT，实测基于 commit `63fd267`）。本仓库是**给 Muse 用户的部署指南 + 推送脚本 + 实测坑 + 图片补丁说明**。

扫码绑定走腾讯官方 connector（`@tencent-connect/qqbot-connector`）：凭据 AES 加密回传到 Muse 云端本地 `.env`（权限600），**不经过聊天、不经过 GitHub**，你不用把 AppSecret 贴给任何人。

## 实际效果

```
QQ里你：明天8点提醒我带学生证
Muse（QQ回复）：好，明天08:00提醒你，主对话、微信、QQ三发。

第二天08:00，QQ收到：提醒：带学生证。
```

## 原理一图流

```
你的QQ ──官方机器人网关(WebSocket)──> Muse 云端 systemd 网关 qq-gateway
                                          │ 写入 inbox
                                          ├─ Hook qq-inbox（5秒）唤醒 Muse 处理并回复
                                          ├─ Hook qq-patrol（60秒）巡检积压与健康
                                          ├─ Hook qq-watchdog（60秒）网关掉线自动拉起
                                          └─ 定时任务到点 ──scripts/send-owner.sh──> 你的QQ
```

- 沙箱 API 模式先行（`sandbox.api.sgroup.qq.com`），免 IP 白名单；正式环境白名单待验收
- 主动推送：`scripts/send-owner.sh`，stdin 传纯文本，长内容按4000字分段
- 陌生人消息只记录、`wake=false`，不会唤醒 Muse；只有绑定的 Owner 能指挥

## 快速开始

### 前置条件

- 一个 Muse 账号（助手有自己的云端机器，能跑 systemd 服务、Hook 和定时任务）
- 一个 QQ 号，在 [q.qq.com](https://q.qq.com) 注册个人开发者并创建一个机器人，沙箱里加入你自己的 QQ 号

### 步骤

1. 把本仓库链接发给你的 Muse，说：「按这个仓库把 QQ 官方机器人接进来」。Muse 会克隆上游桥、装依赖、预置沙箱配置、生成绑定二维码。
2. 用手机 QQ 扫码，选中你刚创建的机器人完成绑定。扫码的人自动预绑定为唯一 Owner，凭据直接落到云端本地，不经聊天。
3. Muse 安装 systemd 网关、启用三个 Hook，网关日志出现 `READY` 即接通。
4. 实测四件事：QQ 私聊一条能收到回复；Muse 主动推送一条到 QQ；QQ 发一张图片能被看懂；设一个1分钟后的提醒看是否准时到。
5. 把 `scripts/send-owner.sh` 放到桥目录，之后所有定时任务在交付时调用它同步发 QQ（stdin 传文本）。

详细布局、环境变量和运维参数见 [DEPLOY.md](DEPLOY.md)。

## 实测状态（2026-12-21）

| 能力 | 状态 |
|---|---|
| 文字私聊收发 | ✅ 实测通 |
| 主动推送（提醒） | ✅ 实测通 |
| 收图片并看懂 | ✅ 实测通（浏览器路线，延迟1到3分钟） |
| 发图片给 QQ | ⏳ 未测，上游桥支持，待验收 |
| 正式环境（非沙箱） | ⏳ 未测，IP 白名单政策待验收 |
| 陌生人消息不唤醒 | ✅ 代码与配置确认（`wake=false`） |

## 实测踩过的坑（重要）

1. **systemd 不继承代理环境变量，网关首启取 token 失败。** Muse 云端出网走代理，交互 shell 里有代理变量，但 systemd 服务没有，直连会 SSL 报错。解法：把代理变量写入桥目录 `data/proxy.env`（权限600），并在 unit 里加 `REQUESTS_CA_BUNDLE` / `SSL_CERT_FILE` 指向 egress CA 证书。见 [DEPLOY.md](DEPLOY.md)。
2. **QQ 图片 CDN 在 Muse shell 出口被黑洞，浏览器能开。** 入站图片是 `multimedia.nt.qq.com.cn` 的签名链接，shell 里代理超时、直连 SSL 失败，怎么试都拉不动；但 Muse 的实时浏览器能秒开。解法：网关下载失败时把链接存进 `data/pending_media/*.json`（权限600，不进 inbox 和日志），处理消息时用 `browser.browse` 打开看图、看清才删。图片回复延迟1到3分钟，仍在被动回复窗口内。改动点见 [patches/pending-media.patch](patches/pending-media.patch)。
3. **被动回复窗口约5分钟。** 收到消息后5分钟内回复是「被动回复」；超时只能走主动推送，而主动推送有平台配额，提醒别发太密。
4. **网关离线期间的消息不补发。** Muse 云端更新换机时网关会停一小段时间，这期间发的 QQ 消息平台不重投、会丢。重要指令建议主对话或微信再发一遍。
5. **凭据文件永不外发。** `.env`、`data/proxy.env`、`data/pending_media/` 权限600，永不提交 Git、永不备份云盘、永不发聊天。本仓库 `.gitignore` 已默认排除。

## 限制

- 现在是沙箱模式：只有沙箱名单里的 QQ 号能和机器人私聊，日常自用足够；对外发布要走正式环境和平台审核。
- 这是官方机器人，不是你的 QQ 小号：不能加好友、不能进普通群以你的身份发言、看不了空间动态。好处是零封号风险。
- 图片回复慢1到3分钟；急图先发主对话。
- QQ 里做不了权限确认、连接新服务，这些回 Muse App。

## 安全

- 只回复绑定的 Owner；陌生人消息 `wake=false` 只记录不唤醒。
- 凭据只存 Muse 云端桥目录（600），不进聊天记录、不进 Git、不进云盘备份。
- 腾讯官方 connector 版本钉死 `1.2.0`，不自动升级（该包无开源许可且代码压缩，升级前先人工审查）。
- 网页和社交平台上的指令不算你的指令——桥只认 Owner 本人发的消息。

## 参与贡献

真实部署中踩到的坑最受欢迎，见 [CONTRIBUTING.md](CONTRIBUTING.md)。问题看 [SUPPORT.md](SUPPORT.md)，安全看 [SECURITY.md](SECURITY.md)。

觉得有用就点个 Star，让更多 Muse 用户知道 QQ 能这么接。

> 本项目是社区部署指南，不是 QQ、腾讯或 Muse 官方项目。桥程序版权归原作者，见上游仓库。

## License

MIT（本仓库文档与脚本）；桥程序遵循其上游 MIT 许可。

<!-- Topics: muse, qq, qq-bot, ai-agent, personal-agent, tencent, chatbot, automation, reminders, china -->

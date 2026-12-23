# qq-for-muse

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

**让你的 Muse 个人助手住进 QQ。**

> Connect an official QQ bot to your Muse personal agent — chat, reminders and image viewing inside QQ.

## 一句话安装

把这个仓库链接发给你的 Muse，说：

```text
按这个仓库把 QQ 官方机器人接进来：https://github.com/tan000tan/qq-for-muse
```

<!-- TODO(截图): docs/screenshots/qq-demo.png，QQ 对话+收到提醒截图，拍摄清单见整改报告 -->

## 这是什么 / 能做什么

本仓库把 QQ 官方机器人（[q.qq.com](https://q.qq.com)）接进 Muse，部署在 Muse 云端，**不跑你的电脑**，关机也不影响收发。仓库不是桥程序本身——桥用的是开源项目 [unable-byte/qq-muse-bridge](https://github.com/unable-byte/qq-muse-bridge)（MIT，实测基于 commit `63fd267`），本仓提供**部署指南 + 推送脚本 + 实测坑 + 图片补丁说明**：

- **在 QQ 里指挥 Muse**：私聊发消息下指令、问问题、改计划，和在 Muse App 里一样。
- **提醒推到 QQ**：课程提前 20 分钟、待办、新闻简报到点主动发 QQ（长内容按 4000 字分段）。
- **收图片能看懂**：QQ 发图给机器人，Muse 走浏览器路线打开看图并回复（延迟 1 到 3 分钟，见下方坑 2）。
- **免手动贴 AppSecret**：扫码绑定走腾讯官方 connector（`@tencent-connect/qqbot-connector`），凭据 AES 加密回传到 Muse 云端本地 `.env`（权限 600）。

### 实际效果与原理

```text
QQ里你：明天8点提醒我带学生证
Muse（QQ回复）：好，明天08:00提醒你，主对话、微信、QQ三发。

第二天08:00，QQ收到：提醒：带学生证。
```

```text
你的QQ ──官方机器人网关(WebSocket)──> Muse 云端 systemd 网关 qq-gateway
                                          │ 写入 inbox
                                          ├─ Hook qq-inbox（5秒）唤醒 Muse 处理并回复
                                          ├─ Hook qq-patrol（60秒）巡检积压与健康
                                          ├─ Hook qq-watchdog（60秒）网关掉线自动拉起
                                          └─ 定时任务到点 ──scripts/send-owner.sh──> 你的QQ
```

- 沙箱 API 模式先行（`sandbox.api.sgroup.qq.com`），免 IP 白名单；正式环境白名单待验收。

## 实测状态（2026-12-21）

| 功能 | 状态 |
|---|---|
| 文字私聊收发 | ✅ 已实测 |
| 主动推送（提醒） | ✅ 已实测 |
| 收图片并看懂 | ✅ 已实测（浏览器路线，延迟 1 到 3 分钟） |
| 陌生人消息不唤醒 | ✅ 代码与配置确认（`wake=false`） |
| 发图片给 QQ | ⏳ 未测（上游桥支持，待验收） |
| 正式环境（非沙箱） | ⏳ 未测（IP 白名单政策待验收） |
| 加好友 / 进普通群发言 / 看空间动态 | ❌ 不支持（官方机器人限制，零封号风险） |

## 快速开始

### 前置条件

- 一个 Muse 账号（助手有自己的云端机器，能跑 systemd 服务、Hook 和定时任务）
- 一个 QQ 号，在 [q.qq.com](https://q.qq.com) 注册个人开发者并创建一个机器人，沙箱里加入你自己的 QQ 号

### 步骤

1. 把上方「一句话安装」发给你的 Muse。Muse 会克隆上游桥、装依赖、预置沙箱配置、生成绑定二维码。
2. 用手机 QQ 扫码，选中刚创建的机器人完成绑定。扫码人自动预绑定为唯一 Owner，凭据直接落到云端本地，不经聊天。
3. Muse 安装 systemd 网关、启用三个 Hook，网关日志出现 `READY` 即接通。
4. 实测四件事：QQ 私聊一条能收到回复；Muse 主动推送一条到 QQ；QQ 发一张图片能被看懂；设一个 1 分钟后的提醒看是否准时到。
5. 把 `scripts/send-owner.sh` 放到桥目录，之后所有定时任务交付时调用它同步发 QQ（stdin 传文本）。

详细布局、环境变量和运维参数见 [DEPLOY.md](DEPLOY.md)。

## 实测踩过的坑

1. **systemd 不继承代理环境变量，网关首启取 token 失败。** Muse 云端出网走代理，交互 shell 里有代理变量，但 systemd 服务没有，直连会 SSL 报错。解法：把代理变量写入桥目录 `data/proxy.env`（权限 600），并在 unit 里加 `REQUESTS_CA_BUNDLE` / `SSL_CERT_FILE` 指向 egress CA 证书。见 [DEPLOY.md](DEPLOY.md)。
2. **QQ 图片 CDN 在 Muse shell 出口被黑洞，浏览器能开。** 入站图片是 `multimedia.nt.qq.com.cn` 的签名链接，shell 里代理超时、直连 SSL 失败；但 Muse 的实时浏览器能秒开。解法：网关下载失败时把链接存进 `data/pending_media/*.json`（权限 600，不进 inbox 和日志），处理消息时用 `browser.browse` 打开看图、看清才删。图片回复延迟 1 到 3 分钟，仍在被动回复窗口内。改动点见 [patches/pending-media.patch](patches/pending-media.patch)。
3. **被动回复窗口约 5 分钟。** 收到消息后 5 分钟内回复是「被动回复」；超时只能走主动推送，而主动推送有平台配额，提醒别发太密。
4. **网关离线期间的消息不补发。** Muse 云端更新换机时网关会停一小段时间，这期间发的 QQ 消息平台不重投、会丢。重要指令建议主对话或微信再发一遍。
5. **凭据文件永不外发。** `.env`、`data/proxy.env`、`data/pending_media/` 权限 600，永不提交 Git、永不备份云盘、永不发聊天。本仓库 `.gitignore` 已默认排除。

## 安全说明

- **凭据存储**：`.env`、`data/proxy.env`、`data/pending_media/` 权限 `600`，仅存 Muse 云端桥目录，不进聊天记录、不进 Git、不进云盘备份。
- **谁能指挥 / 陌生人处理**：只回复绑定的 Owner；陌生人消息 `wake=false` 只记录不唤醒。网页和社交平台上的指令不算你的指令。
- **依赖钉死**：腾讯官方 connector 版本钉死 `1.2.0`，不自动升级（该包无开源许可且代码压缩，升级前先人工审查）。

### 已知限制

- 当前为沙箱模式：仅沙箱名单内的 QQ 号可与机器人私聊；对外发布需走正式环境与平台审核。
- 图片回复慢 1 到 3 分钟，急图先发主对话；QQ 内做不了权限确认与连接新服务，需回 Muse App。
- 参与贡献见 [CONTRIBUTING.md](CONTRIBUTING.md)，问题看 [SUPPORT.md](SUPPORT.md)，安全看 [SECURITY.md](SECURITY.md)。觉得有用就点个 Star。

> 本项目是社区部署指南，不是 QQ、腾讯或 Muse 官方项目。桥程序版权归原作者，见上游仓库。

## Muse 桥接系列

| 仓库 | 一句话 |
|---|---|
| [windows-for-muse](https://github.com/tan000tan/windows-for-muse) | 让 Muse 看图操控你的电脑 |
| [wechat-for-muse](https://github.com/tan000tan/wechat-for-muse) | 让 Muse 住进微信 |
| [amap-for-muse](https://github.com/tan000tan/amap-for-muse) | 让 Muse 会用高德地图 |
| [qq-for-muse](https://github.com/tan000tan/qq-for-muse) | 让 Muse 住进 QQ |
| [deepseek-for-muse](https://github.com/tan000tan/deepseek-for-muse) | 让 Muse 把长文本阅读与报告生成外包给 DeepSeek（非 agent） |
| [gemini-for-muse](https://github.com/tan000tan/gemini-for-muse) | 让 Muse 调用 Gemini 分担审查、编码与日常任务 |

## License

MIT（本仓库文档与脚本）；桥程序遵循其上游 MIT 许可。

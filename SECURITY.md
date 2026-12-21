# Security

- `.env`（机器人凭据）、`data/proxy.env`（代理变量）、`data/owner.json`、`data/pending_media/`（临时图片签名链接）权限一律 600：不提交 Git、不备份云盘、不发聊天、不截图外发。怀疑泄露立即在 q.qq.com 重置机器人密钥并重新扫码绑定。
- 只回复绑定的 Owner；陌生人消息 `wake=false` 只记录不唤醒。更换 Owner 只能在 Muse 主对话由本人确认，绝不在 QQ 内批准。
- 腾讯官方 connector `@tencent-connect/qqbot-connector` 钉死 1.2.0 不自动升级；该包无开源许可且代码压缩，升级前先人工审查其外连域名与凭据处理。
- 发现安全问题请用 GitHub 私密漏洞报告，不要公开开 Issue 带凭据细节。

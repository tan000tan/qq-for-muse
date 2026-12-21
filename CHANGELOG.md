# Changelog

## v0.1.0 — 首版（2026-12-21）

- Muse 用户 QQ 官方机器人接入部署指南：原理、一句话安装、沙箱优先部署顺序、主动推送脚本 `scripts/send-owner.sh`、部署布局与运维（DEPLOY.md）。
- 实测通：文字私聊、主动推送、收图片（浏览器路线）；发图片与正式环境 IP 白名单标注待验收。
- 实测坑三条：systemd 不继承代理需 proxy.env + egress CA；图片 CDN shell 黑洞走 pending_media + 浏览器看图（patches/pending-media.patch）；被动回复窗口约5分钟、主动推送有配额、离线消息不补发、陌生人 wake=false。

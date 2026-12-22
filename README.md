# AstrBot 部署与插件开发手册

> 项目状态：**归档完成**（2026-12-22）。本仓库记录个人在 NAS 上部署 AstrBot、通过 SnowLuma 接入 QQ，以及开发和调试 AstrBot 插件的完整经验；配套 [AGENTS.md](AGENTS.md) 方便后续继续开发新插件。

AstrBot 是一个支持 QQ / 微信 / KOOK 等平台的聊天机器人框架，插件用 Python 编写。这里不重复官方文档的入门，只沉淀实际踩过的坑和能直接复用的模板。

## 仓库内容

| 路径 | 内容 |
|---|---|
| [`AGENTS.md`](AGENTS.md) | 插件开发约定、项目模板、调试/测试/发布清单（给后续开发者和 AI Agent 用） |
| [`docs/部署指南.md`](docs/部署指南.md) | AstrBot Docker 部署、SnowLuma + OneBot v11 对接、组网与排错 |
| [`docs/插件开发与调试.md`](docs/插件开发与调试.md) | 插件结构、指令/配置/定时任务/渲染、调试与常见坑 |
| [`docs/博客文档.md`](docs/博客文档.md) | 已发布博客《AstrBot 部署与插件开发手册：从 NAS 部署到 7 个插件的踩坑复盘》原文（[线上地址](https://szjmhxd.github.io/posts/7a3f9c2e/)） |
| [`docs/博客索引.md`](docs/博客索引.md) | 已发布到 hexo 博客的 8 篇 AstrBot 相关文章索引与要点 |
| [`docs/对话记录.md`](docs/对话记录.md) | 14 个部署/生态相关会话的脱敏纪要（原始记录含 Token/Cookie，不公开） |
| [`docs/引用文件与重启资料.md`](docs/引用文件与重启资料.md) | 对话引用文件去向、关键环境参数与重启资料索引 |
| `deploy/astrbot_deploy.sh` | Debian/NAS 一键拉取官方 compose 并启动 AstrBot |
| `deploy/astrbot-compose.yml` | AstrBot 官方 compose 精简版（6185 面板 / 6199 OneBot WS） |
| `deploy/snowluma-compose.yml` | SnowLuma 接入 QQ 的 compose（需自行创建 `.env`，不要提交） |

## 已开发插件

| 插件 | 功能 | 仓库 |
|---|---|---|
| `astrbot_plugin_qweather` | 和风天气订阅推送：多地址、定时推送、雨雪与灾害预警、额度报告 | [szjmhxd/astrbot_plugin_qweather](https://github.com/szjmhxd/astrbot_plugin_qweather) |
| `astrbot_plugin_lolmatch` | 英雄联盟赛事：赛程赛果、逐局数据、瑞士轮/双败晋级图、订阅推送 | [szjmhxd/astrbot_plugin_lolmatch](https://github.com/szjmhxd/astrbot_plugin_lolmatch) |
| `astrbot_plugin_steamhub` | Steam 好友中心：固定序号绑定、按群打码、上下线/开玩推送 | [szjmhxd/astrbot_plugin_steamhub](https://github.com/szjmhxd/astrbot_plugin_steamhub) |
| `astrbot_plugin_bili_card` | B 站八类链接解析、复用宿主 `html_render` 出图 | [szjmhxd/astrbot_plugin_bili_card](https://github.com/szjmhxd/astrbot_plugin_bili_card) |
| `astrbot_plugin_kook_tts_welcome` | KOOK 语音频道进人自动 TTS 欢迎 | [szjmhxd/astrbot_plugin_kook_tts_welcome](https://github.com/szjmhxd/astrbot_plugin_kook_tts_welcome) |
| `astrbot_plugin_jmcomic` | 漫画/图集检索与按配置发送 | [szjmhxd/astrbot_plugin_jmcomic](https://github.com/szjmhxd/astrbot_plugin_jmcomic) |
| `astrbot_plugin_local_weather` | 本地天气查询（早期练手） | — |

## 快速开始

```bash
# 1. 部署 AstrBot（Linux/NAS，root）
sudo bash deploy/astrbot_deploy.sh --dir /srv/docker/astrbot --mirror

# 2. 浏览器打开 http://<NAS_IP>:6185，从日志取初始密码并立刻修改
docker logs astrbot 2>&1 | grep -iE 'password|初始|管理面板'

# 3. 需要 QQ 接入时，按 docs/部署指南.md 启动 SnowLuma 并配置 OneBot v11 反向 WS
```

## 使用说明

- 文档基于 AstrBot 2026 年版本（v4.x）实践；框架升级后请以官方文档和源码为准。
- 仓库不包含任何真实 Token、Cookie、VNC 密码、QQ 号或服务器密钥；`deploy/snowluma-compose.yml` 中的 `${VNC_PASSWD}` 请通过同目录 `.env` 注入，且 `.env` 不要提交。
- 各插件仓库的许可证与免责声明以对应仓库为准；本仓库文档仅供学习参考，按「现状」提供，不对部署与使用后果作担保。
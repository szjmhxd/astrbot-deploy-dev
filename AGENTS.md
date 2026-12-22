# AGENTS.md — AstrBot 插件开发手册

本文件给后续参与 AstrBot 插件开发的开发者 / AI Agent 使用。开始前请先读本文件与 [`docs/插件开发与调试.md`](docs/插件开发与调试.md)。目标是：**少踩框架层的坑、保持插件风格一致、发布前能自证可用**。

---

## 1. 仓库与命名约定

- 插件目录 / 仓库统一命名：`astrbot_plugin_<name>`（小写、下划线）。
- 插件入口固定 `main.py`，元数据 `metadata.yaml`，配置模板 `_conf_schema.json`，依赖 `requirements.txt`，变更记录 `CHANGELOG.md`，许可 `LICENSE`。
- 提交信息用中文简述，推荐 Conventional Commits：`feat:` / `fix:` / `docs:` / `chore:`。
- 每个插件独立仓库；跨插件通用经验回流到本仓库 `docs/`，不要复制到每个插件里。

## 2. 最小骨架

```
astrbot_plugin_xxx/
├── main.py              # 插件类 + 全部 @filter.*（必须写在类里）
├── metadata.yaml        # name / display_name / desc / short_desc / version / author / repo
├── _conf_schema.json    # 面板可编辑配置（bool/int/string/text/list/object）
├── requirements.txt     # 只写宿主没有的第三方依赖
├── README.md            # 功能、指令、配置、截图
├── CHANGELOG.md         # 版本变更
├── LICENSE
└── tests/               # 纯函数单测 + 桩测试（不依赖真实平台）
```

`metadata.yaml` 示例：

```yaml
name: astrbot_plugin_xxx
display_name: 示例插件
desc: 一句话说清功能与范围。
short_desc: 插件市场列表用的一句话
version: v1.0.0
author: szjmhxd
repo: https://github.com/szjmhxd/astrbot_plugin_xxx
```

## 3. 代码硬约定

### 3.1 导入与插件类

```python
from astrbot.api import AstrBotConfig, logger
from astrbot.api.event import AstrMessageEvent, filter
from astrbot.api.star import Context, Star, StarTools

PLUGIN_NAME = "astrbot_plugin_xxx"

class XxxPlugin(Star):
    def __init__(self, context: Context, config: AstrBotConfig):
        super().__init__(context)
        self.config = config

    @filter.command("xxx")
    async def cmd_xxx(self, event: AstrMessageEvent):
        ...
```

- **所有 `@filter.*` 必须写在 `main.py` 的插件类里**：AstrBot 用 `handler_module_path` 精确匹配归属，写在其它模块会被静默丢弃。
- 只使用 AstrBot 官方公开 API（审核也要求「严格只用 AstrBot API」），不要依赖内部私有模块或绕过宿主直接改运行态。
- 日志统一用 `from astrbot.api import logger`；按平台审核要求，不要用标准库 `logging` 兜底打印。

### 3.2 指令设计

- `@filter.command("name")` 的指令名在 import 时固定，无法由配置修改。若需要可配置前缀 / 指令族，改用 `@filter.event_message_type(filter.EventMessageType.ALL)` 自行解析前缀，前缀不匹配立刻 `return`。
- 做自定义前缀时注意：ALL 处理器会收到全部消息；确保非本插件指令直接返回，不拦截其他插件，也不要干扰 LLM 触发逻辑（发送了消息后 LLM 才不接管）。
- 多插件撞名风险：避免裸指令（如 `/天气`），优先统一前缀（如 `/qweather 天气`）。同一平台的多个 handler 会各回一遍。
- 指令内所有需要用户补充的参数，优先用会话内状态机/引导输入（带超时与取消词），不要把密钥等敏感值放在群聊参数里。

### 3.3 配置读取

- 配置 schema 写在 `_conf_schema.json`，字段给 `description` + `hint` + `default`。
- 宿主注入的 `AstrBotConfig` 可能在运行时刷新；不同版本对 `self.config` 的读取方式有差异（如 v4.29 的刷新问题）。每次读取尽量走一个封装函数，并兼容配置对象被替换的情况。
- **面板「保存配置」不等于插件重载**：需要立即生效的配置（如开关、推送参数）要么在每次使用时读取最新配置，要么显式实现配置变更回调；不能假设保存即重载。
- 校验所有配置值类型与范围，拿到 None/空串时回退默认值，不要让异常冒泡到事件循环。

### 3.4 数据目录与持久化

```python
data_dir = StarTools.get_data_dir(PLUGIN_NAME)  # 不要写到插件源码目录
```

- 每个插件的数据（订阅、绑定、缓存、状态）放在自己的 data 目录，文件名自带插件前缀，避免冲突。
- 写入使用临时文件 + `os.replace` 原子替换；读取失败时回退默认值并记录日志。
- 定时/轮询任务在插件卸载或关闭时取消，防止重载后重复推送。

### 3.5 渲染与消息

- 优先复用宿主 `self.html_render()`（Playwright 由宿主管理），插件只依赖 `aiohttp` 等少量库。
- 出图要给模板准备兜底：宿主渲染没有明确超时，网络慢时可能拖到几十秒，必要时缩短外部请求超时或做异步超时保护。
- 卡片体积注意：平台消息存在约 **16KB** 的截断限制，不要把整段压缩 JS/CSS/大列表塞进一条消息；图片走独立消息发送。
- 深色/浅色主题要用宿主提供的主题变量，别写死颜色；本地预览要同时验证两套主题。
- 发图前校验图片字节可读完整（读取截断会表现为「封面只剩一条」），不要误判成防盗链。

### 3.6 外部请求

- 用 `aiohttp` / 异步客户端，所有请求设超时、重试与退避；轮询失败指数退避，恢复后补报。
- **HTTP 200 不等于数据到了**：要校验响应体 JSON 的结构与字段，接口可能返回错误码包在 200 里。
- 坐标顺序、字段类型、空数组、分页（KOOK 频道列表、type 默认值等）必须用真实接口实测，不能只信文档。
- 第三方 API Key / Token 只存在插件配置或数据目录，不写死、不打印日志、不进仓库。

## 4. 开发与调试流程

1. **先查市场与源码**：已有插件是否满足需求？差在哪里？决定复用还是自写，记录原因。
2. **写纯函数层**：解析、格式化、状态计算、缓存键等与 AstrBot 解耦，方便单测。
3. **接框架层**：插件类只做事件分发、配置/数据读写、消息发送。
4. **本地单测**：针对纯函数和桩对象写测试（构造假的 event/context），保证不联网也能跑。
5. **桩测试之后必须真机 / 真平台验证**：桩测试全过不代表平台 API 行为一致（KOOK 语音频道、Steam 管理员身份等都有过「假绿」）。
6. **调试日志**：在 AstrBot 日志里看插件输出（WebUI → 日志 / `docker logs -f astrbot`），关键分支打印可定位的结构化信息，但不要泄露 token。
7. **Smoke 测试**：用测试会话/测试群发一条真实指令，检查文本、图片、onError 兜底与日志；对交互式流程验证超时与取消。

## 5. 测试与发布检查清单

- [ ] `python -m pytest`（或 `python -m unittest`）全过，覆盖解析、配置校验、状态迁移、边界输入
- [ ] 所有 `@filter.*` 都在 `main.py` 插件类内
- [ ] 没有硬编码 Token/Key/QQ 号/服务器地址；日志不打印敏感值
- [ ] 配置保存后无需重启即可生效（或明确提示需重载并在 README 说明）
- [ ] 轮询/定时任务在卸载/异常时能停止与退避
- [ ] README 包含：功能、指令表、配置项、依赖、已知限制、版本记录
- [ ] `metadata.yaml` 版本号与 `CHANGELOG.md` 一致
- [ ] 打包 zip：目录名 `astrbot_plugin_<name>`，解压即用；`git tag` + GitHub Release 上传 zip
- [ ] 若网络受限导致 `git push` 失败：不要只报错，尝试本地代理（如 `HTTPS_PROXY=http://127.0.0.1:7897`）或 GitHub CLI/API 完成推送与发版

## 6. 历史踩坑速查

| 现象 | 根因 / 处理 |
|---|---|
| 插件完全收不到指令 | handler 写在了 `main.py` 之外，或指令名与其他插件撞名 |
| 指令被拦截但插件没坏 | 开 ALL 处理器时前缀判断/权限处理过激，检查 WakingCheckStage/ProcessStage 行为 |
| 改了面板配置不生效 | 保存配置不会重载插件；需读取最新配置或明确重启 |
| 天气预警静默失效 | 文案/字段值（如「黄色」）匹配写死，改为结构化字段与容错匹配 |
| 坐标错位 | 经纬度顺序（lat/lng vs lng/lat）与坐标系混用，单测固定样例 |
| HTTP 200 但解析失败 | 响应体实际是错误 JSON，必须校验结构并检查业务码 |
| KOOK 频道列表缺语音频道 | `/guild/view` 不返回语音频道；`/channel/list` 的 `type` 默认值不是全量，需要传对 |
| KOOK 服务器/频道 ID 混淆 | `get_group_id()` 给的是频道 ID，不是服务器 ID |
| 卡片图片被截断 | 图片读取不完整或消息超 16KB；校验字节长度、拆分消息 |
| B 站评论解析失败 | 评论接口 `type` 写死为 1，实际类型随内容变化，按页面/接口返回动态取 |
| 手机分享卡片识别不到 | 卡片 JSON 字段有多种变形，收集真实样本并做兼容 |
| 管理员判断失效 | 平台管理员身份不认全局管理员，需分别判断 |
| 拉取依赖/图片慢、渲染超时 | 宿主渲染无超时保护，缩短外部请求超时并为卡片做降级文案 |
| Steam 绑定丢序号 | 不要依赖 Steam 好友列表顺序，使用固定序号持久化绑定 |
| 插件版本被限制装不上 | 检查 `metadata.yaml` / 宿主版本约束，必要时移除不必要的版本上限并说明 |

## 7. 发布命令模板

```bash
git add -A
git commit -m "feat: 说明本次改动"
git tag v1.0.0
git push origin HEAD --tags
gh release create v1.0.0 dist/astrbot_plugin_xxx_v1.0.0.zip \
  --title "astrbot_plugin_xxx v1.0.0" --notes-file CHANGELOG.md
```

发布后把插件仓库链接同步到本仓库 README 的「已开发插件」表，并在 `docs/博客索引.md` 记录对应文章（如有）。
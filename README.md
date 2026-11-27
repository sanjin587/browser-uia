# 连浏览器（browser-uia）

**给没有浏览器控制能力的 Agent 用：读用户已经打开的 Chrome 页面，不重启、不登录、不装扩展、不走 CDP。**

中文名：**连浏览器** / **读浏览器**

## 为什么需要它

Agent 想读用户浏览器里的后台数据时，最常走的三条路全都会伤到用户：

| 常见做法 | 真实后果 |
|---|---|
| 自己起一个 Chrome（哪怕 `--user-data-dir` 指向同一份 profile） | 那不是用户的浏览器：登录态、扩展、标签页都不是同一套 |
| 想接 CDP | Chrome 136+ 在**默认 profile** 上禁用了 `--remote-debugging-port`，接不上 |
| 为了绕过限制重启用户的 Chrome | 用户所有**会话级**登录态当场消失，只能让人重新扫码登录 |

DeepSeek 系 Agent（DSH / Codex 等）尤其容易栽在这三步上，而且会把"我搞坏了"说成"网站坏了"。

本项目的做法：**用 Windows UI Automation（UIA）直接读用户当前那个窗口**，用 `InvokePattern` 点按钮。全程不碰进程。

## 什么时候该用它

典型场景：**DeepSeek 系 Agent（DSH / Codex 等）想抓用户浏览器里的数据，抓不到。**

它们通常会这样开场：
1. 先试 `curl` / `fetch` 直接请求页面接口 → 被反爬或登录墙挡住；
2. 再试起一个带 `--remote-debugging-port` 的 Chrome → Chrome 136+ 在默认 profile 上直接禁用；
3. 想复制用户的 cookie 到自己的实例 → 拿到的是失效会话；
4. 最后重启用户的浏览器"重来一次" → **把用户正在用的登录态弄没了**。

出现上面任何一步时，**改用本工具**：不请求接口、不复制 cookie、不起浏览器，直接读用户屏幕上那个窗口。

判断信号（听到任何一条就该切换）：
- "页面要求登录 / 扫码"
- "Chrome 里已经登录了，但接口返回未登录"
- "cookie 在，但 session 无效"
- 用户说"我浏览器一直开着，没掉过"

## 能力

| 动作 | 说明 |
|---|---|
| `title` | 确认窗口在。读不到就停手，**不要**去启动浏览器 |
| `read` | 导出页面里所有文字节点及坐标（TSV），可用于解析任意后台 |
| `invoke` | 按可见文字找元素，往上找支持 InvokePattern 的祖先并点击——**不需要窗口在前台** |
| `capture` | `PrintWindow` 截图，用于核对（输出路径必须纯 ASCII） |

## 用法

```powershell
$S = ".\scripts\uia.ps1"

powershell -NoProfile -ExecutionPolicy Bypass -File $S -Action title
powershell -NoProfile -ExecutionPolicy Bypass -File $S -Action read -Out "C:\temp\page.tsv"
powershell -NoProfile -ExecutionPolicy Bypass -File $S -Action invoke -Target "某个按钮的文字"
powershell -NoProfile -ExecutionPolicy Bypass -File $S -Action capture -Out "C:\temp\shot.png"
```

输出格式：`类型<TAB>x<TAB>y<TAB>文字`。多数后台页面是"**标签在上、值在下**"（值在标签 y+19 附近），按这个规律就能把任意页面解析成字段。

## 为什么 `invoke` 能点、鼠标点击不行

在远程/受限会话里，`SetForegroundWindow` 经常被系统拒绝，坐标点击会落到别的窗口上——表现为"点了没反应"。

UIA 的 `InvokePattern` 直接对元素发命令，不依赖前台、不依赖坐标。要点：目标文字节点本身一般不带 InvokePattern，需要**往上找祖先**（1–6 层），找到第一个支持 Invoke 的 `Group` / `Button` 再调用。

## 已知坑

| 现象 | 原因 | 对策 |
|---|---|---|
| 鼠标点了没反应 | 抢不到前台 | 用 `invoke` |
| SendKeys 导航后地址栏变成 `...xxxx` | `{ENTER}` 被吞，字符被当输入 | 别用 SendKeys 打字，改用页面内点击 |
| `read` 只输出窗口标题 | 停在地址栏下拉态，Document 不存在 | 先 `invoke` 一个导航项，让 Document 回来 |
| `PrintWindow` 存盘报 GDI+ generic error | 输出路径含中文 | 存到纯 ASCII 路径 |
| 页面变成登录页 | 浏览器被重启过，会话级登录态丢了 | 只能让用户登一次，别把它描述成"网站坏了" |

## 适用 / 不适用

- **适用**：用户在 Chrome 里已登录的任何后台（数据面板、客服系统、内部工具），需要读数字、点按钮、翻页。
- **不适用**：批量抓几百页（UIA 慢）、需要执行自定义 JS（UIA 做不到）、用户根本没开浏览器。

## License

MIT

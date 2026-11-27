---
name: browser-uia
description: 连接用户已经打开的 Chrome，读页面文字、点按钮、翻页、截图——不重启浏览器、不登录、不装扩展、不走 CDP。中文名「连浏览器」「读浏览器」。当 Agent 想"读用户浏览器里的页面""点这个按钮""把那个后台的数据读出来"，而用户正开着他自己的浏览器（任意网站、需要登录态）时使用。DeepSeek 系没有浏览器控制能力的 Agent 尤其适用。
---

# 连浏览器（browser-uia）

> **中文名：连浏览器**。说「连浏览器」「读浏览器里的页面」就能触发。

## 它解决什么

Agent 想读用户浏览器里的东西，常见三步全错，而且每一步都会伤到用户：

| 错法 | 后果 |
|---|---|
| 自己起一个 Chrome（哪怕 user-data-dir 指向同一份 profile） | 那不是用户的浏览器，登录态、扩展、标签页都不一样 |
| 想接 CDP | Chrome 136+ 在默认 profile 上禁用了 `--remote-debugging-port`，接不上 |
| 为了绕过，重启用户的 Chrome | **用户所有会话级登录态当场消失**，只能让人重新扫码/登录 |

本技能的路子：**用 Windows UI Automation 直接读用户当前那个窗口**，用 `InvokePattern` 点按钮。全程不碰进程。

## 三条铁律

1. **用户的浏览器 = 他屏幕上那个窗口。** 我新起的任何实例都不是它，哪怕 profile 目录相同。
2. **绝不重启、关闭、另起浏览器。**
3. **不走 CDP、不装扩展、不要求用户重新登录。**

## 能力

| 动作 | 说明 |
|---|---|
| `title` | 确认窗口在（读不到就停手，别去启动浏览器） |
| `read` | 把页面里的所有文字节点连坐标导出来（TSV），用于解析任意后台 |
| `invoke` | 按文字找元素（如按钮、导航项），往上找支持 InvokePattern 的祖先并点击——**不需要窗口在前台** |
| `capture` | PrintWindow 截图，用于核对状态（路径必须纯 ASCII） |

## 用法

```powershell
$S = "<skill>\scripts\uia.ps1"

# 1. 窗口在不在
powershell -NoProfile -ExecutionPolicy Bypass -File $S -Action title

# 2. 读整页
powershell -NoProfile -ExecutionPolicy Bypass -File $S -Action read -Out "C:\temp\page.tsv"

# 3. 点一个按钮（按可见文字）
powershell -NoProfile -ExecutionPolicy Bypass -File $S -Action invoke -Target "直播复盘"

# 4. 截图核对
powershell -NoProfile -ExecutionPolicy Bypass -File $S -Action capture -Out "C:\temp\shot.png"
```

输出格式：`类型<TAB>x<TAB>y<TAB>文字`。多数后台页面遵循"**标签在上、值在下**"（值在标签 y+19 左右），据此可以把任意页面解析成字段。

## 为什么 `invoke` 能点、鼠标点击不行

在很多远程/受限会话里，`SetForegroundWindow` 会被系统拒绝，鼠标坐标点击会落到别的窗口。而 UIA 的 `InvokePattern` 是**直接对元素发命令**，不依赖前台、不依赖坐标。

实现要点：目标文字节点本身通常不带 InvokePattern，要**往上找祖先**（1–6 层），找到第一个支持 Invoke 的 `Group`/`Button` 再调用。

## 踩过的坑

| 现象 | 原因 | 对策 |
|---|---|---|
| 鼠标点了没反应 | 抢不到前台 | 用 `invoke` |
| 用 SendKeys 导航，地址栏被写成 `...xxxx` | `{ENTER}` 被吞，字符被当输入 | 别用 SendKeys 打字，改用页面内点击 |
| `read` 只输出窗口标题 | 停在地址栏下拉态，Document 不存在 | 先 `invoke` 一个导航项，让 Document 回来 |
| `PrintWindow` 存盘报 GDI+ generic error | 输出路径含中文 | 存到纯 ASCII 路径 |
| 页面变成登录页 | 有人重启过浏览器，会话级登录态丢了 | 只能让用户登一次；别把它描述成"网站坏了" |

## 适用与不适用

- **适用**：用户在 Chrome 里已登录的任何后台（数据面板、客服系统、内部工具），需要"读数字、点按钮"的场景。
- **不适用**：需要批量抓几百个页面（慢）、需要执行自定义 JS（UIA 做不到）、或用户根本没开浏览器。

## License

MIT

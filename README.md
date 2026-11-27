# 云·星穹铁道 · 独立应用窗口

把 [云·星穹铁道](https://sr.mihoyo.com/cloud/) 网页版变成**双击就开的独立窗口**：没有地址栏、没有标签栏、没有浏览器菜单，鼠标锁定和键盘锁定**不弹权限框**，切出去再回来不掉帧。

[![release](https://img.shields.io/github/v/release/YAs-101/sr-cloud-client?label=release)](https://github.com/YAs-101/sr-cloud-client/releases/latest)
[![license](https://img.shields.io/github/license/YAs-101/sr-cloud-client)](LICENSE)
[![platform](https://img.shields.io/badge/platform-Windows%2010%2F11-0078D6)](#安装)

> **一个字安装**：[下载 ZIP](https://github.com/YAs-101/sr-cloud-client/releases/latest) → 解压 → 双击 `Install-SrCloud.cmd` → 桌面出现图标。
> 不需要管理员权限，不写注册表（除了一个 GPU 偏好项），装到 `%LOCALAPPDATA%\SrCloud`。

![独立窗口](screenshots/window.png)

---

## 为什么需要它

官方**没有**《云·星穹铁道》的 Windows 客户端 —— 米哈游的下载配置里 `PC_DEFAULT=false`，只有 Android / iOS 链接（对比《云·绝区零》有真的 PC 端 EXE）。

网页版本身能用，但用浏览器打开时有四个很"网页"的地方：

1. 地址栏、标签栏、Edge 三连菜单，Alt+Tab 里还混着其它标签页
2. 鼠标/键盘锁定要过浏览器权限弹窗，没授予时鼠标会跑出画面
3. 窗口被遮挡时 Chromium 做渲染节流，云流掉帧
4. 与日常浏览器共用配置，登录态混在一起、扩展干扰

这个工具把这四件事都处理掉，而**不改动**任何云游戏本身的东西。

## 它做了什么

| 手段 | 效果 |
|---|---|
| `msedge --app=...` | 独立窗口，无地址栏/标签栏/浏览器菜单 |
| 独立 `--user-data-dir` | 登录一次长期有效，不污染日常 Edge |
| 预置 `pointer_lock` / `keyboard_lock` 权限 | 进游戏**零弹窗**，鼠标不出画 |
| `--disable-features=CalculateNativeWinOcclusion,SleepingTabs` | 被遮挡不降帧 |
| `--disable-popup-blocking` | 通行证登录的 popup 不被拦（必需） |
| 按 DPI 换算窗口尺寸 | 125%/150% 缩放下也不会超出屏幕 |
| 独立 profile + `--disable-extensions` | 脚本类扩展碰不到游戏窗口 |
| 单实例检测 | 再点一次只把已有窗口提到前面 |
| `GpuPreference=2` | 笔记本双显卡走独显 |

## 实测数据（Win10 23H2 / i7-12700H / RTX 3060 Laptop / 1920×1080@165Hz / 125%）

在同款环境下验证过：

- `matchMedia('(display-mode: standalone)').matches === true`
- `navigator.permissions.query({name:'pointer-lock'})` → **granted**
- `navigator.permissions.query({name:'keyboard-lock'})` → **granted**
- `element.requestPointerLock()` → **LOCKED**；`navigator.keyboard.lock(['Escape','KeyW'])` → **OK**
- WebGL：`ANGLE (NVIDIA GeForce RTX 3060 Laptop GPU, D3D11)`，`webgl2: true`
- 解码：H.264 / **H.265(HEVC)** / VP9 / AV1 全部 `probably`；`MediaSource.isTypeSupported('hvc1...')` → true
- 窗口被全屏盖住：rAF 仍 165fps
- 单实例：重复双击只亮已有窗口；**普通浏览器标签页标题相同时也不会被误抓**
- 安装 → 卸载 → 再安装 往返测试通过，无残留

## 安装

**要求**：Windows 10/11 + Microsoft Edge（系统自带）。可选 Python 3 + Pillow 用于自动抓官方图标，没有就用 `assets\` 里的备用图标。

```
1. 到 Releases 下载 ZIP（或 Code → Download ZIP）并解压
2. 双击 Install-SrCloud.cmd
3. 桌面 / 开始菜单出现「云·星穹铁道」和「云·星穹铁道（全屏）」
```

> 如果你是从 GitHub 网页下载的 ZIP，Windows 会给文件打上"来自网络"标记。
> 首次运行 PowerShell 脚本可能提示无法加载；右键 ZIP → 属性 → 勾选"解除锁定"再解压即可。
首次启动需要登录一次米哈游通行证（短信或密码），之后免登录。

### 安装参数

```
Install-SrCloud.ps1 [-Target <目录>] [-NoShortcuts] [-NoKiosk] [-NoGpuPreference]
```

| 参数 | 作用 |
|---|---|
| `-Target` | 装到别处（默认 `%LOCALAPPDATA%\SrCloud`） |
| `-NoShortcuts` | 不创建桌面/开始菜单快捷方式 |
| `-NoKiosk` | 不创建「（全屏）」变体 |
| `-NoGpuPreference` | 不动 GPU 偏好（不改任何注册表） |

### 手动启动

不装快捷方式也能直接用：

```
powershell -ExecutionPolicy Bypass -File Launch-SrCloud.ps1
powershell -ExecutionPolicy Bypass -File Launch-SrCloud.ps1 -Kiosk
```

## 卸载

双击安装目录里的 `Uninstall-SrCloud.cmd`。它会删掉快捷方式、GPU 偏好、整个安装目录，默认连登录态一起清掉。

想**保留登录态**只删外壳：

```
powershell -ExecutionPolicy Bypass -File Uninstall-SrCloud.ps1 -KeepProfile
```

## 常见问题

**Q：为什么不用官方客户端？**
官方没有云星铁 PC 客户端。那些"云星铁电脑版下载"的第三方站点（3839、9game、ali213 之类）都是导流/捆绑包，别下。

**Q：网页端能充值吗？**
不能。站点自己会提示"抱歉，网页端暂不支持商品购买，请前往客户端进行购买"。买时长还是得去官方客户端——这一点任何封装都绕不过。

**Q：登录时弹出的窗口跑到普通 Edge 里了？**
正常。通行证流程需要普通窗口，它在同一个独立配置里，不会污染日常浏览。

**Q：画面四周还有边距？**
游戏内 **设置 → 图像 → 自定义边距拉满**，或直接按 `F11`。

**Q：窗口比屏幕大/被切掉？**
1.0.0 已按 DPI 缩放换算尺寸。如果你的缩放很特殊还溢出，改 `Launch-SrCloud.ps1` 里 `$screen.Width - 24` / `$screen.Height - 80` 这两个余量。

**Q：能禁掉 F5 / F12 吗？**
`--app` 模式不拦这些快捷键（这是它与自建 WebView2 外壳的主要差别）。如果你需要彻底禁用，那是另一个方案的工作量。

**Q：会不会被判定为外挂/多开？**
不会。这就是普通浏览器打开官方网页，只是换了外壳和窗口形态；没有注入、没有改包、没有模拟输入。

## 目录结构

```
sr-cloud-client/
├─ Install-SrCloud.cmd      # 双击安装
├─ Install-SrCloud.ps1
├─ Uninstall-SrCloud.cmd    # 双击卸载
├─ Uninstall-SrCloud.ps1
├─ Launch-SrCloud.ps1       # 启动逻辑（单实例 + DPI + 参数）
├─ Launch-SrCloud.vbs       # 隐藏控制台的包装
├─ Launch-SrCloud-Kiosk.vbs # 全屏变体
├─ SrCloud.Common.ps1       # 共用函数
├─ assets/                  # 备用图标
└─ screenshots/
```

安装后 `%LOCALAPPDATA%\SrCloud` 里会多出 `SrCloud.ico` 和 `EdgeProfile\`（浏览器配置）。

## 免责声明

非官方工具，与米哈游 / HoYoverse 无关。它不修改游戏、不绕过时长或付费限制，只是用系统自带的浏览器引擎把官方网页包成一个窗口。使用前请自行确认符合[米哈游用户协议](https://user.mihoyo.com/)。

## License

[MIT](LICENSE)

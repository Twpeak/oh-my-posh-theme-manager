# Oh My Posh Theme Manager

一个面向 PowerShell 的轻量主题管理模块。所有功能统一通过 `pt` 命令调用，支持主题下载、验证、切换、随机选择、视觉预览和 Tab 补全。

## 功能

- 单一命令入口：`pt`
- 自动下载、验证并缓存官方主题
- PowerShell 启动不访问网络
- 支持 PowerShell 7 和 Windows PowerShell 5.1
- 主题名称 Tab 补全
- 默认只显示精选主题，避免输出整个目录
- 一键打开[官方主题视觉预览](https://ohmyposh.dev/docs/themes)
- 无需知道主题名称即可随机切换
- 支持删除指定主题或一键清理全部本地主题

## 前置条件

- Windows PowerShell 5.1 或 PowerShell 7
- 已安装 [Oh My Posh](https://ohmyposh.dev/docs/installation/windows)
- 建议使用 Nerd Font，例如 JetBrainsMono Nerd Font

## 安装

```powershell
git clone https://github.com/Twpeak/oh-my-posh-theme-manager.git
cd oh-my-posh-theme-manager
.\install.ps1
```

指定初始主题：

```powershell
.\install.ps1 -DefaultTheme catppuccin_mocha
```

重新打开 PowerShell，或运行 `. $PROFILE`。

## 使用

```powershell
pt help                      # 显示帮助
pt current                   # 查看当前主题
pt set craver                # 切换主题
pt set cat<Tab>              # Tab 补全主题名称
pt random                    # 从完整目录随机切换
pt random -i                 # 仅在本地主题中随机切换
pt change                    # 用方向键选择并切换本地主题
pt rm craver                 # 删除指定的本地主题
pt rm all                    # 删除全部本地主题
pt preview                   # 打开官网视觉预览
pt update                    # 更新官方主题目录
pt reload                    # 重新加载当前主题
pt set craver -Force         # 强制重新下载
```

## 主题列表

```powershell
pt list                      # 只列出精选和已安装主题名称
pt list -Open                # 下载精选主题并显示终端预览
pt list -All                 # 完整主题名称目录
pt list installed            # 已安装主题及终端预览
```

`pt rm` 只会删除本管理器下载到 `~/.config/ohmyposh` 的主题，不会修改 Oh My Posh 自带主题。如果删除了当前主题，会自动回退到 Oh My Posh 默认提示符。

也可以查看 PowerShell 标准帮助：

```powershell
Get-Help Invoke-PoshTheme -Full
```

## 本地文件

```text
~/.config/ohmyposh/
├── current-theme.txt
├── theme-catalog.txt
├── OhMyPoshThemeManager.psm1
└── themes/
    └── *.omp.json
```

主题配置来源于 [Oh My Posh 官方主题仓库](https://github.com/JanDeDobbeleer/oh-my-posh/tree/main/themes)。

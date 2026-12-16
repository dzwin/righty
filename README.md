# 小右键 Righty

一个 macOS 访达右键菜单小工具，功能参考 [超级右键 iRightMouse](https://www.irightmouse.com/) 里常用的几项。常驻菜单栏，没有 Dock 图标，关掉窗口进程还在。

## 功能

- **新建文件**：在右键的目录下创建 `未命名.后缀`，重名会自动加序号。内置 22 种类型，默认只启用常用的 TXT、RTF、XML、Word、Excel、PPT，其余在设置里勾选。子菜单第一项「通过窗口创建新文件」会弹出系统存储面板，可以直接选位置和格式。Word / Excel / PPT 带空白模板，其他类型也可以自己选模板。
- **常用目录**：子菜单里放几个常去的目录，点一下就在访达打开。主窗口里可以增删、改名、改路径。图标直接用访达里该目录自己的图标。
- **拷贝路径**：复制选中项的完整路径，多选用换行分隔；在窗口空白处右键就复制当前目录。
- **添加到常用目录**：把当前目录加进「常用目录」。
- **隐藏 / 取消隐藏**：给当前目录下的所有目录和文件（或选中的项目）打上 / 清掉隐藏标记（`chflags hidden`），不切访达的「显示隐藏文件」开关，也不重启访达。
- **进入终端**：在选中目录（或当前窗口目录）打开系统「终端」。
- **工具箱**：主窗口多了「工具箱」页，可以开关、改名这些操作；只在合适的时候出现在右键菜单里。编辑器类条目在装了对应 App 时显示该 App 自己的图标，没装时用内置的彩色图标，其他工具也有各自的图标：
  - 文件信息、发送快捷方式到桌面、隔空投送、拷贝文件(夹)名称、根据文件名新建文件夹（建同名文件夹并移入）、剪切、彻底删除（默认二次确认）、授予选择的文件写入权限
  - 图片转换：webp / heic / jpg / png / ICNS / Mac 图标集 / iOS 图标集，只在选中图片时出现
  - 用 iTerm2、VSCode、Sublime Text、Warp、Obsidian、Typora、IntelliJ IDEA、HBuilderX 等 25 个编辑器打开，默认关闭，装了对应 App 才会出现在菜单里
  - 压缩为 zip、解压到当前文件夹（只对 zip 出现）
  - 「拷贝路径」「添加到常用目录」「隐藏/取消隐藏」「进入终端」也都在工具箱列表里管理

菜单里的「新建文件夹」「显示简介」「排序方式」是系统自带的，Righty 只是往后面追加自己的项。iShot 截图、百度/谷歌翻译、二维码和 7z 这些依赖第三方服务或工具的功能没有做。

## 使用

打开 `/Applications/小右键.app`，第一次启动会自动注册并启用访达扩展（会重启一次访达）。

如果右键没看到菜单，点菜单栏图标打开主窗口，在「使用说明」里点「启用扩展」或「重启访达」；也可以在终端里执行：

```sh
/usr/bin/pluginkit -e use -i com.dzwin.righty.finder
/usr/bin/killall Finder
```

同时启用别的右键扩展（比如超级右键）时可能会互相挤占菜单，停用其中一个就行。

在桌面、文稿、下载这些目录里操作，macOS 可能会弹权限请求。在空白处右键第一次执行操作时会问要不要控制访达，点允许，用来取当前窗口的路径。

配置和日志都在 `~/Library/Application Support/Righty/`，`config.json` 是设置，`log.txt` 是操作记录。

## 构建

需要 macOS 14+、Xcode 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```sh
xcodegen generate
xcodebuild -project Righty.xcodeproj -scheme Righty -configuration Release -derivedDataPath build build
```

默认用 ad-hoc 签名（`CODE_SIGN_IDENTITY = "-"`），本机用没问题。要对外分发的话换成自己的 Developer ID 再公证。

## 实现说明

- FinderSync 扩展必须开沙盒才会被系统加载，但沙盒里没法给访达发信号，也不能可靠地启动别的 App。所以扩展只画菜单，点击后把动作和右键上下文写进 `commands/` 队列，交给主程序执行。
- Finder 转发菜单给菜单进程后 `representedObject` 会丢，菜单项参数是通过 `tag` 传的。
- 空白处右键时 `targetedURL()` 经常是 nil，这时用 AppleScript 问访达要 `insertion location`。
- 所有配置都存在本地，不联网，也没有账号。

## 目录

```
Righty/          主程序（SwiftUI，非沙盒）
  Views/         设置界面
  Templates/     内置空白 Office 模板
  UIIcons/       界面用的 96px 图标
RightyExt/       Finder 扩展（FinderSync，沙盒）
  MenuIcons/     16px / @2x 菜单图标
Shared/          配置模型、日志
scripts/         图标加工、模板生成脚本
```

## 许可

[MIT](LICENSE)

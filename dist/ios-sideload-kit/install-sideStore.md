# SideStore · 首次用 Windows，之后用手机刷新

适用 iOS 15.0+。准备一台信任的 64 位 Windows 电脑、可传数据的 USB 线、已设锁屏密码的 iPhone、稳定 Wi-Fi 和自己的免费 Apple 账户。32 位 Windows 和 Windows 10 ARM 不适合此流程。

## 操作卡 A　iPhone 使用者在电脑上操作

1. 从 [Apple 官网下载 64 位 iTunes](https://www.apple.com/itunes/download/win64)，安装后打开一次。若链接变动，按 [SideStore 官方准备页](https://docs.sidestore.io/docs/installation/prerequisites) 的 Windows 一节选择 Apple 入口。
2. 在 [iloader 官方 Releases](https://github.com/nab138/iloader/releases/latest) 展开 Assets，选择适合电脑架构的 Windows 安装程序，优先 MSI。不要下载 Source code。
3. 解锁 iPhone，插线，手机点「信任此电脑」并在手机输入锁屏密码。先确认 iTunes 能识别手机。
4. 打开 iloader，由本人登录免费 Apple 账户并自行完成双重认证。选中自己的 iPhone → **Install SideStore (Stable)**。等待安装与配对完成。若提示选择配对文件，只用本机为这台手机生成的文件，绝不转发。
5. 没有 Windows 但有 Mac 也能初始化。按官方准备页选择 macOS 对应的 iloader，使用 Finder 信任手机，然后从第 4 步继续。

## 操作卡 B　iPhone 使用者在手机上操作

1. 设置 → 通用 → VPN 与设备管理 → 开发者 App，核对为自己的账户后信任。iOS 18 及以后可能显示「允许并重新启动」，按系统提示完成。
2. iOS 16+ 再到设置 → 隐私与安全性 → 开发者模式，开启并重启，解锁后确认。iOS 15 跳过此步。此选项有安全影响，只在了解提示后开启。
3. **新安装**按 [官方准备页的 VPN 部分](https://docs.sidestore.io/docs/installation/prerequisites)，从其中的 App Store 入口安装 WireGuard，下载官方指定配置，点 + 从文件导入，允许 VPN 配置并打开 SideStore 隧道。不要导入陌生配置。
4. 打开 SideStore，按需允许本地网络。Settings → User Customizations → EMProxy (WireGuard) Server，启用后点 Restart Now 并重新打开。
5. **如果已经安装 LocalDevVPN 或 StosVPN**，可连接其中一个，跳过第 3、4 步中的 WireGuard 和 EMProxy 配置。只开一套，不必另找旧版下载。使用其他 VPN 时可能冲突。
6. 在 SideStore 登录与 iloader 相同的账户，进入 My Apps，先点 SideStore 右边的剩余天数手动刷新一次。确认成功再断开电脑。若提示撤销证书，先确认是否会影响同账户下其他 App。

## 操作卡 C　装轻音和续签

1. 把主包 .ipa 存进「文件」。连 Wi-Fi 并启用上面选好的本地 VPN。
2. 打开 SideStore → My Apps → 左上角 + → 选轻音 IPA → 等待安装。已装 SideStore 的免费账户最多再同时激活两个侧载 App。
3. 打开轻音，试导入一首自有音频。设置每 5～6 天提醒，在到期前连 Wi-Fi、开本地 VPN、点 **Refresh All**，核对 SideStore 和轻音的剩余天数都已更新。安装、更新和刷新期间保持连接，平常听歌不需要 VPN。
4. 如果 SideStore 本身已过期，需要重新借电脑修复。不要先删轻音。

[官方安装步骤（按系统版本切换）](https://docs.sidestore.io/docs/installation/install) · [SideStore 官方首页](https://sidestore.io/) · [故障排查](troubleshooting.md)

# Sideloadly · 用 Mac 或 Windows 安装

适合没有 Windows 但有 Mac、临时安装或 SideStore 无法使用时。**仍然需要电脑**。没电脑时先借可信设备。iOS 14 只有拿到专用 IPA 才能尝试。

## 操作卡　由 iPhone 使用者本人完成

1. 准备自己的免费 Apple 账户、符合系统要求的轻音 IPA、USB 数据线、联网电脑。建议用自己控制的闲置小号。
2. 从 [Sideloadly 官网](https://sideloadly.io/) 选 macOS 或 Windows 下载。Windows 按官网 FAQ 使用 Apple 网站版 iTunes 和 iCloud，勿混装商店版。可从 [Apple 官网获取 iTunes](https://www.apple.com/itunes/download/win64)，iCloud 用 FAQ 内指向 Apple 的 Web iCloud 链接。若需要更换已安装的同步软件，先备份并确认没有正在同步的文件。
3. 解锁手机并插线，在手机点「信任」，在电脑 Finder 或 iTunes 确认识别到设备。
4. 打开 Sideloadly，核对设备，拖入 .ipa 或点图标选择。保留常规 Apple ID Sideload，不注入插件，不随意改 Bundle ID。填自己的 Apple 账户，点 Start，由本人在工具内完成认证。等到 Done。
5. 手机设置 → 通用 → VPN 与设备管理 → 开发者 App → 只信任自己的账户。如需重启，按提示操作。iOS 16+ 还要在「隐私与安全性」打开开发者模式并重启确认。理解系统安全提示后再继续。
6. 打开轻音，点「导入」选择本地歌曲。不需要 SideStore 的 LocalDevVPN、WireGuard 或 EMProxy。
7. **免费签名通常 7 天到期，同时最多 3 个 App。** 建议每 5～6 天用同一账户和相同标识覆盖续签。每次都要有电脑参与，最稳妥是 USB 重装。启用官方自动刷新后，电脑也需开机、后台程序运行且能通过 USB 或配置好的同网 Wi-Fi 找到手机。
8. 借来的电脑不要保存登录凭据或留下配对资料。若想以后少用电脑，iOS 15+ 可以先比较 [SideStore](install-sideStore.md) 路线。

[故障排查](troubleshooting.md) · [返回首页](README-给iOS用户.md)

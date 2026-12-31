# 轻音 iPhone 安装排查

按出现问题的阶段往下看。**先保留原始音频，不要先删应用。**

| 现象 | 处理方法 |
|---|---|
| 收到的是 ZIP、APK 或源码 | ZIP 先解压，找到 .ipa。只有文档或 APK 时向发送者索取 iOS 包，改后缀无效。 |
| iOS 版本过低 | 主包需要 iOS 15+。iOS 14 只尝试已验证的专用包。TrollStore 的兼容性不能改变应用的最低系统。 |
| 没有 Windows | Mac 可用 Sideloadly，也可按 SideStore 官方 macOS 指南初始化。没有电脑且没有已安装的可用工具，先借电脑。 |
| 电脑看不到手机 | 解锁、换数据线和 USB 口、点信任，先让 iTunes 或 Finder 识别。Windows 注意两条路线的驱动要求不同。 |
| 登录或双重认证失败 | 检查网络、自动日期和账户状态。只在工具内本人操作，频繁失败先停止重试。不要把验证码发给别人。 |
| 达到数量限制 | 免费签名最多同时 3 个 App，SideStore 自身占一个。先确认备份，再停用不需要的 App。若提示每周 App ID 达上限，等待到期，不要反复改标识。 |
| 不受信任的开发者 | 设置 → 通用 → VPN 与设备管理 → 开发者 App，仅信任自己的账户。联网验证。iOS 18+ 可能需要允许并重启。 |
| 找不到开发者模式 | iOS 15 无此开关。iOS 16+ 先完成签名安装，再到设置 → 隐私与安全性查看，按系统提示重启。受管理设备需咨询管理员。 |
| SideStore 刷新失败 | 连 Wi-Fi、允许本地网络、打开本地 VPN。新配置核对 WireGuard 隧道及 EMProxy，已用 LocalDevVPN 则不重复配置。先刷新 SideStore 再 Refresh All。 |
| 配对文件失效 | iOS 更新、还原或随机失效后，回到 [SideStore 官方安装页](https://docs.sidestore.io/docs/installation/install) 的配对帮助，用本人电脑和这台手机重新生成。文件不得外发。 |
| 轻音 7 天后打不开 | SideStore 仍有效时刷新轻音。SideStore 也过期就用 iloader 在电脑恢复。Sideloadly 用户用同一账户、相同标识覆盖安装。删 App 可能清掉本地数据。 |
| 安装包无效或无法验证完整性 | 确认收到的是完整 IPA，并核对发送者的 SHA-256。普通系统需先用工具签名，检查网络、可用空间、是否过期和账户是否一致。 |
| 更换签名账户后提示冲突 | 不要直接卸载。优先用原账户和原工具续签。新标识可能形成独立应用，不能读取原队列。 |
| 歌曲无法选择、导入或播放 | 在「文件」确认音频已下载，不是受保护的订阅缓存。用自己有权使用、系统可解码的 MP3、AAC/M4A 或 WAV 测试。损坏、缺失或编码不支持的文件需重新获取合法原件。 |
| 没声音或锁屏没显示 | 检查轻音内音量、系统媒体音量和蓝牙输出，先前台播放再锁屏。拔出耳机后应暂停。来电后若系统未允许自动恢复，手动点播放。 |

## 仍需反馈时

只发系统版本、机型、工具名、失败步骤和打码后的错误文字。隐藏邮箱、序列号、设备 ID、二维码、配对文件和签名信息。不要发送账户密码或验证码。

[SideStore](https://sidestore.io/) · [iloader](https://github.com/nab138/iloader/releases/latest) · [TrollStore 兼容表](https://ios.cfw.guide/installing-trollstore/) · [Sideloadly](https://sideloadly.io/)

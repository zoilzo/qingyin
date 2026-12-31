# 轻音 iPhone 本地播放器 · 2.47.4 (73)

本目录是独立的 iOS 原生目标。Android 的 Media3 服务与桌面版的 VLCJ 均不能直接链接到 iOS。此处沿用轻音图标和本地队列行为，以 SwiftUI、AVAudioPlayer、AVAudioSession、MPRemoteCommandCenter、MPNowPlayingInfoCenter 实现。播放用户导入的音频。联网识别和在线歌词按用户操作请求 QQ 音乐、网易云及酷我。账号、云同步与分享社区使用现有轻音账号服务。无音源下载。

- 工程 QingYin.xcodeproj，目标 QingYin，Swift 5 模式，iPhone arm64，默认 io.github.zoilzo.qingyin。
- 从「文件」选音频，按安全作用域读取并复制到 Application Support/Audio。音频按 UUID 保存，切勿用队列索引寻找文件。移除前确认，只删除私有副本。
- 嵌入标签优先，缺失时识别「歌手 - 歌名」并保留版本文字。内嵌图片缩略显示。队列、模式、应用内音量和进度保存在本地，每五秒及暂停、切入后台时保存。重启后等待用户点播放。
- 不含音频、外部解码器、预置凭据和签名材料。导入会占用额外空间，重要原件自行保留。

## GitHub 构建操作卡

1. 仓库所有者检查准备公开的 iOS 文件，使用本人 GitHub 权限推送 ios/ 开头的分支。只在公开仓库启用本任务。代码和工作流将公开，原 Android、Windows 和服务端工程不会被提交。
2. 打开 https://github.com/zoilzo/qingyin/actions ，按分支和提交号选择 QingYin iOS unsigned。首次在非默认分支通过 push 触发。合入默认分支后也可以 Run workflow。若禁用了 Actions，需由仓库所有者允许 GitHub 官方 Actions。
3. 工作流只请求 contents: read，checkout 不持久化凭据。使用标准 macos-15-intel、Xcode 16.4、系统 Python 和 clang，无需包管理器、证书、Secrets 或 Apple 登录。私有仓库自动跳过。不得把签名材料加入仓库。
4. 主任务先执行结构、C、Swift 测试，再用 iphoneos、arm64 编译并检查 IPA。兼容任务尝试部署到 iOS 14，失败不影响主包。看运行摘要确认兼容包状态，不能以主任务通过推断 iOS 14 通过。
5. 登录 GitHub 后在运行页底部 Artifacts 下载 QingYin-iOS-2.47.4-unsigned，七天内保存。解压后找到 QingYin-2.47.4-unsigned.ipa 及同名 .sha256，工具包在 dist/ios-sideload-kit。可选的 QingYin-iOS14-2.47.4-unsigned 仅对应 iOS 14。使用 Get-FileHash -Algorithm SHA256 核对后把对应 IPA 和指南发给用户。不要把源码 ZIP 当成应用。此任务不会创建 Release 或联系任何用户。
6. 安装、登录、信任和续签由每位用户本人在设备上完成，见 [安装分流](../dist/ios-sideload-kit/README-给iOS用户.md)。

## 开发验证

macOS 和 Xcode 环境下从仓库根目录执行，完整命令以 .github/workflows/build-ios.yml 为准。

```sh
mkdir -p .build
python3 ios/tests/check.py
xcrun --sdk macosx clang -std=c11 -Wall -Wextra -Werror ios/tests/core.c -o .build/core
.build/core
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -import-objc-header ios/Core.h ios/Library.swift ios/tests/LibraryChecks.swift -o .build/state
.build/state
bash ios/build.sh 15.0
bash ios/build.sh 14.0
```

## iPhone 使用者操作卡 · 请测试后反馈

用自己合法持有的三首短音频和一个损坏的副本，降低系统音量后操作。不要发送歌曲、设备标识或账户资料。

| 操作 | 预期 |
|---|---|
| 首次打开、取消导入、导入坏文件 | 空队列不自动播，失败能返回继续导入 |
| 从本机和云端「文件」多选，随后移走外部原件 | 已导入副本可播放，未下载的云文件如失败会提示 |
| 播放时锁屏，切后台等待跨曲 | 音频继续，锁屏和控制中心更新曲名、封面与进度 |
| 控制中心暂停、播放、前后切歌、拖动 | 与应用同步。快速切换十次，旧结束事件不跳过新歌 |
| 顺序到尾、单曲、列表循环、随机 | 停在末首开头、重复一首、回到首曲、多首时不连续重复 |
| 拔出耳机、接听来电、来电时手动暂停 | 拔出暂停，只有系统允许且用户未取消才恢复 |
| 调应用音量，拖到中段，暂停，关闭重开 | 音量、队列、曲目和进度恢复，不自动响起 |
| 移除前一首、当前曲、最后一首 | 当前曲保持或顺延，清空后停播，原文件不变 |

如有失败，请记录系统版本、测试步骤和脱敏错误。未在真实设备验证的项目不得标为通过。

## iOS 2.47.4（构建 73）对照与实机操作卡

参照 Android c61f9fc，排除 Android 2.48.0 MetadataMatch。保留既有 iOS Bundle ID 和 library.v1。上次 iPhone 本地版标为 2.48.0 (72)，本次显示版本较低，构建号递增。覆盖安装前保留原始音乐及旧包，若签名工具拒绝降版不要卸载。侧载签名团队变化可能导致钥匙串无法访问。

- 匹配：自动补全用 60 分门槛，按主要歌手与歌名投票。分数用于排序，可能大于 100。手工确认后批量补全必须跳过该曲。试验期间切歌和关闭面板，不能把旧响应写给下一首。使用自有歌词验证时间戳、偏移、翻译、点击跳转、重启缓存及断网回退。
- 本机：检查歌曲行收藏、菜单、曲库分类、倍速、定时停止、最近播放、累计收听、小时歌单。创建歌单，导出为 JSON 后再导入，确认原歌单不变。视频仅从文件打开。听歌助手仅支持用户自备的免鉴权 HTTPS 兼容服务，默认不联网，不能直接控制播放器。
- 账号：使用独立测试账号验证注册、登录、新设备验证、改密、资料、退出和重开；不在主账号试验注销。账号 API 固定为轻音现有地址，禁用 HTTP 跳转。会话进钥匙串。验证收藏上传前可预览、云端歌单导入和无匹配音频时的提示。分享、反馈及举报仅在有真实需要时操作。
- 云端只追加手动确认的平台曲目信息，不能推断 Android 原始播放 URI。云端已有键保留，本地无精确键时按唯一同名、歌手、专辑及相近时长匹配。跨端有重复可能。未做删除传播、历史回写或偏好覆盖。
- 范围：未接平台账号 Cookie、在线音视频流抓取、下载、插件、Android 悬浮窗及安装器。没有嵌入付费服务或外部解码器。系统解码能力、第三方目录与歌词可用性受版本、地区和授权限制。

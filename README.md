<div align="center">

<img src=".github/readme/crest.svg" alt="ForeverGo 徽标" width="112">

# ForeverGo · 华为 Mate 80 自用调试版

**[下载 M80 11 正式版 APK](https://github.com/HawZZ/ForeverGo/releases/download/cn-268-m80-11/ForeverGo-CN-268-M80-11.apk)** · [11 更新说明](https://github.com/HawZZ/ForeverGo/releases/tag/cn-268-m80-11) · [12 Beta 测试版](https://github.com/HawZZ/ForeverGo/releases/tag/cn-268-m80-12-beta.1) · [原仓库](https://github.com/racha/ForeverGo)

</div>

**非原创声明**　ForeverGo 由 [HouseLegend（racha）](https://github.com/racha) 和上游贡献者开发。本仓库是 [racha/ForeverGo](https://github.com/racha/ForeverGo) 的个人 Fork。我以[国服测试版 268](https://github.com/racha/ForeverGo/releases/tag/cn-test-268) 为基础，在自己的华为 Mate 80 上通过卓易通调试了战网登录、Wine 启动和 Vulkan 显示问题。这里的「正式版」仅指本仓库的 M80 发布渠道。

> [!WARNING]
> **国服有封号风险。** [原作者的风险说明](https://github.com/racha/ForeverGo/releases/tag/cn-test-268) 提醒，ForeverGo 未经网易批准，使用可能导致账号被封禁、已购游戏时间损失。M80 版同样存在风险。请自行决定是否使用。出现账号安全、反作弊警告或设备异常发热时，请立即停止。

## 选择版本

| 版本 | 适合谁 | 验证范围 |
| --- | --- | --- |
| **[M80 11 正式版](https://github.com/HawZZ/ForeverGo/releases/tag/cn-268-m80-11)** | 希望沿用已验证的 Mate 80 启动设置 | 一部 Mate 80 上，国服战网网页方式连续 3 次到达角色选择或创建界面 |
| [M80 12 Beta 1](https://github.com/HawZZ/ForeverGo/releases/tag/cn-268-m80-12-beta.1) | 愿意测试「M80 · 60 帧节能」的用户 | 已完成构建和离线测试，尚未真机验证。60 FPS 是目标上限，实际帧率及降温效果待测 |
| [上游通用版](https://github.com/racha/ForeverGo/releases) | 希望使用原作者发布的通用 Android 版本 | 机型、地区和版本请以对应的上游发布说明为准 |

## M80 11 正式版更新

从启动器点击「开始游戏」，可能还没看到战网页就报 Wine 状态码 1，也可能已经登录，随后黑屏回到启动器。两种现象涉及不同阶段。11 版针对这台 Mate 80 遇到的几类问题做了以下调整。

| 遇到的问题 | 11 版的处理 |
| --- | --- |
| Wine 启动时偶发地址冲突 | 增加「恢复」入口。只在固定地址已被占用时有限次重试，避免把所有状态码 1 都当成同一故障。 |
| 战网页认证完成后，游戏进程没有启动 | 启动前检查当前容器中遗留的注册表临时文件。仅在 Wine 已退出且文件符合条件时隔离旧文件，保留已有注册表和应用数据。 |
| 游戏开窗或尺寸变化时黑屏、闪退 | 适配 GameNative 的原生传图路径，处理窗口尺寸变化以及 Vulkan 交换链的释放。保留原有封装供切换。 |
| 退回启动器后看不出失败位置 | 增加「M80 · 上次启动」和独立离线自检。登录助手等游戏结束后记录游戏子进程的退出码，便于区分登录、开窗和退出阶段。 |

### 真机验证

2026 年 12 月 31 日，使用一部 **华为 Mate 80**，系统为 HarmonyOS 7.0.0.130，卓易通 1.0.11.2，GPU 为 Maleoon 920。

- **真实游戏**　沿用已有战网登录状态，从启动器连续启动 3 次，全部到达角色选择或创建界面。前两次从游戏正常退出，游戏进程退出码均为 0。第三次保留在游戏内。
- **Wine 离线自检**　原入口的地址预留通过 47/64 次，恢复入口通过 64/64 次。此项只检查启动前的地址预留，不涉及战网登录。
- **图形离线自检**　6 轮全部通过，覆盖 6 次窗口尺寸变化和 15 次交换链释放。
- **已知限制**　实际游玩时仍有明显发热。上述结果只覆盖这一台设备和已有登录状态，未覆盖每次清空会话后登录、长时间团本或稳定 60 帧。

### 在 Mate 80 上安装

1. 从[本仓库的 11 正式版](https://github.com/HawZZ/ForeverGo/releases/tag/cn-268-m80-11) 下载 `ForeverGo-CN-268-M80-11.apk`。普通安装只需要 APK。
2. 在文件管理中用卓易通打开 APK，确认目标是 **ForeverGo M80**。它的包名为 `app.wowforeverytouch.m80`，可与原版国服和国际版并存，单独下载和保存游戏数据。遇到签名冲突、要求卸载、覆盖其他应用或风险拦截，请停止安装。
3. 首次设置选择「应用存储」、国服、简体中文和「战网」网页登录。使用 Wi-Fi 下载启动组件。进入游戏后还会继续下载数据，请预留充足空间。
4. 首页显示「开始游戏时在浏览器中登录」后，点击「开始游戏」。在手机上自行完成战网认证、服务器和角色选择。

11 保留真机验证时的原始签名和文件。版本码为 `26811`，应用内显示 `0.0.1-beta.6-cn-m80.11-dev`。已经安装相同文件的用户无需重装。

### 11 版实测设置

| 位置 | 选择 |
| --- | --- |
| 启动器 | 国服，战网网页登录 |
| 设置 → 解决问题 | M80 传图方式「原生」，M80 Wine 入口「恢复」，M80 DXVK 版本「2.6.2」 |
| 设置 → 解决问题 | 开启「精简 Wine 组件」和「登录前恢复 Wine 启动」，平时关闭「记录问题」 |
| 设置 → 画面 | 实测输出 1428 × 646，关闭帧生成，开启过热保护 |
| 设置 → 画面 → 驱动 | 系统驱动，自动封装。实测使用 GameNative 20261227.1 |
| 驱动 → 精细调节 | 关闭「M80 画面同步」，纹理转换选择「仅封装层」 |

若又退回启动器，先查看「设置 → 解决问题 → M80 · 上次启动」，记录停在哪一步及错误码。请勿公开账号、密码、验证码、登录截图或原始日志。平时从游戏菜单正常退出，避免在保存期间强制关闭应用。

**已装 12 的用户**　12 的版本码为 `26812`。如需恢复 11 的画面合成方式，正常退出游戏，关闭「设置 → 画面 → M80 · 60 帧节能」后重新启动。请勿直接降级或清除应用数据。

<details>
<summary>校验 11 正式版安装包</summary>

将 [APK](https://github.com/HawZZ/ForeverGo/releases/download/cn-268-m80-11/ForeverGo-CN-268-M80-11.apk) 与对应的 [.sha256 文件](https://github.com/HawZZ/ForeverGo/releases/download/cn-268-m80-11/ForeverGo-CN-268-M80-11.apk.sha256) 放在同一目录。在 macOS 终端执行以下命令。

```sh
shasum -a 256 -c ForeverGo-CN-268-M80-11.apk.sha256
```

- 文件 SHA-256 为 `8b7d7aeed676a5c9f325daaca5796e46f00c0bb90be5703a2c617dd9586be2e5`。
- APK 签名证书 SHA-256 为 `e20ed200f6733013039addbabe2bf50a24f3a44a23d4cbf12bfee506a0fa7943`。

如校验不一致，请勿安装。本仓库的 M80 包使用独立签名，原仓库的 GitHub 构建证明只适用于由其流水线发布的文件。

</details>

## 源码和分支

| 入口 | 内容 |
| --- | --- |
| [main](https://github.com/HawZZ/ForeverGo/tree/main) | 通用版主线，跟进审核通过的上游更新。构建 M80 时请选择下方对应标签 |
| [11 正式版源码](https://github.com/HawZZ/ForeverGo/tree/cn-268-m80-11) · [构建说明](https://github.com/HawZZ/ForeverGo/releases/download/cn-268-m80-11/BUILD-M80.md) | 以 `cn-test-268` 为基线，保留真机验证版本的完整源码 |
| [12 Beta 源码](https://github.com/HawZZ/ForeverGo/tree/cn-268-m80-12-beta.1) · [相对 11 的改动](https://github.com/HawZZ/ForeverGo/compare/cn-268-m80-11...cn-268-m80-12-beta.1) | 60 帧节能测试，沿用 11 的登录助手与 Wine 运行组件 |
| [m80/next](https://github.com/HawZZ/ForeverGo/tree/m80/next) | M80 后续开发。包含[上游 PR #65](https://github.com/racha/ForeverGo/pull/65) 的菜单和布局中文补充，尚未进入上述两个发布包 |

各版 Release 附带应用补丁、独立的 Mesa 补丁及校验文件。从标签获取的源码已包含应用改动。自行构建需要准备运行组件和自己的签名密钥，具体步骤见对应版本的 `BUILD-M80.md`。

## 上游 ForeverGo 项目

以下通用版介绍和设备反馈整理自 [racha/ForeverGo 的原始说明](https://github.com/racha/ForeverGo/blob/e63aef03dfd75fc0f8e17fe3f14374f3598f987b/README.md)。配图来自原仓库。更多说明见[上游中文网站](https://forevergo.app/zh-CN/)和[中文使用指南](https://forevergo.app/zh-CN/guides.html)。

ForeverGo 在 Android 上通过 Wine 和 DXVK 运行《魔兽世界》（WoW Forever）的 Windows ARM64 客户端，游戏文件在设备上从游戏服务器获取。内置插件提供移动摇杆、技能轮盘和界面编辑模式。连接手柄后，触控界面会让出空间。

<img src=".github/readme/home.jpg" alt="上游游戏界面示例，包含角色信息、任务、小地图、摇杆和技能轮盘" width="900">

<details>
<summary>上游 Beta 6 新功能</summary>

<img src=".github/readme/beta6.jpg" alt="竖屏钓鱼模式与折叠屏虚拟手柄示意图" width="900">

- **钓鱼模式**支持竖屏单手操作。
- **虚拟手柄**面向折叠屏，上半屏显示游戏，下半屏显示控制器。上图中的折叠屏布局为示意图。
- 两种模式默认关闭。在「设置 → 操作方式 → 额外模式」打开后重新启动游戏。
- 编辑模式可拖动任务框，也能把小队、团队和任务分别放入独立区域。在齿轮菜单里长按条目并拖动即可排序。

<img src=".github/readme/quest-box.gif" alt="在编辑模式中移动任务框" width="640">
<img src=".github/readme/gear-menu.gif" alt="长按并拖动齿轮菜单中的角色选项" width="480">

[查看上游 Beta 6 完整发布说明](https://github.com/racha/ForeverGo/releases/tag/v0.0.1-beta.6%2B600)

</details>

<details>
<summary>通用 Android 版的配置建议和设备反馈</summary>

上游运行的是桌面版客户端，持续负载较高。以下数据来自原作者及玩家，设备即使采用相同芯片也可能表现不同。Mate 80 的验证情况单列在本文开头。

| 项目 | 原仓库给出的参考范围 |
| --- | --- |
| 芯片 | 起步参考为骁龙 8 Gen 2、8 Gen 3 或 8s Gen 4。建议使用骁龙 8 Elite 或更新型号 |
| 内存 | 起步 8 GB，建议 12 GB。8 GB 设备的样本有限，同类应用曾有进城后内存不足卡死的反馈 |
| 系统 | 64 位 Android 10 或更高版本 |
| 存储 | 游戏建议预留约 80 GB，游玩中会逐步下载约 67 GB 内容。应用另需约 4 GB |
| 账号 | 拥有相应游戏资格的个人战网账号 |

Adreno GPU 可使用 Turnip 或系统驱动。[Mali 与 Immortalis](MALI.md)、Xclipse 和 PowerVR 仍处于实验阶段。接近起步配置的两份反馈在较低设置下约为 30 FPS，其中一份来自同类应用，进入暴风城后降到 17–25 FPS。

上游作者亲自测试过 Samsung Galaxy S26 Ultra（骁龙 8 Elite Gen 5、Adreno 840）。下表整理自截至 2026 年 12 月 18 日的上游玩家和贡献者反馈，多数机型仅有个别样本。

| 设备 | 芯片或 GPU | 上游反馈 |
| --- | --- | --- |
| Samsung Galaxy Z Fold 8 | 8 Elite Gen 5 | 有人运行流畅但很热，也有人卡在登录 |
| Samsung Galaxy Z Fold 8 Ultra | Adreno 840 | 可运行，偶有卡顿 |
| Samsung Galaxy S24 Ultra | Adreno 750 | 可运行 |
| RedMagic 12 Pro | Adreno 850 | 默认设置流畅 |
| RedMagic 10 Pro | Adreno 830 | 有玩家在暴风城报告 60 FPS |
| OnePlus 15 / 15R | Adreno 840 / 829 | 两款均有可运行反馈 |
| OnePlus 12R | 8 Gen 2、Adreno 740 | 起初卡死或闪退，更换 Turnip v27.0.0-R1、限制 30 FPS 后运行了 45 分钟 |
| OPPO Find X9 Ultra | Adreno 840 | 可运行 |
| POCO F9 Pro | 8 Elite Gen 5、Adreno 840 | 换用 Turnip Gen8 V41 后可以启动，尚无实际游玩数据 |
| Pixel 11 Pro XL | PowerVR | 贡献者测试版在 720p 下约 30 FPS |
| Pixel 11 Pro Fold | PowerVR | Beta 4 测试构建在最低设置、720p 下约 30–45 FPS |
| Pixel 11 Pro | PowerVR | Beta 4 测试构建可运行，暴风城不够流畅 |
| Pixel 9 Pro XL | Mali-G715 | 修改版可以运行，有卡顿 |
| Motorola Edge 60 Pro | Mali-G615 | 可运行，未提供帧率 |
| Xiaomi 15T Pro | Immortalis-G925 | 可运行，未提供帧率 |
| Samsung Galaxy S26+ | Exynos 2600、Xclipse | 曾用 GameNative 和系统驱动在极低画质下达到 25 FPS，此后更新手机系统和应用出现画面异常 |
| ASUS ROG Phone 6 | 骁龙 8+ Gen 1 | 多数场景低于 20 FPS，暴风城接近 0 FPS |
| 荣耀 600 | 骁龙 7 Gen 4 | 9–15 FPS |
| Google Pixel 10 Pro | PowerVR | 无法加载 |
| Google Pixel 8 Pro | Mali-G715 | Beta 4 打开即退出 |
| POCO X8 Pro Max | 天玑 9500s | 能启动，颜色异常 |

上游另有骁龙 7 Gen 3 和 865 在同类应用中性能不足的反馈。可查阅[完整设备页](https://forevergo.app/zh-CN/devices.html)和[同类应用反馈](https://forevergo.app/zh-CN/devices.html#similar-apps)。

</details>

<details>
<summary>下载、验证和构建上游通用版</summary>

从[原仓库发布页](https://github.com/racha/ForeverGo/releases/latest)下载对应的 APK 和校验文件。请先核对包名和签名。旧版 WoW Foreverywhere 等安装包可能使用不同密钥。若系统拒绝覆盖，请保留应用和数据，先确认版本及迁移方法。

上游 Beta 4.5 之后的发布包可使用 [GitHub CLI](https://cli.github.com/) 检查构建来源。登录 `gh auth login` 后，把下方示例文件名替换为实际下载的文件名。

```sh
gh attestation verify "ForeverGo-<version>.apk" --repo racha/ForeverGo --signer-workflow racha/ForeverGo/.github/workflows/release.yml
```

上游的 `WoW-Foreverywhere.apk` 和插件 ZIP 也适用。验证可以确认文件和构建流程的关系。部分运行组件来自预编译依赖，请同时查阅来源说明。若应有构建证明却无法验证，请停止安装。M80 独立包请按前文校验。

在通用 `main` 上构建开发版前，先按[开发版构建指南](DEVICE-AGENT.md#build-forevergo-dev)准备 Android SDK、运行组件和 ARM64 登录助手，然后运行以下命令。

```sh
./gradlew --no-daemon --no-watch-fs -Pdev :app:assembleModernDebug
```

安装前再次核对开发包名，单独选择 Debug 仍可能指向日常使用的应用。M80 的构建步骤见上面的版本表。

</details>

### 测试与反馈

[实机测试流程](CONTRIBUTING.md) · [中文测试指南](https://forevergo.app/zh-CN/testing.html) · [驱动对比方法](CONTRIBUTING.md#compare-graphics-drivers) · [自动化调试指南](DEVICE-AGENT.md) · [提交修复](CONTRIBUTING.md#contribute-a-fix)

反馈时请说明机型、GPU、内存、系统和应用版本、图形驱动、封装以及停在哪一步。比较图形方案时，尽量使用同一路线和相同画质，记录帧率、发热及画面异常。请注明是否使用 M80 独立版本。可在[上游 Discord](https://discord.gg/CZVhmYg8qa)交流通用版使用经验。能在上游原版复现的缺陷可附步骤提交到[原仓库 Issues](https://github.com/racha/ForeverGo/issues)。

## 原作者与致谢

ForeverGo 原作者为 **HouseLegend**（[GitHub](https://github.com/racha) · [CurseForge](https://www.curseforge.com/members/houselegend/projects)）。感谢原作者及所有上游贡献者。

项目沿自 [WoW Foreverywhere](https://github.com/YoruDev-Ryland/WoWForeverywhere) 和 jaredgei 的 [wow-forever-android](https://github.com/jaredgei/wow-forever-android)，并使用了以下项目和社区成果。

- [GameNative](https://github.com/utkarshdalal/GameNative)、[Pluvia](https://github.com/oxters168/Pluvia)、[Winlator](https://github.com/brunodev85/winlator) 和 [Bionic Vulkan wrapper](https://github.com/leegao/bionic-vulkan-wrapper)。
- WoW Forever RP6 社区整合包及 [arusiasotto](https://github.com/arusiasotto/wow-forever-a840) 提供的 Proton、DXVK 和 Turnip 构建。
- [lsfg-vk](https://github.com/PancakeTAS/lsfg-vk) 配合用户持有的 [Lossless Scaling](https://store.steampowered.com/app/993090/Lossless_Scaling/)，以及 [ZeroFG](https://github.com/ZeroFGLabs/ZeroFG) 和 [WinNative](https://github.com/WinNative-Emu/WinNative) 的 WFG 帧生成方案。
- [Wine](https://www.winehq.org/)、[Proton](https://github.com/ValveSoftware/Proton)、[DXVK](https://github.com/doitsujin/dxvk)、[Mesa](https://mesa3d.org/)、[FEX-Emu](https://github.com/FEX-Emu/FEX)、[box64](https://github.com/ptitSeb/box64) 和 [PulseAudio](https://www.freedesktop.org/wiki/Software/PulseAudio/)。

## 授权与声明

本项目为非官方社区项目，与暴雪娱乐或网易无隶属关系，也未获得其认可。《魔兽世界》、战网及相关美术素材的权利归相应权利人所有。仓库及安装包不包含游戏本体文件。

ForeverGo 采用 [GPL-3.0 许可证](LICENSE)。随附运行组件遵循各自的许可证，详见[第三方声明](THIRD_PARTY_NOTICES)。

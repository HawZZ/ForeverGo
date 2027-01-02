<div align="center">

<img src=".github/readme/crest.svg" alt="Forever Go (CN) 徽标" width="112">

# Forever Go (CN)

**[最新正式版](https://github.com/HawZZ/ForeverGo/releases/latest)** · [更新说明](.github/release-notes.md) · [原作者仓库](https://github.com/racha/ForeverGo)

</div>

这是 [HouseLegend（racha）](https://github.com/racha) 及上游贡献者开发的 ForeverGo 的个人分支，面向国服用户，增加了鸿蒙安卓兼容环境中的 Maleoon GPU 启动适配。其他地区请查看[上游版本](https://github.com/racha/ForeverGo/releases)。

> [!WARNING]
> **国服有封号风险。** 本项目未经网易批准，使用可能导致账号被封禁、已购游戏时间损失。请自行决定是否使用。遇到账号安全、反作弊警告或设备异常发热时，请停止。

## 安装与启动

1. 在最新正式版页面下载国服 APK。可用同名 `.sha256` 文件核对下载结果。正式版签名证书 SHA-256 为 `e20ed200f6733013039addbabe2bf50a24f3a44a23d4cbf12bfee506a0fa7943`。
2. 已装本仓库旧版的用户先从游戏菜单正常退出，再覆盖安装。在鸿蒙上可从文件管理用卓易通打开 APK。若要求卸载、提示签名不同或安全拦截，请停止安装。卸载或清除数据可能删除应用存储中的游戏文件。
3. 首次使用请阅读账号风险提示。选择国服、应用存储和「战网」网页登录。游戏会继续下载数据，请预留空间。
4. 在画面设置保留手机自带驱动和「自动」封装，点击「开始游戏」。请自行在手机上完成登录和账号、服务器选择。不要公开密码、验证码、登录截图或原始日志。

## 鸿蒙与 Maleoon GPU

启动器先识别 GPU 和宿主环境。部分安卓兼容环境不公开宿主系统名，此时以华为厂商或品牌、Android 16 或更新版本和 Maleoon 渲染器共同判断。配置不依赖手机型号。

| 条件 | 自动配置 |
| --- | --- |
| Wine 启动时共享地址已被占用 | 有限次重试。若上次保存中断，仅在 Wine 已退出并核实文件后，把遗留的临时文件移入应用私有备份目录。 |
| 系统驱动实测 Vulkan 1.2 | 仅对 DXVK 启用 Vulkan 兼容转换，使用同步显示和封装层纹理转换。缺少流输出能力时部分效果可能受限。 |
| 系统驱动实测 Vulkan 1.3 或更高的 1.x 版本 | 直接使用驱动能力，配合原有 DXVK 2.6.2 和封装层纹理转换。 |
| 无法确认驱动版本 | 保留原有图形选择，不开启 Vulkan 1.2 转换。 |

手动指定封装仍然生效。保留上游的 GPU 和驱动提示。自动匹配不代表已经验证所有设备或长时间游玩表现。

## 从源码构建

按[上游构建说明](https://github.com/racha/ForeverGo/tree/f3376adf66faec8aa81a14bcfffd8a4af1b43b82#building-from-source)准备 Android 工具链和签名。在仓库根目录执行以下命令，辅助程序需要 LLVM MinGW 20261104 的 ARM64 编译器。

```sh
bash tools/fetch_components.sh
python3 tools/trim_proton_i386.py app/src/main/assets/bundled_components/proton-11.0-3-arm64ec.wcp
sh tools/wow-session-bridge/build.sh aarch64-w64-mingw32-clang app/src/main/assets/wow-session-bridge.exe
sh tools/wow-screen-size/build.sh aarch64-w64-mingw32-clang app/src/main/assets/wow-screen-size.exe
./gradlew -Pedition=china testModernDebugUnitTest :app:assembleModernRelease
```

国服专用组件随源码位于 [app/src/china/assets](app/src/china/assets)，仅打入国服 APK。三项组件的摘要由[单元测试](app/src/test/java/app/gamenative/wow/MaleoonTest.kt)核对。运行组件来源和构建方法见[第三方声明](THIRD_PARTY_NOTICES)。自签名构建请在独立环境测试。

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

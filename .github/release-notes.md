## Forever Go (CN) 1.0.0-cn

国服启动器，版本码 26819。同步原作者的国服登录助手及运行组件，保留本仓库原有签名和安装标识。已安装本仓库旧版的用户请先正常退出游戏，再用同签名 APK 覆盖安装。遇到签名冲突或卸载提示时请停止，避免丢失应用存储中的游戏数据。

### 鸿蒙和 Maleoon GPU

- 在符合条件的华为安卓兼容环境中，系统驱动与自动封装会按实测 Vulkan 能力选择图形组件，无需按手机型号选择配置。
- 修复部分设备从「开始游戏」进入战网前，Wine 共享地址被占用导致的启动失败。该修复仅处理这一种冲突。
- Vulkan 1.2 路径仅向 DXVK 提供所需的兼容转换，使用同步显示。缺少流输出能力的设备仍可能有部分画面效果异常。

### 已实测机型

以下两台手机使用同一份国服正式版 APK（`1.0.0-cn`，版本码 26819），均已到达**角色选择或创建界面**。

| 华为机型 | 型号 | 实测 GPU | 启动时的提示 |
| --- | --- | --- | --- |
| Pura 70 北斗卫星消息版 | `ADY-AL10` | Maleoon 910 | 图形驱动过旧 |
| Mate 80 标准版 | `VYG-AL00` | Maleoon 920 | 未验证的 GPU |

两机均使用 HarmonyOS 7.0.0.130 和卓易通 1.0.11.2（应用内显示 Android 16）。本次覆盖升级沿用了已有游戏数据和战网网页登录环境，遇到表中提示后选择了「仍然尝试」。未验证全新安装、进入世界后的长时间游玩、帧率或发热。

系统声明的 Vulkan 版本可能低于驱动实际支持的版本。例如，实测的 Pura 70 北斗卫星消息版在安卓环境中显示 Vulkan 1.1，直接查询系统驱动得到 1.2.309。

### 预期机型范围（理论适配，未实测）

以下国行机型可作为参考，同系列不同版本的芯片和驱动可能不同。要使用这套图形配置，鸿蒙安卓兼容环境需能运行 ARM64 APK，启动器需识别到鸿蒙环境和 **Maleoon** 具体型号，系统驱动需实际支持 **Vulkan 1.2 或更高版本**。满足条件也不保证能进入游戏。

- **Mate**　Mate 60、Mate 70 系列，Mate 80 Pro、Mate 80 Pro Max、Mate 80 RS 非凡大师，以及 Mate 90 系列。
- **Pura**　Pura 70 标准版、Pura 70 Pro、Pura 70 Pro+、Pura 70 Ultra，以及 Pura 80、Pura 90 系列。
- **折叠屏**　Mate X5、Mate X6、Mate X7、Mate X8，Mate XT、Mate XTs、Mate XT2，Pura X、Pura X Max、Pocket 2。
- **nova**　nova 12 Ultra、nova 14 Pro、nova 14 Ultra，以及 nova 15、nova 16 系列。
- **平板**　MatePad Pro 12.2 英寸（2025 款）、MatePad Pro 13.2 英寸（2025 款）。

**如何确认已启用适配**　选择「手机自带驱动」和「自动」封装层，打开「设置 → 解决问题 → 设备报告」。若 `Wrapper and driver` 一行包含 `wrapper-gamenative-maleoon`，说明启动器已选用这套图形配置。报告中显示 `Mali` 的设备不走这套配置。

[华为机型与型号对照](https://consumer.huawei.com/cn/support/content/zh-cn16102077/) · [HarmonyOS 7 升级机型](https://consumer.huawei.com/cn/support/harmonyos/models-7/) · [芯片与 GPU 资料（第三方）](https://jia.je/kb/hardware/huawei.html)

### 安装与校验

下载 `Mainland-China-ForeverGo-v1.0.0-cn+26819.apk` 即可，旁边的 `.sha256` 文件供校验。使用「战网」网页登录，登录、账号及服务器选择请在自己的手机上完成。

**账号风险**　本项目未经网易或暴雪认可，使用可能导致封号或已购游戏时间损失。请在了解风险后自行决定是否使用。出现账号安全提示或设备异常发热时请停止。

感谢 [HouseLegend 和上游贡献者](https://github.com/racha/ForeverGo)。本仓库为个人分支，兼容性结果只代表对应设备与验证场景。

APK SHA-256 `01d8b6b6076b3e93becbf21b44e86a8e0d3da19058f82f07ebf183a0ac946238`

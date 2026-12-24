# MacPulse

原生 macOS 菜单栏（控制栏）工作状态监视器，纯 Swift / AppKit + SwiftUI 实现，无第三方依赖、无守护进程、无需 sudo。

![界面预览](docs/screenshots/preview-light.png)

## 功能

- **菜单栏常驻**：状态栏以可视化指示器实时显示 CPU 与内存，点击指示器弹出仪表盘，右键弹出快捷菜单。
  - **CPU · 心跳波形**：心电波形（ECG）持续滚动，CPU 使用率越高心跳越频繁（约 42→140 次/分）、振幅越大，颜色随负载由绿→黄→橙→红；悬停显示精确百分比。
  - **内存 · 水槽**：与面板一致的小水槽（圆角水体、随机波面、无框线），水位高度表示内存已用比例，颜色随内存压力（正常 / 偏高 / 紧张）变为蓝 / 橙 / 红；悬停显示精确百分比与压力状态。
  - **风扇 · 旋转扇叶**：扇叶持续旋转，转速随 `当前转速 / 5000` 加快，颜色随转速由绿→橙→红；被动散热（无风扇）或读取失败时呈灰色静止状态。

- **极简 HUD 面板**（点击菜单栏指示器弹出）：
  - **顶部三大指标（动态可视化，与菜单栏同一套视觉语言）**：CPU 心电波形（心率随占用变快、振幅随负载变大）、内存水槽（蓝色水位高度表示已用比例，水面按随机波形起伏，压力异常时变色）、旋转扇叶（转速随 RPM 比例加快，颜色随转速变化）；每项同时显示百分比 / 容量 / RPM 与简短说明。
  - **CPU 核心热力条**：所有核心压缩成一行竖条，按使用率由绿→橙→红着色，分隔对应不同核心簇（超性能核 / 性能核）；悬停单条可看核心编号与百分比。
  - **内存分段条**：一条分段进度条 + 一行图例（App / 联动 / 压缩 / 缓存），悬停查看交换空间与系统空闲百分比。
  - **应用 Top 5**：合并为一张卡片，右上角可切换 `CPU` / `内存` 两种排行，按应用聚合，每行显示应用图标、名称、数值与占比条。
  - **底栏仅图标**：刷新间隔、立即刷新（⌘R）、退出（⌘Q），悬停提示说明；CPU 负载、进程数、风扇目标转速等细节移入悬停提示。
- **原生风格面板**：系统毛玻璃背景 + 细分隔线分区，无卡片、无彩色渐变；系统字体与等宽数字，单一强调色（高负载时才转系统警示色），整体随系统亮/暗外观自动适配。
- **刷新间隔可选**：1 / 2 / 3 / 5 秒（默认 2 秒）。
- **开机自动启动**：在右键菜单或面板底栏的时钟菜单中切换「开机自动启动」（基于 `SMAppService.mainApp` 登录项，不需要辅助程序或管理员权限）。
- **风扇量程 0–5000 RPM**：被动散热机型（如 MacBook Air）无风扇，显示 0 RPM / 被动散热。

菜单栏指示器（亮 / 暗外观）：

![菜单栏指示器](docs/screenshots/statusbar-light.png)
![菜单栏指示器](docs/screenshots/statusbar-dark.png)

## 运行

已打包好的应用位于 `dist/MacPulse.app`：

```bash
open dist/MacPulse.app
```

也可以把 `dist/MacPulse.app` 拖入「应用程序」文件夹。首次启动后，菜单栏右侧会出现「心跳波形 + 小水槽 + 旋转扇叶」指示器。

- 左键点击指示器：每次点击稳定切换 打开 / 关闭 状态面板（不使用 transient，避免点击被先拦截导致需要点第二次）
- 点击面板外任意位置或按 Esc：自动收起面板
- 右键点击指示器：打开快捷菜单（打开面板、立即刷新、刷新间隔、退出）
- 鼠标悬停在指示器上：提示框显示 CPU、内存、风扇的精确数值
- 面板底部：切换刷新间隔、立即刷新、退出

## 数据来源与口径

| 指标 | 来源 | 说明 |
| --- | --- | --- |
| 每个核心占用 | `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` | 两次采样间 user + system + nice tick 占比；核心按 `hw.perflevel*` 的 `Super / Performance / Efficiency` 分簇命名 |
| 进程 CPU | `proc_pid_rusage(RUSAGE_INFO_V6)` | 两次采样间 `ri_user_time + ri_system_time` 增量 ÷ 墙钟时间；100% = 1 个核心；同属一个 `.app` 的进程合并 |
| 内存构成 | `host_statistics64(HOST_VM_INFO64)` + `vm.swapusage` | 已用 = App 内存 + 联动内存 + 压缩内存；已用百分比 = 已用 ÷ 物理内存总量 |
| 内存压力 | `kern.memorystatus_vm_pressure_level`、`kern.memorystatus_level` | 压力等级：正常 / 偏高 / 紧张；空闲百分比取系统口径 |
| 进程内存 | `proc_pid_rusage` 的 `ri_phys_footprint` | 与「活动监视器」的「内存」列口径一致 |
| 风扇 | AppleSMC（只读） | `FNum` 风扇数；`F{i}Ac/Mn/Mx/Tg` 实际/最低/最高/目标转速；`F{i}md`/`F{i}Md` 模式。免特权只读，不写入任何键 |

其他细节：

- 监视器自身进程被排除在 Top5 列表之外，避免采样开销进入排行榜。
- 风扇量程固定为 0–5000 RPM，转速占比按 `当前转速 / 5000` 计算；单风扇、双风扇与被动散热（无风扇）机型均有对应布局。
- 被动散热机型（`FNum = 0`）按 0 RPM 展示并标注「被动散热」；仅当 SMC 不可用时显示「不可用」降级状态。

## 项目结构

```
MacPulse/
├── project.yml                     # XcodeGen 工程规格
├── MacPulse.xcodeproj/             # 已生成的 Xcode 工程
├── build.sh                        # 一键构建并输出 dist/MacPulse.app
├── Scripts/generate_icon.swift     # 生成应用图标资源
├── Sources/
│   ├── main.swift                  # 入口与命令行自检模式
│   ├── App/                        # AppDelegate、菜单栏状态项与弹出面板
│   ├── Models/                     # 快照数据模型与格式化
│   ├── Services/                   # SMC、CPU、内存、进程、系统信息采集
│   ├── Monitor/                    # 采集引擎与 ObservableObject 状态存储
│   ├── UI/                         # SwiftUI 仪表盘、卡片、图表组件
│   ├── Diagnostics/                # 自检输出与界面截图渲染
│   └── Resources/                  # Info.plist、Assets.xcassets
├── docs/screenshots/               # 亮/暗预览与实时界面截图
└── dist/MacPulse.app               # 构建产物
```

## 构建

需要 Xcode 与 `xcodegen`（`brew install xcodegen`）：

```bash
./build.sh
```

脚本会重新生成工程、以 Release 配置编译、ad-hoc 签名并输出 `dist/MacPulse.app`。

## 命令行自检

```bash
dist/MacPulse.app/Contents/MacOS/MacPulse --dump            # 采样 2 秒后打印 CPU 簇/核心、内存、风扇、Top5 详情
dist/MacPulse.app/Contents/MacOS/MacPulse --render DIR      # 用示例数据渲染亮/暗界面预览图
dist/MacPulse.app/Contents/MacOS/MacPulse --render-live DIR # 用实时采集数据渲染界面图
dist/MacPulse.app/Contents/MacOS/MacPulse --render-statusbar DIR # 渲染菜单栏心跳/水槽/扇叶指示器预览图
```

## 说明

- 部署目标 macOS 14.0 及以上，已在 macOS 27.3（Apple M5 Pro，18 核，64 GB，单风扇）上实测。
- 应用为菜单栏附属程序（`LSUIElement = true`），不占用 Dock。
- AppleSMC 为私有接口，仅用于只读展示；macOS 大版本升级后若键名变化，卡片会自动降级显示。

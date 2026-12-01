# 架构

## 一句话

APK 是一台**渲染机器**，资源包是它的**全部内容**。两者通过一份带指纹的清单解耦，因此换美术、加关卡、更新剧情都不需要用户重装应用。

```
┌──────────────── APK（约 20 MB） ────────────────┐
│  Flutter UI（Material 3）                       │
│  ├─ 2D 骨骼渲染器  CustomPainter                │
│  ├─ 跑酷引擎      自写物理 + 世界渲染            │
│  ├─ 电子书阅读器  TextPainter 二分分页           │
│  └─ 资源管线      下载 / 校验 / 差分 / 回滚       │
│ 原生层 MethodChannel：音频、分享、选文件、开浏览器 │
└───────────────────────┬─────────────────────────┘
                        │ manifest.json
                        ▼
┌─────────────── 资源包（约 14.4 MB） ─────────────┐
│ parts / skeleton / story / diary / levels        │
│ images / audio                                   │
└──────────────────────────────────────────────────┘
```

## 分层

### core —— 不谈业务的基础设施

| 文件 | 职责 |
| --- | --- |
| `native_bridge.dart` | 唯一的方法通道封装，所有调用都 try-catch，原生缺失时降级而不是崩溃 |
| `app_paths.dart` | 目录规范，全部落在 `getFilesDir()`；不含 cacheDir |
| `app_settings.dart` | 音量、服务器地址、阅读偏好，JSON 落盘 |
| `crash_reporter.dart` | 挂 `FlutterError.onError` + `PlatformDispatcher.onError`，512 KB 截断 |
| `app_theme.dart` | `ColorScheme.fromSeed(0xFFB4553F)` + `ThemeExtension<OcPalette>` |
| `ui.dart` | 背景、卡片、按钮、弹层、空态、Toast 等通用件 |
| `audio_controller.dart` | BGM 单轨切换 + 音量下发；下载日志读写 |
| `hash_utils.dart` | 流式 SHA-256，文件不整体读入内存 |

### data —— 资源与存档

| 文件 | 职责 |
| --- | --- |
| `models.dart` | 宽松 JSON 读取器 `J`，字段缺失一律给默认值，绝不因为少一个键崩 |
| `pack.dart` | 把解包目录投影成内存对象；章节索引支持「指针」与「内联」两种写法 |
| `repository.dart` | 安装、校验、回滚、指纹计算，是资源状态的唯一真相源 |
| `downloader.dart` | 多线路队列 + 断点续传 + 失败换线 |
| `update_service.dart` | 清单拉取与判定；`DeltaUpdater` 做按文件差分 |
| `skins_store.dart` | 皮肤柜增删改查、默认标记、收藏 |
| `parkour_store.dart` | 通关记录、最佳成绩、解锁进度、排行榜 |
| `reader_store.dart` | 阅读进度、书签、阅读备份开关 |
| `oc_model.dart` | `.ocm` 编解码与九步校验 |

### render —— 2D 骨骼

不是贴图位移，是真的骨骼层级变换：

```dart
canvas.save();
canvas.translate(hips.x, hips.y);
canvas.rotate(pose.hipsAngle);
// 画腿（此时坐标系已在髋部）
canvas.save();
canvas.translate(thighX, 0);
canvas.rotate(pose.kneeAngle);
// 画小腿
canvas.restore();
canvas.restore();
```

- 设计坐标系 360×600，`OcRig` 里是死数字，渲染时整体缩放；
- 14 根骨骼：髋 → 胸 → 颈 → 头，肩 → 肘 → 腕，髋 → 膝 → 踝；
- 待机动画由 Ticker 驱动：呼吸（胸腔纵向缩放 + 头部轻微上下）、摆动（整体 0.3° 左右）、眨眼（随机间隔）；
- 每个部件是**程序化绘制**：贝塞尔路径、锥形肢体 `_taper()`、发梢分束、虹膜渐变、高光与卧蚕、腮红径向渐变；
- 骨骼缺失或部件参数异常时走 `_drawSimple()` 降级，画一个可辨认的剪影，绝不抛异常。

面部与发型拆成 `oc_face_painter.dart` / `oc_hair_painter.dart`，作为 `part of` 主画笔，共享同一套坐标与调色。

### features —— 十个页面

页面之间不互相 import，只通过 `Navigator` 与 store 通信。资源缺失、下载失败、断网三种兜底都是独立页面，不靠 `showDialog` 堆。

## 数据流

```
启动
 └ NativeBridge.init() → AppPaths.ensure() → AppSettings.load()
   → SkinsStore.load() → Repository.boot() → ParkourStore / ReaderStore
   → AudioController.setBgm('main')
       └ 有资源包 → 主界面
       └ 无资源包 → 资源缺失引导
```

下载一条资源包：

```
ResourceMissingPage
 └ UpdateService.check()  → manifest
   └ DownloadSession.start(channels + mirrors)
       ├ 线路 1：Range 续传 → sha256 校验 → 失败换线路 2
       └ 全部完成 → Repository.installZip(zip)
           ├ 体积 / ZIP 魔数 / 解压
           ├ 六个必要索引
           ├ 全量指纹
           ├ 版本目录落盘
           └ 记录 previous，供回滚
```

## 为什么不用 sqflite / shared_preferences / hive

需求里明确「数据永久存储，不是缓存」。这三者默认都往应用目录写，但：

- `shared_preferences` 在 Android 上落在 `shared_prefs`，随备份恢复会有诡异行为；
- `sqflite` 引入原生依赖，minSdk 21 上要多打一个 so；
- `hive` 是第三方包，多一层不可控。

结果就是：**全部用 `dart:io` 直接读写 JSON 文件**，位置固定在 `files/state/`。好处是零依赖、可人工检查、可直接导出；代价是写入要自己保证原子性（先写 `.tmp` 再 rename）。

## 原生层只做四件事

`MainActivity.kt` 暴露 14 个方法，全部与网络无关：

| 方法 | 用途 |
| --- | --- |
| `dirs` | 返回 `filesDir` 等路径 |
| `playBgm / stopBgm / pauseBgm / resumeBgm` | MediaPlayer 单轨 BGM |
| `setBgmVolume / setSfxVolume / playSfx` | SoundPool 音效 |
| `shareFile / shareBytes` | FileProvider + `ACTION_SEND` |
| `pickFile` | `ACTION_GET_CONTENT` 选 ZIP |
| `openUrl` | `ACTION_VIEW` 唤起浏览器 |
| `toast / exitApp` | 轻提示、退出 |

**没有一行网络代码，没有任何凭证。** 网盘链接、资源地址全部来自运行时拉取的 `manifest.json`，APK 里搜不到一个 `pan.quark.cn` 或 `Cookie`。

## 三处最容易出错的地方

1. **指纹算法**：`pack.json` 自身不能参与自己的指纹，否则自指永远对不上。客户端在 `computeDigest` 里显式排除，打包脚本同样排除。
2. **差分后的 pack.json**：差分只替换变化的文件，旧 `pack.json` 会留在临时目录里，导致装完版本号退回。`DeltaUpdater` 在 rename 前必须重写它。
3. **章节索引的两种写法**：`index/story.json` 里的项可能只是 `{id,file}` 指针，正文在 `story/chXX.json`。加载器要按 `file` 再取一次，否则读出来的是没有正文的空章节。

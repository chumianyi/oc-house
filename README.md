# OC屋

> 把想象出来的孩子放进房间里。

一个**壳 + 云资源包**结构的 Android 应用。APK 本体只负责渲染与交互，全部美术、骨骼、部件、关卡、剧情、日记、音频都托管在云端资源包里，随包更新，不必重新装应用。

- 平台：Android 5.0（API 21）及以上
- 技术栈：Dart / Flutter 3.24 · Material 3 全局
- 体积：APK ≈ 20 MB，资源包 ≈ 14.4 MB
- 许可：GPL-3.0

---

## 从哪里拿 APK

**下载页（推荐给普通用户）**：<https://afb104c58108781fe.app.workbuddy.host/?sharecode=2KCPW2INWB>

页面与安装包同源托管，点一下直接下载，附带二维码、SHA-256 与安装说明。国内直连速度实测 30 MB/s 上下。

**GitHub**：`Releases → 最新版本 → Assets → OC-House-<版本号>.apk`。部分网络环境下 `objects.githubusercontent.com` 会被拦截（返回 502），此时请用上面的下载页。

APK **全部由 GitHub Actions 在云端编译**（`.github/workflows/build.yml`），本地不做任何打包。每次推送 `main` 或打 `v*` 标签都会自动产出新的 APK，并附上 zipalign 与 apksigner 的校验结果。

安装步骤见 [docs/INSTALL.md](docs/INSTALL.md)。

---

## 第一次打开会发生什么

1. 启动页初始化本地存储、读取已安装资源包、准备音频。
2. 如果本地没有资源包，进入**资源缺失引导页**：先探测网络。
   - 断网 → 「你的OC世界网络已经断开......」，只能重试或自己导入。
   - 在线 → 显示资源包大小，提供「在线下载资源包」「自己导入（选择 ZIP）」两条路，下方列出全部下载线路。
3. 下载走多线路队列，任一线路失败自动换下一条，全程有进度、速度、已下载量。
4. 下载完成后做**全量 SHA-256 指纹校验**，通过才解包落盘；失败则跳到资源管理页并提示「嗯，可能下载失败了，您可以试试下方的下载线路。」

资源包落在 `getFilesDir()`（应用私有永久目录），不是缓存目录，清缓存不会丢，卸载才会删。

---

## 十个页面

| 页面 | 作用 |
| --- | --- |
| 启动页 | 初始化链 + 失败重试 |
| 主界面 | 默认 OC 展示、四个入口、继续阅读 |
| OC 定制 | 10 维度 400 部件、搜索、收藏、随机、撤销重做、导出 |
| 皮肤柜 | 缩略图/时间/部件数/默认标记，长按设默认 |
| 跑酷入口 | 10 关梯度、难度点阵、排行榜、皮肤选择 |
| 跑酷游戏 | 强制横屏、摇杆 + 跳跃、门即通关 |
| 主线剧情 | 6 卷、章节导航、电子书分页、每卷一张背景 |
| OC 日记 | 随资源包更新的日记，阅读进度独立保存 |
| 设置 | 音量、服务器、校验、日志、备份、更新说明 |
| 资源管理 / 缺失引导 | 版本、线路、回滚、校验、自己导入 |

---

## 目录结构

```
lib/
  core/       本地存储路径、设置、崩溃上报、原生桥、主题、通用组件
  data/       资源包加载与校验、下载器、差分更新、皮肤/跑酷/阅读存档、.ocm 编解码
  render/     2D 骨骼渲染器（CustomPainter 层级变换）、面部/发型画笔、PNG 导出
  features/   十个页面
android/      MethodChannel 原生层（音频、分享、选文件、开浏览器），零网络零凭证
tools/        资源打包、校验、发布脚本（唯一存放凭证的地方）
docs/         格式规范与操作手册
```

详细架构见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

---

## 资源包与更新

资源包是一个 ZIP，根目录是 `pack.json` + 若干目录：

```
pack.json            版本、格式版本、全量指纹、文件表
index/parts.json     400 个换装部件
index/skeleton.json  14 根骨骼 + 绑定 + 动画
index/story.json     6 卷索引
index/diary.json     日记索引
index/levels.json    10 关索引
index/audio.json     BGM / SFX 索引
story/ diary/ levels/ images/ audio/
```

规范见 [docs/PACK_FORMAT.md](docs/PACK_FORMAT.md)，更新清单见 [docs/MANIFEST.md](docs/MANIFEST.md)。

更新有三种粒度，都在应用内完成：

- **差分更新**：按文件 SHA-256 比对，只下载变化的文件，校验全量指纹后整体替换。
- **完整包更新**：下载 ZIP，多线程分段 + 断点续传（`Range`），校验 ZIP 的 SHA-256。
- **自己导入**：从文件管理器选一个 ZIP，走同一套校验流程。

任意一步校验不过都不会污染已安装版本，可以随时在资源管理里**回滚到上一版本**。

### 资源包与清单地址

| 用途 | 地址 |
| --- | --- |
| 资源包 ZIP（14.4 MB） | <https://afb104c58108781fe.app.workbuddy.host/oc_house_pack_v1.0.0.zip?sharecode=2KCPW2INWB> |
| 更新清单 manifest | <https://afb104c58108781fe.app.workbuddy.host/manifest.json?sharecode=2KCPW2INWB> |
| 清单主地址（GitHub Pages） | <https://chumianyi.github.io/oc-house-res/manifest.json> |
| 散文件 rawBase（差分用） | `https://chumianyi.github.io/oc-house-res/pack/` |
| 资源仓库 | <https://github.com/chumianyi/oc-house-res> |

应用默认读 GitHub Pages 的清单；该域名在部分网络下会超时，代码里内置了镜像清单作为第二条，主地址连不上会自动换过去。差分更新需要在 rawBase 上逐文件取，若取不到会**自动退回整包下载**，不会卡住。

---

## 自己构建

不需要本地 Android SDK。Fork 之后推一次代码，Actions 会替你编译。

```bash
git clone https://github.com/<you>/oc-house.git
cd oc-house
# 改点东西，然后
git commit -am "tweak"
git push
```

签名用仓库内置的公共自签名密钥（`android/keystore/oc-house.jks`），目的是让不同版本的 APK 能互相覆盖安装。若要用自己的密钥，在仓库 Settings → Secrets 里配置：

| Secret | 说明 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | keystore 文件的 base64 |
| `ANDROID_STORE_PASSWORD` | store 口令 |
| `ANDROID_KEY_PASSWORD` | key 口令 |
| `ANDROID_KEY_ALIAS` | 别名 |

配了就会自动覆盖仓库内的公共密钥。

---

## 发布资源包

```bash
python3 tools/pack.py        # 封装 pack 目录 → dist/oc_house_pack_v1.0.0.zip
python3 tools/verify_pack.py # 模拟客户端安装，闭环校验
python3 tools/publish.py     # 推 Pages、传网盘、回填 manifest、自检链接
```

`publish.py` 是本项目**唯一**存放凭证的地方，凭证从环境变量读，不落盘、不打印。APK 里不存在任何 Token / Cookie / 网盘直链，网盘地址全部由 `manifest.json` 下发，点击只调用系统浏览器打开。

详见 [docs/PUBLISH.md](docs/PUBLISH.md)。

---

## 许可

GPL-3.0，见 [LICENSE](LICENSE)。

剧情文本、角色设定、背景图与音频为项目原创内容，随代码一并以 GPL-3.0 发布。

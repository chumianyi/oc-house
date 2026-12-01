# 更新清单 manifest.json

客户端启动时只认一个地址（可在设置里改）：

```
https://chumianyi.github.io/oc-house-res/manifest.json
```

它同时承担三件事：**告诉客户端有没有新版**、**告诉客户端去哪下**、**告诉客户端每个文件的指纹**（差分更新靠这个）。

## 完整示例

```json
{
  "latest": {
    "packVersion": "1.0.0",
    "formatVersion": 1,
    "minFormatVersion": 1,
    "minAppVersion": "1.0.0",
    "fileName": "oc_house_pack_v1.0.0.zip",
    "size": 15100000,
    "sha256": "4cd431c0…",
    "notes": "首版：6 卷剧情、400 部件、10 关跑酷",
    "releaseDate": "2026-12-01",
    "force": false,
    "optional": true,
    "url": "https://chumianyi.github.io/oc-house-res/pack/oc_house_pack_v1.0.0.zip",
    "rawBase": "https://chumianyi.github.io/oc-house-res/pack/v1.0.0",
    "files": [
      { "path": "index/parts.json", "size": 78475, "sha256": "…" }
    ],
    "channels": [
      { "id": "pages", "name": "GitHub Pages 直连", "url": "https://…/pack_v1.0.0.zip",
        "available": true, "kind": "direct", "note": "官方线路，最稳" }
    ],
    "mirrors": [
      { "id": "quark", "name": "夸克网盘", "url": "https://pan.quark.cn/s/…",
        "available": true, "kind": "pan", "note": "浏览器打开后另存" },
      { "id": "xunlei", "name": "迅雷云盘", "url": "https://pan.xunlei.com/",
        "available": false, "kind": "pan", "note": "本下载通道没有开放哦～" }
    ]
  }
}
```

顶层可以直接是对象，也可以包一层 `latest`，两种都认。

## 字段

| 字段 | 必填 | 说明 |
| --- | --- | --- |
| `packVersion` | 是 | 三段式版本号。比本地大才提示更新；为空或 `0.0.0` 会被判为清单错误 |
| `formatVersion` | 是 | 资源包结构版本，客户端支持 1–2 |
| `minFormatVersion` | 否 | 低于此值的老包强制全量更新 |
| `minAppVersion` | 否 | 低于此版本的应用无法使用该资源包，提示升级 APK |
| `fileName` | 是 | ZIP 文件名，下载时落盘用 |
| `size` | 是 | ZIP 字节数，用于显示与进度计算 |
| `sha256` | 是 | ZIP 的 SHA-256。下载完必校验，不通过就删文件重来 |
| `notes` | 否 | 更新说明，展示在更新弹窗与「更新说明」页 |
| `releaseDate` | 否 | 发布日 |
| `force` | 否 | `true` 时弹窗不可关闭，必须更新 |
| `optional` | 否 | `false` 表示可跳过 |
| `url` | 是 | ZIP 直链，完整包下载用 |
| `rawBase` | 差分必需 | 按文件下载的基址，客户端拼成 `rawBase + "/" + 相对路径` |
| `files` | 差分必需 | 全量文件表，缺了就只能走完整包 |
| `channels` | 是 | 直连线路列表（`kind: direct`） |
| `mirrors` | 否 | 网盘线路列表（`kind: pan`），点击只用系统浏览器打开 |

## 三条线路的取舍

客户端下载器是**多线路队列**：按 `channels` → `mirrors` 顺序排队，一条失败自动换下一条，界面会显示「排队中 / 使用中 / 已完成」。

- `channels` 里的地址必须是**能直接 GET 到字节流的 URL**，通常就是 Pages 上的 ZIP。这类线路支持断点续传（`Range`）和差分。
- `mirrors` 里的网盘地址**只用于唤起浏览器**，客户端不会去解析网盘页面。所以网盘地址填分享页即可。
- 想临时下线某条线路，把 `available` 改成 `false`，客户端会显示「本下载通道没有开放哦～」，点击不跳转。

> `available` 的判定是 `available == true && url 非空`。所以一个「保留展示但不可用」的线路，必须留一个非空 `url`（哪怕只是官网首页），否则它会被整条过滤掉，用户就看不到那句提示了。

## 差分更新怎么走

1. 拉清单，比对 `packVersion`。
2. 若本地有旧包且 `rawBase`、`files` 都齐全 → 进入差分模式：
   - 逐条比对本地 `files` 与远端 `files` 的 `sha256` / `size`，挑出变化的文件。
   - 把旧版本目录整体复制到 `.delta_<时间戳>/`。
   - 只下载变化的文件，替换进临时目录，每个文件单独校验 SHA-256。
   - 重写临时目录里的 `pack.json`（换成新版本清单，否则版本号会退回旧版）。
   - 对整个目录重算全量指纹，与清单 `files` 推出的期望值比对。
   - 通过 → 整体 rename 成 `packs/<新版本>/`；失败 → 删掉临时目录，旧版本原封不动。
3. 若差分不可用或失败 → 退回完整包下载，走 `url` / `channels`，带断点续传。
4. 完整包校验 ZIP 的 `sha256` → 解包 → 逐文件校验 → 全量指纹校验 → 落盘。

## 回滚

每次安装新版本，旧版本会被记成 `previous`。资源管理页有「回到上一个版本」的卡片，点一下就把 `current` 指回旧目录，无需重新下载。这也是差分更新出问题时的兜底。

## 生成

`tools/publish.py` 负责生成：

```bash
export GITHUB_PUBLISH_TOKEN=…      # 只需 repo 权限
python3 tools/publish.py --pages-only
```

它会读 `dist/pack_report.json`，把 ZIP 与解包后的按文件目录一起推到 `oc-house-res` 仓库的 `gh-pages` 分支：

```
manifest.json
pack/oc_house_pack_v1.0.0.zip
pack/v1.0.0/index/parts.json      ← rawBase 指向这里
pack/v1.0.0/story/ch01.json
pack/v1.0.0/…
```

推完会回访每个 URL 做一次 HEAD 检查，任何一个 404 都不会写出 manifest —— 避免「清单说有、服务器上没有」的假更新。

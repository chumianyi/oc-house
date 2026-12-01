# 资源包格式（formatVersion 1）

资源包是一个普通 ZIP，**根目录直接放文件**，不要再套一层文件夹。

```
pack.json
index/parts.json
index/skeleton.json
index/story.json
index/diary.json
index/levels.json
index/audio.json
story/ch01.json … ch06.json
diary/d01.json … d12.json
levels/lv01.json … lv10.json
images/bg_ch01.jpg … bg_ch06.jpg, bg_parkour_1.jpg …
audio/bgm_main.mp3, sfx_tap.mp3 …
```

## pack.json

```json
{
  "name": "OC屋 资源包",
  "packVersion": "1.0.0",
  "formatVersion": 1,
  "createdAt": "2026-12-01T10:00:00+08:00",
  "payload": {
    "digest": "<全量指纹>",
    "fileCount": 54,
    "bytes": 16087000
  },
  "files": [
    { "path": "index/parts.json", "size": 78475, "sha256": "…" }
  ]
}
```

- `packVersion`：三段式版本号，决定本地解包目录名 `packs/1.0.0/`。
- `formatVersion`：结构版本。客户端支持 `1 ~ 2`，超出范围会拒绝安装并提示不兼容。
- `files`：**除 pack.json 之外**所有文件的清单，用于完整性校验与差分比对。
- `payload.digest`：全量指纹，算法见下。

### 全量指纹算法

必须与客户端 `ResourceRepository.computeDigest` 逐字节一致：

1. 取所有文件的相对路径（**排除 pack.json 自身**，否则自指永远对不上）。
2. 按路径字典序升序排列。
3. 对每个文件拼一行：`路径 + "\0" + 字节数 + "\0" + sha256 + "\n"`。
4. 把整串按 UTF-8 编码，取 SHA-256，小写十六进制。

Dart 端：

```dart
static String computeDigest(Map<String, PackFile> files) {
  final paths = files.keys.where((k) => k != 'pack.json').toList()..sort();
  final buffer = StringBuffer();
  for (final p in paths) {
    final f = files[p]!;
    buffer.writeln('${f.path}\u0000${f.size}\u0000${f.sha256}');
  }
  return HashUtils.ofString(buffer.toString());
}
```

Python 端（`tools/pack.py`）：

```python
lines = []
for path in sorted(files):
    if path == 'pack.json':
        continue
    lines.append('%s\u0000%d\u0000%s\n' % (path, files[path]['size'], files[path]['sha256']))
digest = hashlib.sha256(''.join(lines).encode('utf-8')).hexdigest()
```

## 索引文件

### index/parts.json

```json
{ "parts": [
  { "id": "hair_0031", "cat": "hair", "name": "低马尾",
    "base": "#3E2E2A", "light": "#5A443D", "shade": "#2A1F1C",
    "p": { "len": 0.62, "bang": 0.4 }, "flag": 0 }
] }
```

`cat` 取 10 个值之一：`outfit top bottom shoes hair eyes mouth ears face body`。
`p` 是该部件自己的参数袋，渲染器按 `cat` 决定读哪些键。
`flag` 是位掩码（1 = 需要后发层，2 = 有发光元素）。

### index/skeleton.json

```json
{
  "version": "1",
  "width": 360, "height": 600,
  "bones": [
    { "name": "hips", "parent": "", "x": 180, "y": 320, "len": 0, "angle": 0 }
  ],
  "bindings": { "hair": "head", "top": "chest" },
  "animations": { "idle": { "breath": 0.028, "sway": 0.012 } }
}
```

骨骼共 14 根：`root hips chest neck head shoulder_l elbow_l wrist_l shoulder_r elbow_r wrist_r hip_l knee_l ankle_l`（右侧同构）。
设计坐标系固定 360×600，渲染时整体缩放到可用区域，因此任何分辨率下比例都不会走形。

### index/story.json

```json
{ "chapters": [
  { "id": "ch01", "title": "卷一 · 醒来的房间", "subtitle": "第 1—5 章",
    "chars": 5969, "file": "story/ch01.json" }
] }
```

索引项可以是 `{id,file}` 指针，也可以是完整章节对象；客户端两种都认。

### story/chXX.json

```json
{
  "id": "ch01",
  "index": 0,
  "title": "卷一 · 醒来的房间",
  "subtitle": "第 1—5 章",
  "bg": "images/bg_ch01.jpg",
  "finished": false,
  "epigraph": "在没有任何门把手的房间里，我第一次听见了自己的心跳。",
  "sections": [
    { "title": "第一章 · 醒来的房间", "paras": ["…", "…"] }
  ]
}
```

- `finished: false` → 阅读器在卷末显示「未完待续」。
- `epigraph` 会以斜体题记的方式排在卷首页标题下方。
- `bg` 必填，阅读器整页背景就靠它。

### diary/dXX.json

```json
{ "id": "d01", "title": "第一天 · 关于心跳", "date": "三月十七日",
  "mood": "好奇", "bg": "images/bg_ch01.jpg", "author": "我",
  "paras": ["…"] }
```

### levels/lvXX.json

```json
{
  "id": "lv01", "index": 1, "name": "第1关 · 纸上走廊", "difficulty": 1,
  "bg": "images/bg_parkour_1.jpg",
  "length": 2987, "groundY": 430, "spawnX": 80,
  "platforms": [{ "x": 0, "y": 430, "w": 520, "h": 40 }],
  "hazards":   [{ "x": 700, "y": 414, "w": 28, "h": 16 }],
  "coins":     [{ "x": 300, "y": 380 }],
  "door":      { "x": 2867, "y": 280, "w": 86, "h": 150 },
  "skyTop": "#2B3550", "skyBottom": "#E9B48A"
}
```

关卡可达性有硬约束，写关卡时必须满足，否则玩家会卡在断崖前：

| 约束 | 值 |
| --- | --- |
| 最大跳高 | 131 px（`v²/2g`，v=770、g=2250） |
| 最大水平跨距 | 226 px（滞空 0.684 s × 330 px/s） |
| 建议间隙 | ≤ 145 px |
| 建议台阶高差 | ≤ 78 px |
| 尖刺与落点安全距离 | ≥ 120 px |

`tools/gen_levels.py` 里的 `validate()` 会逐条检查，不通过直接拒绝出包。

### index/audio.json

```json
{
  "bgm": [{ "id": "main", "file": "audio/bgm_main.mp3", "loop": true }],
  "sfx": { "tap": "audio/sfx_tap.mp3", "jump": "audio/sfx_jump.mp3" }
}
```

BGM 的 `id` 固定五个：`main / parkour / reader / diary / customize`。
SFX 的键固定六个：`tap / jump / coin / win / fail / page`。

## 打包与自检

```bash
python3 tools/pack.py         # 生成 dist/oc_house_pack_v1.0.0.zip 与 dist/pack_report.json
python3 tools/verify_pack.py  # 模拟客户端安装：解压 → 指纹 → 索引 → 引用完整性
```

`pack.py` 在封包前会做四件事，任何一件不过都不会产出 ZIP：

1. 六个必要索引是否齐全；
2. 索引里引用的每个 `file` / `bg` 是否真的在包里；
3. 每卷正文字数、是否标记完结；
4. 部件数量与分类分布。

`verify_pack.py` 则完全模拟 `ResourceRepository.installZip`：从 ZIP 重新解压、重新算指纹、逐条比对 `files` 表。这一步过了，用户手机上的安装就一定不会因为「资源包损坏」失败。

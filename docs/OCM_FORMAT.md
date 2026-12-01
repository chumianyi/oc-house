# OC 模型格式（.ocm）

皮肤柜里的每套搭配都能导出成一个独立的 `.ocm` 文件，用来搬运到别的手机、分享给朋友、或者手工备份。它是一个纯 JSON 文本文件，UTF-8 无 BOM，上限 512 KB。

## 完整示例

```json
{
  "format": "oc-model",
  "version": 1,
  "name": "初生的我",
  "createdAt": "2026-12-01T10:24:31.000Z",
  "appVersion": "1.0.0",
  "skeletonVersion": "1",
  "parts": {
    "outfit": "outfit_0004",
    "hair": "hair_0031",
    "eyes": "eye_0007",
    "mouth": "mouth_0002",
    "ears": "ears_0000",
    "face": "face_0001",
    "body": "body_0003",
    "top": "top_0012",
    "bottom": "bottom_0005",
    "shoes": "shoes_0001"
  },
  "signature": "9f2c…"
}
```

## 字段

| 字段 | 必填 | 说明 |
| --- | --- | --- |
| `format` | 是 | 固定 `"oc-model"`，写错直接拒绝 |
| `version` | 是 | 格式版本，当前为 `1`；大于客户端支持的版本会被拒绝 |
| `name` | 是 | 皮肤名，会参与签名 |
| `createdAt` | 是 | ISO 8601 时间 |
| `appVersion` | 是 | 导出时的应用版本 |
| `skeletonVersion` | 是 | 导出时资源包的骨骼版本 |
| `parts` | 是 | 分类 → 部件 id，至少一项 |
| `signature` | 否 | 载荷签名，缺了会给警告但能导入 |

`parts` 的键必须是这十个之一：
`outfit top bottom shoes hair eyes mouth ears face body`。
未知键会被忽略并给出警告，不会导致导入失败。

## 签名算法

对**去掉 `signature` 之后的所有字段**做规范化 JSON，再取 SHA-256：

1. 对象的键按字典序升序排列；
2. 不做任何空格缩进；
3. 字符串用 `jsonEncode` 的标准转义；
4. 对整串 UTF-8 编码求 SHA-256，小写十六进制。

关键点：**递归**排序，且不包含 `signature` 自身。等价 Dart：

```dart
String _sortedJson(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((e) => '$e').toList()..sort();
    final buffer = StringBuffer('{');
    for (var i = 0; i < keys.length; i++) {
      if (i > 0) buffer.write(',');
      buffer..write(jsonEncode(keys[i]))..write(':')..write(_sortedJson(value[keys[i]]));
    }
    buffer.write('}');
    return buffer.toString();
  }
  if (value is List) return '[${value.map(_sortedJson).join(',')}]';
  return jsonEncode(value);
}
```

Python 里用 `json.dumps(payload, sort_keys=True, separators=(',', ':'), ensure_ascii=False)` 再 UTF-8 求 SHA-256，与上面等价（前提是 `ensure_ascii=False`，否则中文名会被转义成 `\uXXXX`，签名对不上）。

## 导入时的校验链

`OcModelCodec.parse(raw, pack)` 按顺序检查，前一条不过就停：

1. 非空、不超过 512 KB；
2. 能解析成 JSON 对象；
3. `format == "oc-model"`；
4. `version` 存在且不超过客户端支持版本；
5. `parts` 非空；
6. 每个部件的 id 在当前资源包里能找到 —— 找不到记为警告并跳过该部件；
7. 至少留下一个可用部件，否则报「当前资源包与模型不匹配」；
8. `skeletonVersion` 高于资源包时给警告，按当前骨骼绑定渲染；
9. 有签名则重算比对，不一致直接判为「文件被修改过」。

**警告不阻断导入，错误才阻断。** 这样用户从旧资源包导出的模型，在新资源包上依然能打开，只是可能少一两个部件。

## 与皮肤柜的关系

- 皮肤柜存档（`files/state/skins.json`）是内部格式，字段更多（缩略图信息、创建时间、默认标记）；
- `.ocm` 是它的可移植子集，只保留「分类 → 部件」这一层，保证跨设备、跨版本可用；
- 导入 `.ocm` → 校验通过 → 生成一条新的皮肤记录，不会覆盖同名皮肤。

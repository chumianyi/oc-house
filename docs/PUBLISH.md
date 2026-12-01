# 发布流程

## 三条线

| 产物 | 谁发布 | 频率 |
| --- | --- | --- |
| APK | GitHub Actions 自动 | 每次推 `main` 或打 `v*` 标签 |
| 资源包 ZIP | `tools/publish.py` | 每次改资源 |
| manifest.json | `tools/publish.py` | 跟着资源包一起 |

APK 与资源包是解耦的：改剧情、换美术、加关卡只发资源包，用户不必重装应用。

## 发一版资源包

```bash
# 1. 改内容
#    剧情原文 → tools/source/story.txt
#    然后重新生成
python3 tools/generators/gen_story.py
python3 tools/generators/gen_parts.py
python3 tools/generators/gen_levels.py
python3 tools/generators/gen_diary.py
python3 tools/generators/gen_audio.py

# 2. 升版本号（改 tools/pack.py 顶部或设环境变量）
PACK_VERSION=1.0.1 python3 tools/pack.py

# 3. 闭环校验（这一步过了，手机上就不会因为"资源包损坏"失败）
python3 tools/verify_pack.py

# 4. 发布
export GITHUB_PUBLISH_TOKEN=...   # 只需 repo 权限
python3 tools/publish.py
```

`publish.py` 会：

1. 检查 `dist/` 里的 ZIP 与 `pack_report.json` 的 SHA-256 是否还一致（防止打包后又被改动）。
2. 确保 `oc-house-res` 仓库存在，不存在就建。
3. 把 ZIP 挂到该仓库的 Release（`pack-v<版本>`），作为第二条直连线路。
4. 把 `pack/` 整目录推到 `gh-pages` 的 `pack/v<版本>/`，这是差分更新的 `rawBase`。
5. 合并 `tools/channels.json` 里手工填的网盘分享链接。
6. 回访 `manifest.json` / ZIP / 一个样本文件 / Release 附件，全 200 才写出 manifest。
7. 清理只保留最近 2 个版本的按文件目录，防止仓库无限膨胀。

首次发布 Pages 有 30–90 秒延迟，脚本会自动重试 6 次（每次 15 秒）。

## 网盘线路

网盘分享**不做自动上传**，原因是这些平台的上传接口都要登录态（Cookie / JWT），把这类凭证塞进一个公开仓库的脚本里没有意义，也违背本项目的凭证红线。

正确做法是手工传一次，把链接填进 `tools/channels.json`：

```json
{
  "quark":  { "url": "https://pan.quark.cn/s/xxxxxxxx", "extract": "a1b2" },
  "uc":     { "url": "https://drive.uc.cn/s/xxxxxxxx", "extract": "a1b2" },
  "lanzou": { "url": "https://wwx.lanzouv.com/xxxxxx", "extract": "a1b2" },
  "pan123": { "url": "https://www.123pan.com/s/xxxx", "extract": "a1b2" },
  "cmcc":   { "url": "https://yun.139.com/shareweb/#/w/i/xxxx", "extract": "a1b2" },
  "xunlei": { "url": "", "extract": "" }
}
```

填好重跑 `python3 tools/publish.py`。没填的线路会保留在列表里、显示「本下载通道没有开放哦～」，点击不跳转——这是产品要求的兜底文案，不是 bug。

> 迅雷云盘当前不开放分享上传，所以默认留空，正是上面这条兜底。
>
> `url` 不能是空字符串配 `available: false` 以外的写法：客户端的过滤条件是 `available == true && url 非空`，空 url 会让整条线路从列表里消失，用户就看不到那句提示了。脚本已经处理好，`home` 字段可自定义占位地址。

## 凭证

只认两个环境变量：

| 变量 | 用途 | 权限 |
| --- | --- | --- |
| `GITHUB_PUBLISH_TOKEN` | 推 `gh-pages`、建 Release | `repo` |
| `GITHUB_TOKEN` | 同上（兜底） | `repo` |

规则：

- 只在环境变量里，不写进任何文件；
- 脚本所有输出都过 `redact()`，任何异常信息里的 token 都会被替换成 `<redacted>`；
- `git push` 的远端地址带 token，脚本只打印命令前三个参数，不会把 URL 打出来；
- 用完 `unset GITHUB_PUBLISH_TOKEN`。

APK 侧是完全干净的：`lib/` 与 `android/` 里搜不到任何 `pan.`、`cookie`、`token`、`Bearer`。所有线路地址都来自运行时拉取的 `manifest.json`，点击只调 `ACTION_VIEW` 交给系统浏览器。

## 上线前自检

```bash
# 1. 载荷指纹是否稳定（同样的内容必须算出同样的值）
python3 tools/pack.py && python3 tools/pack.py
# 两次输出的「内容指纹」必须一致

# 2. 包结构是否闭环
python3 tools/verify_pack.py

# 3. APK 里是否混进了不该有的东西
grep -rniE "pan\.(quark|baidu|xunlei)|cookie|bearer |ghp_" lib/ android/app/src/ || echo "干净"

# 4. manifest 是否能被客户端读懂
python3 - <<'EOF'
import json, urllib.request
m = json.load(urllib.request.urlopen('https://chumianyi.github.io/oc-house-res/manifest.json'))
l = m['latest']
for k in ('packVersion','formatVersion','size','sha256','url','rawBase','files','channels','mirrors'):
    assert k in l, k
print('字段齐全，版本', l['packVersion'], '线路', len(l['channels']) + len(l['mirrors']))
EOF
```

## 回滚一次发布

资源包侧：把 `tools/pack.py` 的 `PACK_VERSION` 改回旧版本号、内容改回旧版，重新跑一遍。因为 `packVersion` 是目录名，客户端会把它当成新的一次安装，`previous` 会指向刚才那版，用户仍可在应用内回退。

APK 侧：删除或标灰对应的 Release，重新跑一次 Actions 即可。

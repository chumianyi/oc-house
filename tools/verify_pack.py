#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""模拟客户端安装流程，闭环校验资源包 ZIP。

它做的事和 Dart 端 ResourceRepository.installZip 完全一样：
解压 → 收集条目 → 排除 pack.json 计算载荷指纹 → 与 pack.json 声明比对
→ 检查必要索引 → 检查索引引用的资源是否真的在包里。

任何一步不过，安装后就是空页面或"资源包损坏"，所以发版前必须跑这个。
"""

import hashlib
import io
import json
import os
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACK = os.path.join(ROOT, 'pack')

DIST = os.path.join(ROOT, 'dist')
NEED = [
    'index/parts.json', 'index/skeleton.json', 'index/story.json',
    'index/levels.json', 'index/audio.json', 'index/diary.json',
]


def digest_of(entries):
    lines = []
    for path in sorted(entries):
        if path == 'pack.json':
            continue
        e = entries[path]
        lines.append('%s\u0000%d\u0000%s\n' % (path, e['size'], e['sha256']))
    return hashlib.sha256(''.join(lines).encode('utf-8')).hexdigest()


def main():
    report_path = os.path.join(DIST, 'pack_report.json')
    if not os.path.exists(report_path):
        sys.exit('缺少 pack_report.json，先跑 gen_pack.py')
    report = json.load(open(report_path, encoding='utf-8'))
    zip_path = os.path.join(DIST, report['fileName'])
    if not os.path.exists(zip_path):
        sys.exit('缺少资源包：' + zip_path)

    raw = open(zip_path, 'rb').read()
    print('ZIP 体积      %.2f MB' % (len(raw) / 1048576.0))
    got_sha = hashlib.sha256(raw).hexdigest()
    if got_sha != report['sha256']:
        sys.exit('ZIP 指纹与报告不符：%s != %s' % (got_sha, report['sha256']))
    print('ZIP 指纹      OK')

    zf = zipfile.ZipFile(io.BytesIO(raw))
    bad = zf.testzip()
    if bad:
        sys.exit('ZIP 内文件损坏：' + bad)

    entries = {}
    for info in zf.infolist():
        if info.is_dir():
            continue
        name = info.filename.replace('\\', '/')
        if name.startswith('/') or '..' in name.split('/'):
            sys.exit('发现非法路径：' + name)
        data = zf.read(info)
        entries[name] = {'size': len(data), 'sha256': hashlib.sha256(data).hexdigest()}
    print('条目数        %d' % len(entries))

    if 'pack.json' not in entries:
        sys.exit('包内缺少 pack.json')
    pack = json.loads(zf.read('pack.json').decode('utf-8'))
    print('包版本        v%s (format %s)' % (pack.get('packVersion'), pack.get('formatVersion')))

    for p in NEED:
        if p not in entries:
            sys.exit('缺少必要索引：' + p)

    declared = (pack.get('payload') or {}).get('digest', '')
    actual = digest_of(entries)
    if not declared:
        sys.exit('pack.json 没有声明 payload.digest，客户端会按"未内置摘要"处理')
    if declared != actual:
        sys.exit('载荷指纹不一致：\n  声明 %s\n  实际 %s' % (declared, actual))
    print('载荷指纹      OK  %s' % actual)

    # 清单里的 files 表要与真实内容一一对应
    listed = {f['path']: f for f in pack.get('files', [])}
    real = {k: v for k, v in entries.items() if k != 'pack.json'}
    if set(listed) != set(real):
        only_l = sorted(set(listed) - set(real))
        only_r = sorted(set(real) - set(listed))
        sys.exit('files 表与包内容不一致\n  清单多出：%s\n  包内多出：%s' % (only_l, only_r))
    for path, f in listed.items():
        if f['size'] != real[path]['size'] or f['sha256'] != real[path]['sha256']:
            sys.exit('清单记录与真实内容不符：' + path)
    print('files 表      OK  逐条一致')

    # 索引引用的资源必须落地
    def load(rel):
        return json.loads(zf.read(rel).decode('utf-8'))

    dangling = []
    for item in load('index/story.json').get('chapters', []):
        if item.get('file') and item['file'] not in entries:
            dangling.append(item['file'])
        elif item.get('file'):
            body = load(item['file'])
            bg = body.get('bg')
            if bg and bg not in entries:
                dangling.append('%s → %s' % (item['file'], bg))
            if not body.get('sections'):
                dangling.append('%s 没有正文 sections' % item['file'])
    for item in load('index/levels.json').get('levels', []):
        if item.get('file') and item['file'] not in entries:
            dangling.append(item['file'])
    audio = load('index/audio.json')
    for item in audio.get('bgm', []):
        if item.get('file') not in entries:
            dangling.append(str(item.get('file')))
    for k, v in (audio.get('sfx') or {}).items():
        if v not in entries:
            dangling.append(v)
    for name in entries:
        if name.startswith('diary/') and name.endswith('.json'):
            bg = load(name).get('bg')
            if bg and bg not in entries:
                dangling.append('%s → %s' % (name, bg))
    if dangling:
        sys.exit('索引引用了不存在的资源：\n  ' + '\n  '.join(sorted(set(dangling))))
    print('资源引用      OK')

    # 内容规模体检
    chapters = load('index/story.json').get('chapters', [])
    print('剧情卷数      %d' % len(chapters))
    total_chars = 0
    for item in chapters:
        body = load(item['file'])
        n = sum(len(p) for s in body.get('sections', []) for p in s.get('paras', []))
        total_chars += n
        flag = '未完待续' if not body.get('finished') else '已完结'
        if n < 2000:
            print('  ! %s 只有 %d 字' % (item['file'], n))
        print('  %-12s %5d 字  %s  bg=%s' % (item['file'], n, flag, body.get('bg')))
    print('剧情总字数    %d' % total_chars)

    levels = [n for n in entries if n.startswith('levels/') and n.endswith('.json')]
    print('关卡数        %d' % len(levels))
    diary = [n for n in entries if n.startswith('diary/') and n.endswith('.json')]
    print('日记数        %d' % len(diary))
    parts = load('index/parts.json').get('parts', [])
    print('部件数        %d' % len(parts))
    cats = {}
    for p in parts:
        cats[p.get('cat')] = cats.get(p.get('cat'), 0) + 1
    print('部件分布      ' + '  '.join('%s=%d' % (k, v) for k, v in sorted(cats.items(), key=lambda x: -x[1])))

    print('\n全部校验通过，可以发布。')


if __name__ == '__main__':
    main()

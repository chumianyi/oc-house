#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 pack/ 封成可以直接安装的 OC屋 资源包。

产出：
  dist/pack.json              —— 包内清单（同时写进 zip）
  dist/oc_house_pack_v<版本>.zip
  dist/pack_report.json       —— 给发布脚本读的 size / sha256

全量指纹算法必须与 Dart 端 ResourceRepository.computeDigest 完全一致：
按相对路径升序，逐个拼接 "path\\0size\\0sha256\\n"，再对整串取 SHA-256。
"""

import hashlib
import json
import os
import shutil
import sys
import time
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACK = os.path.join(ROOT, 'pack')

SRC = os.path.join(ROOT, 'pack')
DIST = os.path.join(ROOT, 'dist')

PACK_VERSION = os.environ.get('PACK_VERSION', '1.0.0')
FORMAT_VERSION = 1
PACK_NAME = 'OC屋 资源包'
# pack.json 自身不入 files 表，避免自指导致指纹无法收敛。
EXCLUDE = {'pack.json'}


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, 'rb') as fp:
        while True:
            chunk = fp.read(1 << 20)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def walk(root):
    out = []
    for base, dirs, files in os.walk(root):
        dirs.sort()
        for name in sorted(files):
            full = os.path.join(base, name)
            rel = os.path.relpath(full, root).replace(os.sep, '/')
            if rel in EXCLUDE:
                continue
            if name.startswith('.'):
                continue
            out.append((rel, full))
    out.sort(key=lambda x: x[0])
    return out


def digest_of(files):
    buf = []
    for rel in sorted(files):
        f = files[rel]
        buf.append('%s\u0000%d\u0000%s\n' % (rel, f['size'], f['sha256']))
    return hashlib.sha256(''.join(buf).encode('utf-8')).hexdigest()


def main():
    if not os.path.isdir(SRC):
        sys.exit('源目录不存在: ' + SRC)
    os.makedirs(DIST, exist_ok=True)

    items = walk(SRC)
    if not items:
        sys.exit('资源目录是空的')

    files = {}
    total = 0
    for rel, full in items:
        size = os.path.getsize(full)
        files[rel] = {'path': rel, 'size': size, 'sha256': sha256_file(full)}
        total += size

    # 必要索引自检，缺一个都装不上
    need = [
        'index/parts.json', 'index/skeleton.json', 'index/story.json',
        'index/levels.json', 'index/audio.json', 'index/diary.json',
    ]
    missing = [p for p in need if p not in files]
    if missing:
        sys.exit('缺少必要索引：' + '、'.join(missing))

    # 索引里引用的资源必须真实存在，否则装完是空页面
    def refs(rel, key, field='file'):
        try:
            data = json.load(open(os.path.join(SRC, rel), encoding='utf-8'))
        except Exception as e:
            sys.exit('%s 解析失败: %s' % (rel, e))
        out = []
        seq = data.get(key) if isinstance(data, dict) else None
        if isinstance(seq, list):
            for it in seq:
                if isinstance(it, dict) and it.get(field):
                    out.append(it[field])
        return out

    dangling = []
    for ref in refs('index/story.json', 'chapters'):
        if ref not in files:
            dangling.append(ref)
    for ref in refs('index/levels.json', 'levels'):
        if ref not in files:
            dangling.append(ref)
    audio = json.load(open(os.path.join(SRC, 'index/audio.json'), encoding='utf-8'))
    for it in audio.get('bgm', []):
        if it.get('file') and it['file'] not in files:
            dangling.append(it['file'])
    for k, v in (audio.get('sfx') or {}).items():
        if v not in files:
            dangling.append(v)
    # 章节 / 日记 / 关卡的背景图
    for sub in ('story', 'diary', 'levels'):
        d = os.path.join(SRC, sub)
        if not os.path.isdir(d):
            continue
        for name in sorted(os.listdir(d)):
            if not name.endswith('.json'):
                continue
            try:
                doc = json.load(open(os.path.join(d, name), encoding='utf-8'))
            except Exception:
                continue
            bg = doc.get('bg')
            if bg and bg not in files:
                dangling.append('%s/%s → %s' % (sub, name, bg))
    if dangling:
        sys.exit('索引引用了不存在的资源：\n  ' + '\n  '.join(sorted(set(dangling))))

    payload_digest = digest_of(files)
    pack = {
        'name': PACK_NAME,
        'packVersion': PACK_VERSION,
        'formatVersion': FORMAT_VERSION,
        'createdAt': time.strftime('%Y-%m-%dT%H:%M:%S+08:00', time.localtime()),
        'payload': {
            'digest': payload_digest,
            'fileCount': len(files),
            'bytes': total,
        },
        'files': [files[k] for k in sorted(files)],
    }

    pack_json_path = os.path.join(DIST, 'pack.json')
    with open(pack_json_path, 'w', encoding='utf-8') as fp:
        json.dump(pack, fp, ensure_ascii=False, indent=1)
        fp.write('\n')

    zip_name = 'oc_house_pack_v%s.zip' % PACK_VERSION
    zip_path = os.path.join(DIST, zip_name)
    if os.path.exists(zip_path):
        os.remove(zip_path)

    # 顺序写：pack.json 放最前，模拟器/人肉排查时先看到清单
    with zipfile.ZipFile(zip_path, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        zf.write(pack_json_path, 'pack.json')
        for rel in sorted(files):
            zf.write(os.path.join(SRC, rel), rel, compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)

    zip_size = os.path.getsize(zip_path)
    zip_sha = sha256_file(zip_path)

    report = {
        'packVersion': PACK_VERSION,
        'formatVersion': FORMAT_VERSION,
        'fileName': zip_name,
        'size': zip_size,
        'sha256': zip_sha,
        'payloadDigest': payload_digest,
        'fileCount': len(files),
        'rawBytes': total,
    }
    with open(os.path.join(DIST, 'pack_report.json'), 'w', encoding='utf-8') as fp:
        json.dump(report, fp, ensure_ascii=False, indent=1)
        fp.write('\n')

    # 把 pack.json 也拷回源目录，方便本地预览/再次搬运
    shutil.copy2(pack_json_path, os.path.join(SRC, 'pack.json'))

    print('资源包已生成')
    print('  版本      v%s (format %d)' % (PACK_VERSION, FORMAT_VERSION))
    print('  文件数    %d' % len(files))
    print('  原始体积  %.2f MB' % (total / 1048576.0))
    print('  压缩包    %.2f MB' % (zip_size / 1048576.0))
    print('  ZIP sha256  %s' % zip_sha)
    print('  内容指纹    %s' % payload_digest)


if __name__ == '__main__':
    main()

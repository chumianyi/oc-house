#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""OC屋 资源包发布器。

这是整个项目里**唯一**接触凭证的文件。凭证只从环境变量读，不落盘、不打印、
不写日志；APK 里不存在任何 Token、Cookie、网盘直链。

用法：
    export GITHUB_PUBLISH_TOKEN=...          # 需要 repo 权限
    python3 tools/publish.py                 # 全量发布
    python3 tools/publish.py --dry-run       # 只算不推
    python3 tools/publish.py --pages-only    # 只推 Pages

它做四件事：
    1. 把资源包 ZIP 与按文件展开的目录推到 oc-house-res 的 gh-pages；
    2. 把 ZIP 附到 oc-house-res 的 Release，作为第二条直连线路；
    3. 合并 tools/channels.json 里人工填写的网盘分享链接；
    4. 回访每条线路的 URL，全绿才写出 manifest.json。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIST = os.path.join(ROOT, 'dist')
PACK_SRC = os.path.join(ROOT, 'pack')

OWNER = os.environ.get('OC_HOUSE_OWNER', 'chumianyi')
RES_REPO = os.environ.get('OC_HOUSE_RES_REPO', 'oc-house-res')
PAGES_BASE = 'https://%s.github.io/%s' % (OWNER, RES_REPO)
API = 'https://api.github.com'
UA = 'OCHouse-Publisher/1.0'

# 只保留最近几个版本的按文件目录，避免仓库无限膨胀
KEEP_VERSIONS = 2


# ─────────────────────────── 小工具 ───────────────────────────

def log(msg):
    print(msg, flush=True)


def token():
    t = os.environ.get('GITHUB_PUBLISH_TOKEN') or os.environ.get('GITHUB_TOKEN')
    if not t:
        die('缺少 GITHUB_PUBLISH_TOKEN 环境变量（需要 repo 权限）')
    return t.strip()


def die(msg, code=1):
    print('错误：' + msg, file=sys.stderr, flush=True)
    sys.exit(code)


def redact(text):
    """任何可能带出凭证的字符串都要过一遍。"""
    for key in ('GITHUB_PUBLISH_TOKEN', 'GITHUB_TOKEN'):
        v = os.environ.get(key)
        if v and len(v) > 8:
            text = text.replace(v, '<redacted>')
    return text


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, 'rb') as fp:
        for chunk in iter(lambda: fp.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def api(method, path, body=None, accept='application/vnd.github+json', raw=False, timeout=60):
    url = path if path.startswith('http') else API + path
    data = None
    headers = {'User-Agent': UA, 'Accept': accept, 'Authorization': 'Bearer ' + token()}
    if body is not None:
        data = json.dumps(body).encode('utf-8')
        headers['Content-Type'] = 'application/json'
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            payload = resp.read()
            if raw:
                return resp.status, payload
            if not payload:
                return resp.status, None
            return resp.status, json.loads(payload.decode('utf-8'))
    except urllib.error.HTTPError as e:
        detail = e.read().decode('utf-8', 'replace')[:400]
        return e.code, {'error': redact(detail)}
    except Exception as e:  # 网络层
        return 0, {'error': redact(str(e))}


# ─────────────────────────── Pages ───────────────────────────

def push_pages(version, zip_path, pack_dir, manifest, dry_run=False):
    """把 dist 内容推到 gh-pages 分支。用 git 一次推完，比逐个打 API 快得多。"""
    work = tempfile.mkdtemp(prefix='ochouse-pages-')
    try:
        repo_url = 'https://oauth2:%s@github.com/%s/%s.git' % (token(), OWNER, RES_REPO)
        run(['git', 'init', '-q', '-b', 'gh-pages'], work)
        run(['git', 'config', 'user.name', 'OC House Publisher'], work)
        run(['git', 'config', 'user.email', 'publisher@oc-house.invalid'], work)

        # 先把远端已有内容摘下来，保留旧版本目录
        code, _ = run(['git', 'fetch', '-q', '--depth', '1', repo_url, 'gh-pages'], work, check=False)
        if code == 0:
            run(['git', 'checkout', '-q', '-B', 'gh-pages', 'FETCH_HEAD'], work)

        pack_root = os.path.join(work, 'pack')
        os.makedirs(pack_root, exist_ok=True)

        # 新版本：ZIP + 按文件目录（差分下载的 rawBase）
        shutil.copy2(zip_path, os.path.join(pack_root, os.path.basename(zip_path)))
        version_dir = os.path.join(pack_root, 'v' + version)
        if os.path.isdir(version_dir):
            shutil.rmtree(version_dir)
        shutil.copytree(pack_dir, version_dir)

        # 清理过期版本目录
        olds = sorted(
            [d for d in os.listdir(pack_root)
             if d.startswith('v') and os.path.isdir(os.path.join(pack_root, d))],
            key=lambda s: [int(x) if x.isdigit() else 0 for x in s[1:].split('.')],
        )
        for name in olds[:-KEEP_VERSIONS]:
            shutil.rmtree(os.path.join(pack_root, name))
            log('  清掉旧版本目录 pack/%s' % name)
            old_zip = os.path.join(pack_root, 'oc_house_pack_%s.zip' % name)
            if os.path.exists(old_zip):
                os.remove(old_zip)

        with open(os.path.join(work, 'manifest.json'), 'w', encoding='utf-8') as fp:
            json.dump(manifest, fp, ensure_ascii=False, indent=1)
            fp.write('\n')
        # Pages 需要一个 .nojekyll，否则下划线开头的路径会被 Jekyll 吃掉
        open(os.path.join(work, '.nojekyll'), 'w').close()
        with open(os.path.join(work, 'index.html'), 'w', encoding='utf-8') as fp:
            fp.write(
                '<!doctype html><meta charset="utf-8">'
                '<title>OC屋 资源站</title>'
                '<style>body{font:16px/1.7 system-ui;max-width:640px;margin:12vh auto;padding:0 24px;color:#3a2f2b;background:#fbf6f1}'
                'code{background:#f0e6dd;padding:2px 6px;border-radius:4px}a{color:#b4553f}</style>'
                '<h1>OC屋 资源站</h1>'
                '<p>这里只放 OC屋 的云端资源包，应用会自己来取。</p>'
                '<ul><li><a href="manifest.json">manifest.json</a></li>'
                '<li><a href="pack/%s">%s</a></li></ul>'
                '<p>源码：<a href="https://github.com/%s/oc-house">github.com/%s/oc-house</a></p>'
                % (os.path.basename(zip_path), os.path.basename(zip_path), OWNER, OWNER)
            )

        run(['git', 'add', '-A'], work)
        code, out = run(['git', 'commit', '-q', '-m', 'pack v%s' % version], work, check=False)
        if code != 0:
            log('  内容没有变化，跳过推送')
            return True
        if dry_run:
            log('  [dry-run] 跳过 git push')
            return True
        run(['git', 'push', '-q', '-f', repo_url, 'gh-pages'], work)
        return True
    finally:
        shutil.rmtree(work, ignore_errors=True)


def run(cmd, cwd, check=True):
    proc = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    if check and proc.returncode != 0:
        die('命令失败：%s\n%s' % (' '.join(cmd[:3]), redact(proc.stderr[-600:])))
    return proc.returncode, redact(proc.stdout + proc.stderr)


# ─────────────────────────── Release ───────────────────────────

def ensure_repo():
    code, data = api('GET', '/repos/%s/%s' % (OWNER, RES_REPO))
    if code == 200:
        return True
    if code == 404:
        log('  oc-house-res 不存在，正在创建…')
        code, data = api('POST', '/user/repos', {
            'name': RES_REPO,
            'description': 'OC屋 云端资源包（由发布脚本自动推送）',
            'private': False,
            'has_issues': False,
            'has_wiki': False,
            'auto_init': False,
        })
        if code not in (200, 201):
            die('创建资源仓库失败：%s' % data)
        return True
    die('读取资源仓库失败 HTTP %s：%s' % (code, data))


def upload_release(version, zip_path, notes, dry_run=False):
    """把 ZIP 挂到 oc-house-res 的 Release，作为独立直连线路。"""
    tag = 'pack-v' + version
    code, rel = api('GET', '/repos/%s/%s/releases/tags/%s' % (OWNER, RES_REPO, tag))
    if code != 200:
        if dry_run:
            return 'https://github.com/%s/%s/releases/download/%s/%s' % (
                OWNER, RES_REPO, tag, os.path.basename(zip_path))
        code, rel = api('POST', '/repos/%s/%s/releases' % (OWNER, RES_REPO), {
            'tag_name': tag,
            'name': '资源包 v' + version,
            'body': notes,
            'draft': False,
            'prerelease': False,
        })
        if code not in (200, 201):
            log('  创建 Release 失败 HTTP %s：%s' % (code, rel))
            return ''
    upload_url = rel.get('upload_url', '')
    asset_url = 'https://github.com/%s/%s/releases/download/%s/%s' % (
        OWNER, RES_REPO, tag, os.path.basename(zip_path))
    if dry_run:
        return asset_url

    existing = {a['name'] for a in rel.get('assets', [])}
    if os.path.basename(zip_path) in existing:
        log('  Release 附件已存在，跳过')
        return asset_url
    base = upload_url.split('{')[0]
    with open(zip_path, 'rb') as fp:
        data = fp.read()
    req = urllib.request.Request(
        base + '?name=' + urllib.parse.quote(os.path.basename(zip_path)),
        data=data,
        headers={
            'User-Agent': UA,
            'Authorization': 'Bearer ' + token(),
            'Content-Type': 'application/zip',
            'Accept': 'application/vnd.github+json',
        },
        method='POST',
    )
    try:
        with urllib.request.urlopen(req, timeout=300) as resp:
            if resp.status not in (200, 201):
                log('  上传附件失败 HTTP %s' % resp.status)
                return ''
    except Exception as e:
        log('  上传附件失败：%s' % redact(str(e)))
        return ''
    return asset_url


# ─────────────────────────── 线路 ───────────────────────────

DEFAULT_MIRRORS = [
    ('quark', '夸克网盘'),
    ('uc', 'UC 网盘'),
    ('lanzou', '蓝奏云'),
    ('pan123', '123 云盘'),
    ('cmcc', '移动云盘'),
    ('xunlei', '迅雷云盘'),
]


def load_channel_file():
    path = os.path.join(ROOT, 'tools', 'channels.json')
    if not os.path.exists(path):
        return {}
    try:
        with open(path, encoding='utf-8') as fp:
            data = json.load(fp)
        return data if isinstance(data, dict) else {}
    except Exception as e:
        die('tools/channels.json 解析失败：%s' % e)


def build_mirrors(version, channels):
    """channels.json 结构：{"quark": {"url": "...", "extract": "abcd"}, ...}"""
    out = []
    for cid, label in DEFAULT_MIRRORS:
        conf = channels.get(cid) or {}
        url = (conf.get('url') or '').strip()
        note = (conf.get('note') or '').strip()
        extract = (conf.get('extract') or '').strip()
        if url:
            out.append({
                'id': cid,
                'name': label,
                'url': url,
                'available': True,
                'kind': 'pan',
                'note': note or ('提取码 ' + extract if extract else '用浏览器打开后另存'),
                'extract': extract,
                'version': version,
            })
        else:
            # 保留展示位但不可用：url 必须非空，否则客户端会整条过滤掉
            out.append({
                'id': cid,
                'name': label,
                'url': (conf.get('home') or 'https://github.com/%s/%s' % (OWNER, RES_REPO)),
                'available': False,
                'kind': 'pan',
                'note': '本下载通道没有开放哦～',
                'version': version,
            })
    return out


def probe(url, timeout=25):
    req = urllib.request.Request(url, method='HEAD', headers={'User-Agent': UA})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, resp.headers.get('Content-Length')
    except urllib.error.HTTPError as e:
        return e.code, None
    except Exception:
        return 0, None


# ─────────────────────────── 主流程 ───────────────────────────

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--dry-run', action='store_true')
    ap.add_argument('--skip-probe', action='store_true')
    ap.add_argument('--force', action='store_true', help='页面还没生效也照样写 manifest')
    args = ap.parse_args()

    report_path = os.path.join(DIST, 'pack_report.json')
    if not os.path.exists(report_path):
        die('缺少 dist/pack_report.json，先跑 tools/pack.py')
    with open(report_path, encoding='utf-8') as fp:
        rep = json.load(fp)

    version = rep['packVersion']
    zip_path = os.path.join(DIST, rep['fileName'])
    if not os.path.exists(zip_path):
        die('缺少资源包：%s' % zip_path)
    if sha256_file(zip_path) != rep['sha256']:
        die('资源包在打包后被改动过，SHA-256 对不上')

    log('资源包 v%s  %.2f MB  %s' % (version, rep['size'] / 1048576.0, rep['sha256'][:16] + '…'))

    if not args.dry_run:
        ensure_repo()

    # 1. Pages
    log('→ 推送到 GitHub Pages')
    zip_url = '%s/pack/%s' % (PAGES_BASE, rep['fileName'])
    raw_base = '%s/pack/v%s' % (PAGES_BASE, version)

    # 2. Release 附件（独立线路）
    log('→ 挂到 Release')
    notes = '资源包 v%s\n\n文件数 %d，原始体积 %.2f MB，压缩后 %.2f MB。' % (
        version, rep['fileCount'], rep['rawBytes'] / 1048576.0, rep['size'] / 1048576.0)
    release_url = upload_release(version, zip_path, notes, dry_run=args.dry_run)

    # 3. 组装 manifest
    channels_conf = load_channel_file()
    channels = [{
        'id': 'pages',
        'name': 'GitHub Pages 直连',
        'url': zip_url,
        'available': True,
        'kind': 'direct',
        'note': '官方线路 · 支持断点续传与差分更新',
    }]
    if release_url:
        channels.append({
            'id': 'release',
            'name': 'GitHub Release 直连',
            'url': release_url,
            'available': True,
            'kind': 'direct',
            'note': '备用直连 · 与 Pages 内容一致',
        })

    with open(os.path.join(DIST, 'pack.json'), encoding='utf-8') as fp:
        pack_json = json.load(fp)

    manifest = {
        'latest': {
            'packVersion': version,
            'formatVersion': rep['formatVersion'],
            'minFormatVersion': 1,
            'minAppVersion': '1.0.0',
            'fileName': rep['fileName'],
            'size': rep['size'],
            'sha256': rep['sha256'],
            'notes': channels_conf.get('notes') or '资源包 v%s：%d 个文件。' % (version, rep['fileCount']),
            'releaseDate': time.strftime('%Y-%m-%d', time.localtime()),
            'force': bool(channels_conf.get('force', False)),
            'optional': True,
            'url': zip_url,
            'rawBase': raw_base,
            'files': pack_json['files'],
            'channels': channels,
            'mirrors': build_mirrors(version, channels_conf),
        }
    }

    # 4. 推送
    log('→ 推送 manifest 与资源文件')
    push_pages(version, zip_path, PACK_SRC, manifest, dry_run=args.dry_run)

    if args.dry_run:
        out = os.path.join(DIST, 'manifest.json')
        with open(out, 'w', encoding='utf-8') as fp:
            json.dump(manifest, fp, ensure_ascii=False, indent=1)
            fp.write('\n')
        log('dry-run 已写出 %s' % out)
        return

    # 5. 回访校验
    if not args.skip_probe:
        log('→ 校验线路可达性')
        targets = [('manifest', '%s/manifest.json' % PAGES_BASE),
                   ('zip', zip_url),
                   ('files', '%s/index/parts.json' % raw_base)]
        if release_url:
            targets.append(('release', release_url))
        bad = []
        for label, url in targets:
            status, size = probe(url)
            # Pages 首次发布有 30~90 秒延迟，重试几次
            tries = 0
            while status in (0, 404, 403) and tries < 6:
                time.sleep(15)
                status, size = probe(url)
                tries += 1
            log('  %-9s %s  %s' % (label, status, url))
            if status != 200:
                bad.append((label, status, url))
        if bad and not args.force:
            die('以下线路不可达，已中止（未写出 manifest）：\n  ' +
                '\n  '.join('%s → HTTP %s %s' % b for b in bad))
        if bad:
            log('  警告：有线路不可达，但 --force 指定继续')

    out = os.path.join(DIST, 'manifest.json')
    with open(out, 'w', encoding='utf-8') as fp:
        json.dump(manifest, fp, ensure_ascii=False, indent=1)
        fp.write('\n')
    log('完成。manifest 已上线：%s/manifest.json' % PAGES_BASE)
    log('本地副本：%s' % out)

    enabled = [m['name'] for m in manifest['latest']['mirrors'] if m['available']]
    log('可用网盘线路：%s' % ('、'.join(enabled) if enabled else '无（在 tools/channels.json 里填分享链接后重跑）'))


if __name__ == '__main__':
    main()

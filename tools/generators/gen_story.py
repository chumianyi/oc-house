#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把用户提供的 30 章原文编成 6 卷，生成 story/*.json。"""
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PACK = os.path.join(ROOT, 'pack')

SRC = os.path.join(ROOT, 'tools', 'source', 'story.txt')
OUT = os.path.join(PACK, 'story')
IDX = os.path.join(PACK, 'index')

VOLUMES = [
    ("卷一 · 醒来的房间", "第 1—5 章", "在没有任何门把手的房间里，我第一次听见了自己的心跳。"),
    ("卷二 · 回声与缺口", "第 6—10 章", "所有东西都能换，只有骨骼不能——那为什么只有骨骼不能？"),
    ("卷三 · 废稿塔", "第 11—15 章", "被丢弃的稿子堆成了塔，塔里住着没有被画完的人。"),
    ("卷四 · 天空的裂缝", "第 16—20 章", "天空裂开的时候，掉下来的不是光，是别人的草稿。"),
    ("卷五 · 新街区", "第 21—25 章", "我们开始给自己造一条可以走路的街。"),
    ("卷六 · 名字的重量", "第 26—30 章", "一个名字被叫出口的时候，就有了重量。"),
]


def clean(text: str) -> str:
    text = text.replace("\r\n", "\n").replace("\u3000", " ")
    return re.sub(r"[ \t]+", " ", text).strip()


def main() -> None:
    raw = open(SRC, encoding="utf-8").read()
    blocks = re.split(r"\n(?=第[一二三四五六七八九十百]+章)", raw)
    chapters = []
    for block in blocks:
        lines = [l.strip() for l in block.split("\n")]
        lines = [l for l in lines if l]
        if not lines:
            continue
        chapters.append((lines[0], lines[1:]))
    assert len(chapters) == 30, f"期望 30 章，实际 {len(chapters)}"

    os.makedirs(OUT, exist_ok=True)
    os.makedirs(IDX, exist_ok=True)

    index = []
    for vi, (title, range_text, epigraph) in enumerate(VOLUMES):
        sections = []
        for ci in range(5):
            src_title, paras = chapters[vi * 5 + ci]
            sections.append({
                "title": src_title,
                "paras": [clean(p) for p in paras],
            })
        # 卷末固定标注
        sections[-1]["paras"].append("（未完待续）")

        ch = {
            "id": f"ch{vi + 1:02d}",
            "index": vi,
            "title": title,
            "subtitle": range_text,
            "bg": f"images/bg_ch{vi + 1:02d}.jpg",
            "finished": False,
            "epigraph": epigraph,
            "sections": sections,
            "charCount": sum(len(p) for s in sections for p in s["paras"]),
        }
        path = os.path.join(OUT, f"ch{vi + 1:02d}.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(ch, f, ensure_ascii=False, indent=1)
        index.append({
            "id": ch["id"],
            "title": ch["title"],
            "subtitle": ch["subtitle"],
            "chars": ch["charCount"],
            "file": f"story/ch{vi + 1:02d}.json",
        })
        print(f"{ch['title']}  {ch['charCount']} 字  {len(sections)} 节")

    with open(os.path.join(IDX, "story.json"), "w", encoding="utf-8") as f:
        json.dump({"chapters": index}, f, ensure_ascii=False, indent=1)

    total = sum(i["chars"] for i in index)
    print(f"总计 {total} 字")


if __name__ == "__main__":
    main()

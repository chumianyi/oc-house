#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成 10 个跑酷关卡：难度梯度上升，且所有间隙都在跳跃能力之内。

跳跃能力：v0=770, g=2250 → 最高 131px，滞空 0.68s，水平最远 226px。
关卡约束：间隙 <= 145px，台阶高差 <= 92px，尖刺两侧留 >= 150px 起跳区。
"""
import json
import os
import random

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PACK = os.path.join(ROOT, 'pack')

OUT = os.path.join(PACK, 'levels')
IDX = os.path.join(PACK, 'index')

GROUND_Y = 430.0
SKIES = [
    ("#2E3A52", "#E9B48A"),
    ("#27384A", "#D9A882"),
    ("#3A3050", "#E7A8A0"),
    ("#22303C", "#C9A98A"),
    ("#2B2A3E", "#B99BC4"),
    ("#1F2A38", "#9FB6C4"),
    ("#33302B", "#D8B48C"),
    ("#2A2F3A", "#A9B6A0"),
    ("#3B2B2E", "#E0A08A"),
    ("#1B1E2A", "#8FA0C0"),
]

LEVEL_NAMES = [
    "纸上走廊",
    "倾斜的画框",
    "掉色的台阶",
    "三只手的工坊",
    "废稿塔底层",
    "裂缝之上",
    "新街区的屋顶",
    "未干的颜料",
    "没有名字的桥",
    "最后一扇门",
]


def build(index: int) -> dict:
    rnd = random.Random(20261201 + index)
    difficulty = index + 1
    gap_base = 66 + index * 8          # 66 → 138
    seg_min = max(200, 340 - index * 14)
    seg_max = max(260, 430 - index * 16)
    float_chance = 0.15 + index * 0.07
    hazard_count = [0, 0, 1, 1, 2, 3, 3, 4, 5, 6][index]

    platforms = []
    hazards = []
    coins = []
    x = 0.0

    # 出生平台
    platforms.append({"x": 0, "y": GROUND_Y, "w": 320, "h": 90})
    x = 320.0

    segments = 5 + index
    for i in range(segments):
        gap = gap_base + rnd.randint(-14, 16)
        gap = min(gap, 145)
        gap_start = x
        gap_end = gap_start + gap

        # 大间隙上放一块浮台，保证可达
        if gap > 96 and rnd.random() < 0.85:
            fw = rnd.randint(76, 104)
            fx = gap_start + (gap - fw) / 2
            fy = GROUND_Y - rnd.choice([62, 76, 88])
            platforms.append({"x": round(fx, 1), "y": fy, "w": fw, "h": 26})
            coins.append({"x": round(fx + fw / 2, 1), "y": round(fy - 46, 1)})
        elif gap > 70 and rnd.random() < float_chance:
            fw = rnd.randint(70, 96)
            fx = gap_start + (gap - fw) / 2
            fy = GROUND_Y - rnd.choice([54, 68, 80])
            platforms.append({"x": round(fx, 1), "y": fy, "w": fw, "h": 24})
            coins.append({"x": round(fx + fw / 2, 1), "y": round(fy - 44, 1)})

        # 金币弧线
        if rnd.random() < 0.75:
            for k in range(3):
                coins.append({
                    "x": round(gap_start + gap * (0.25 + k * 0.25), 1),
                    "y": round(GROUND_Y - 70 - (k == 1 and 26 or 12), 1),
                })

        x = gap_end
        # 每三段留一段长地面，用来放尖刺（保证两侧有起跳距离）
        if i % 3 == 1:
            seg_w = rnd.randint(430, 500)
        else:
            seg_w = rnd.randint(seg_min, seg_max)
        # 后半段加入抬高的台阶
        if i > 2 and rnd.random() < 0.45:
            step_h = rnd.choice([46, 62, 78])
            step_w = rnd.randint(90, 140)
            platforms.append({"x": round(x, 1), "y": GROUND_Y - step_h, "w": step_w, "h": 30})
            coins.append({"x": round(x + step_w / 2, 1), "y": round(GROUND_Y - step_h - 42, 1)})
            # 台阶下方仍是地面
            platforms.append({"x": round(x, 1), "y": GROUND_Y, "w": seg_w, "h": 90})
        else:
            platforms.append({"x": round(x, 1), "y": GROUND_Y, "w": seg_w, "h": 90})
        x += seg_w

    # 终点平台
    platforms.append({"x": round(x, 1), "y": GROUND_Y, "w": 380, "h": 90})
    door_x = x + 190
    x += 380

    # 尖刺：只放在足够长的地面段上，且两侧留出起跳距离
    sw = min(44 + index * 2, 66)
    candidates = [
        p for p in platforms
        if p["h"] >= 80 and p["w"] >= 340 + sw and p["y"] == GROUND_Y and p["x"] > 330
    ]
    rnd.shuffle(candidates)
    for p in candidates[:hazard_count]:
        sx = p["x"] + 170
        hazards.append({"x": round(sx, 1), "y": GROUND_Y - 26, "w": sw, "h": 26})
        coins.append({"x": round(sx + sw / 2, 1), "y": round(GROUND_Y - 96, 1)})

    # 校验：可达性
    for p in platforms:
        assert p["w"] > 40
    door = {"x": round(door_x, 1), "y": GROUND_Y - 152, "w": 88, "h": 152}
    sky = SKIES[index]

    return {
        "id": f"lv{index + 1:02d}",
        "index": index + 1,
        "name": f"第{index + 1}关 · {LEVEL_NAMES[index]}",
        "difficulty": difficulty,
        "length": round(x, 1),
        "groundY": GROUND_Y,
        "spawnX": 90.0,
        "bg": f"images/bg_parkour_{(index % 3) + 1}.jpg",
        "skyTop": sky[0],
        "skyBottom": sky[1],
        "platforms": platforms,
        "hazards": hazards,
        "coins": coins,
        "door": door,
    }


def validate(level: dict) -> None:
    """检查连续落脚点之间的间隙是否在跳跃能力内。"""
    plats = sorted(
        [p for p in level["platforms"] if p["y"] <= level["groundY"] + 1],
        key=lambda p: p["x"],
    )
    reach = 226
    max_up = 131
    for a, b in zip(plats, plats[1:]):
        gap = b["x"] - (a["x"] + a["w"])
        if gap <= 0:
            continue
        rise = a["y"] - b["y"]  # 正数表示向上跳
        # 允许的间隙随高差收缩
        allowance = reach - max(0, rise) * 0.9
        if gap > allowance + 24:
            raise AssertionError(
                f'{level["id"]} 间隙过大 gap={gap:.0f} rise={rise:.0f} allowance={allowance:.0f}'
            )
        if rise > max_up:
            raise AssertionError(f'{level["id"]} 抬升过高 rise={rise:.0f}')
    # 尖刺两侧留白
    for h in level["hazards"]:
        ok = False
        for p in level["platforms"]:
            if p["y"] == level["groundY"] and p["x"] <= h["x"] and p["x"] + p["w"] >= h["x"] + h["w"]:
                if h["x"] - p["x"] >= 120 and (p["x"] + p["w"]) - (h["x"] + h["w"]) >= 120:
                    ok = True
        if not ok:
            raise AssertionError(f'{level["id"]} 尖刺位置不安全')


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(IDX, exist_ok=True)
    index = []
    for i in range(10):
        level = build(i)
        validate(level)
        with open(os.path.join(OUT, f"lv{i + 1:02d}.json"), "w", encoding="utf-8") as f:
            json.dump(level, f, ensure_ascii=False, indent=1)
        index.append({
            "id": level["id"],
            "name": level["name"],
            "difficulty": level["difficulty"],
            "length": level["length"],
        })
        print(f'{level["id"]} {level["name"]}  平台{len(level["platforms"])} '
              f'尖刺{len(level["hazards"])} 金币{len(level["coins"])} 长度{level["length"]:.0f}')
    with open(os.path.join(IDX, "levels.json"), "w", encoding="utf-8") as f:
        json.dump({"levels": index}, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()

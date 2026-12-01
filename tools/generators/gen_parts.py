#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成 400 件可换装部件 + 骨骼索引。

每件部件 = 造型（style，决定几何）+ 材质（palette，决定颜色）+ 参数（params，微调）。
这样 400 件部件共享同一套 2D 骨骼管线，却不会看起来一样。
"""
import hashlib
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PACK = os.path.join(ROOT, 'pack')

OUT = os.path.join(PACK, 'index')

SKIN = {
    "冷白": ["#F6E3D8", "#FFF2E9", "#DCC0B2"],
    "暖瓷": ["#F2D6C3", "#FDEADB", "#D6B29B"],
    "蜜色": ["#E8C09F", "#F7DCC0", "#C79C7C"],
    "小麦": ["#D9A87F", "#EFC9A5", "#B3855E"],
    "焦糖": ["#C08B63", "#DCAA82", "#96653F"],
    "深棕": ["#8E5F42", "#AE7C5C", "#68422B"],
    "橄榄": ["#CFA98A", "#E7C7AB", "#A5825F"],
    "月光": ["#EFDFD4", "#FCF0E7", "#CDB7AA"],
    "玫瑰": ["#EBC3B3", "#F9DDD0", "#C99B8A"],
}

HAIR = {
    "墨黑": ["#241E1C", "#453833", "#14100F"],
    "深栗": ["#4A2E24", "#71473A", "#2C1A14"],
    "亚麻棕": ["#6B4B33", "#96704F", "#452D1E"],
    "蜂蜜金": ["#A87A3E", "#D3A868", "#7A5427"],
    "雾粉": ["#C08484", "#DFA8A8", "#8E5C5C"],
    "灰蓝": ["#55677A", "#7C90A4", "#37444F"],
    "薄荷": ["#5F8570", "#8BAE97", "#3C5A49"],
    "酒红": ["#6E2C34", "#94454E", "#481A20"],
    "银白": ["#B9B4AE", "#DDD8D2", "#8C8680"],
    "紫罗兰": ["#6A5578", "#927BA0", "#453451"],
    "奶茶": ["#8A7059", "#B4967B", "#5E4A3A"],
    "青灰": ["#4E5D5B", "#748583", "#333E3C"],
}

EYE = {
    "琥珀": ["#B5762A", "#E0A951", "#7A4A15"],
    "灰蓝": ["#4F6E8A", "#86A8C2", "#33485C"],
    "森林": ["#4A7355", "#7FA383", "#2C4A36"],
    "紫晶": ["#6A4E82", "#9C7CB4", "#432E56"],
    "樱红": ["#9C4C4C", "#C78080", "#6A2C2C"],
    "金褐": ["#7A5A32", "#A98552", "#4C3620"],
}

LIP = {
    "樱粉": ["#D98F8F", "#F0B6B3", "#A96262"],
    "珊瑚": ["#E08573", "#F4A995", "#B25A4C"],
    "豆沙": ["#B4726E", "#D19A96", "#874C49"],
    "玫瑰": ["#C0677A", "#DE93A3", "#8E4553"],
    "蜜桃": ["#E39C86", "#F6C0AC", "#B56F5C"],
    "砖红": ["#A9503F", "#C87764", "#7A3327"],
}

CLOTH = {
    "雾霭蓝": ["#5A6B82", "#8395AC", "#3B4859"],
    "陶土": ["#A85A46", "#C98068", "#753A2C"],
    "松林": ["#4F6B54", "#7A947E", "#334634"],
    "燕麦": ["#C7B49A", "#E2D4BE", "#9A8770"],
    "暗紫": ["#5A4A6B", "#81709A", "#3A2E47"],
    "焦糖": ["#96602F", "#BC8047", "#6B421C"],
    "靛青": ["#3E5A6B", "#65818F", "#273B47"],
    "樱粉": ["#C98C93", "#E5B0B6", "#996167"],
    "墨绿": ["#33443B", "#586B5E", "#1F2A24"],
    "米白": ["#D9CEC0", "#F0E8DC", "#B0A392"],
}

SHOE = {
    "黑茶": ["#3B3330", "#5C514C", "#231D1B"],
    "栗棕": ["#6B4A33", "#8F6A4C", "#452C1D"],
    "米白": ["#DDD5C8", "#F3ECE0", "#B0A696"],
    "藏青": ["#33465E", "#556B84", "#1F2C3C"],
    "酒红": ["#6B3038", "#8E4852", "#451B21"],
    "橄榄": ["#4E5540", "#727B5F", "#333827"],
    "奶茶": ["#A08871", "#BFA791", "#75604C"],
    "银灰": ["#9B9B9B", "#C2C2C2", "#707070"],
}

HAIR_STYLES = [
    ("bob", "齐肩内扣"),
    ("long_straight", "长直发"),
    ("twintails", "双马尾"),
    ("ponytail", "高马尾"),
    ("bun", "丸子头"),
    ("short_messy", "蓬松短发"),
    ("hime", "姬发式"),
    ("wavy_long", "长卷发"),
    ("braid", "侧编发"),
    ("pixie", "精灵短发"),
]

EYE_STYLES = [
    ("round", "圆眼"),
    ("almond", "杏眼"),
    ("cat", "猫眼"),
    ("droopy", "垂眼"),
    ("sharp", "锐眼"),
    ("sleepy", "睡眼"),
    ("star", "星眸"),
    ("gentle", "温柔眼"),
]

MOUTH_STYLES = [
    ("smile", "微笑"),
    ("soft", "浅笑"),
    ("open", "开怀"),
    ("pout", "嘟嘴"),
    ("neutral", "平静"),
    ("cat", "猫嘴"),
]

EAR_STYLES = [
    ("human", "人耳"),
    ("elf", "精灵耳"),
    ("cat", "猫耳"),
    ("bunny", "兔耳"),
]

FACE_STYLES = [
    ("oval", "鹅蛋脸"),
    ("round", "圆脸"),
    ("sharp", "锐脸"),
    ("soft", "柔脸"),
]

BODY_STYLES = [
    ("slim", "纤细体型"),
    ("average", "标准体型"),
    ("tall", "高挑体型"),
    ("petite", "娇小体型"),
]

OUTFIT_STYLES = [
    ("dress", "连衣裙"),
    ("coat", "长外套"),
    ("hoodie", "连帽卫衣"),
    ("suit", "西装套装"),
    ("robe", "长袍"),
    ("overall", "背带套装"),
]

TOP_STYLES = [
    ("shirt", "衬衫"),
    ("sweater", "针织衫"),
    ("blouse", "雪纺衫"),
    ("jacket", "夹克"),
    ("vest", "马甲"),
    ("tee", "T恤"),
]

BOTTOM_STYLES = [
    ("pants", "长裤"),
    ("skirt", "半身裙"),
    ("pleated", "百褶裙"),
    ("shorts", "短裤"),
    ("wide", "阔腿裤"),
]

SHOE_STYLES = [
    ("boots", "长靴"),
    ("sneakers", "运动鞋"),
    ("mary", "玛丽珍"),
    ("loafers", "乐福鞋"),
    ("sandals", "凉鞋"),
]

TAGS = {
    "bob": ["短发", "内扣", "日常"],
    "long_straight": ["长发", "直发", "清冷"],
    "twintails": ["双马尾", "可爱", "活泼"],
    "ponytail": ["马尾", "利落", "运动"],
    "bun": ["丸子头", "温柔", "居家"],
    "short_messy": ["短发", "蓬松", "随性"],
    "hime": ["姬发", "古典", "端正"],
    "wavy_long": ["长发", "卷发", "浪漫"],
    "braid": ["编发", "侧发", "文静"],
    "pixie": ["超短发", "精灵", "帅气"],
}


def stable_hash(text: str) -> int:
    return int(hashlib.sha256(text.encode("utf-8")).hexdigest()[:8], 16)


def make_id(cat: str, index: int) -> str:
    prefix = {
        "outfit": "out",
        "top": "top",
        "bottom": "btm",
        "shoes": "sho",
        "hair": "hair",
        "eyes": "eye",
        "mouth": "mou",
        "ears": "ear",
        "face": "fac",
        "body": "bod",
    }[cat]
    return f"{prefix}_{index:04d}"


def rarity(key: str) -> int:
    return 1 + stable_hash(key) % 4


def build_category(cat, styles, palettes, count, extra_params):
    items = []
    used = set()
    si = 0
    pi = 0
    while len(items) < count:
        style_key, style_name = styles[si % len(styles)]
        pal_name = list(palettes.keys())[pi % len(palettes)]
        palette = palettes[pal_name]
        name = f"{pal_name}·{style_name}"
        if name not in used:
            used.add(name)
            idx = len(items)
            params = extra_params(style_key, idx)
            items.append({
                "id": make_id(cat, idx),
                "cat": cat,
                "name": name,
                "style": style_key,
                "palette": palette,
                "tags": [style_name, pal_name] + TAGS.get(style_key, []),
                "params": params,
                "rarity": rarity(f"{cat}-{name}"),
            })
        si += 1
        if si % len(styles) == 0:
            pi += 1
    return items


def hair_params(style, idx):
    return {
        "bangs": idx % 4,
        "volume": round(0.92 + (idx % 5) * 0.04, 2),
        "length": round(0.88 + (idx % 3) * 0.08, 2),
    }


def eye_params(style, idx):
    return {
        "iris": round(0.92 + (idx % 4) * 0.05, 2),
        "blush": round(0.45 + (idx % 5) * 0.12, 2),
    }


def mouth_params(style, idx):
    return {"curve": round(0.9 + (idx % 3) * 0.08, 2)}


def ear_params(style, idx):
    return {"tilt": (idx % 3) - 1}


def face_params(style, idx):
    base = {
        "width": round(0.96 + (idx % 3) * 0.03, 2),
        "cheek": round((idx % 4) * 0.12, 2),
    }
    if style == "round":
        base["height"] = 0.2
        base["chin"] = 0.4
    elif style == "sharp":
        base["width"] = round(0.94 + (idx % 2) * 0.03, 2)
        base["chin"] = -0.5
    elif style == "soft":
        base["cheek"] = 0.4
        base["chin"] = 0.2
    return base


def body_params(style, idx):
    presets = {
        "slim": {"shoulder": 0.92, "hip": 0.94, "legLength": 1.02, "legWidth": 0.92},
        "average": {"shoulder": 1.0, "hip": 1.0, "legLength": 1.0, "legWidth": 1.0},
        "tall": {"shoulder": 1.04, "hip": 1.02, "legLength": 1.06, "legWidth": 1.02},
        "petite": {"shoulder": 0.94, "hip": 0.98, "legLength": 0.94, "legWidth": 0.98},
    }[style]
    presets = dict(presets)
    presets["shoulder"] = round(presets["shoulder"] * (0.98 + (idx % 3) * 0.02), 2)
    return presets


def cloth_params(style, idx):
    params = {"sleeve": [1, 1, 0.5, 0][idx % 4]}
    if style in ("coat", "jacket"):
        params["collar"] = 1
    return params


def bottom_params(style, idx):
    return {"length": round(0.94 + (idx % 3) * 0.05, 2)}


def shoe_params(style, idx):
    return {"heel": [0, 1, 2][idx % 3]}


def main() -> None:
    parts = []
    parts += build_category("outfit", OUTFIT_STYLES, CLOTH, 28, cloth_params)
    parts += build_category("top", TOP_STYLES, CLOTH, 56, cloth_params)
    parts += build_category("bottom", BOTTOM_STYLES, CLOTH, 44, bottom_params)
    parts += build_category("shoes", SHOE_STYLES, SHOE, 32, shoe_params)
    parts += build_category("hair", HAIR_STYLES, HAIR, 64, hair_params)
    parts += build_category("eyes", EYE_STYLES, EYE, 48, eye_params)
    parts += build_category("mouth", MOUTH_STYLES, LIP, 32, mouth_params)
    parts += build_category("ears", EAR_STYLES, SKIN, 28, ear_params)
    parts += build_category("face", FACE_STYLES, SKIN, 32, face_params)
    parts += build_category("body", BODY_STYLES, SKIN, 36, body_params)

    assert len(parts) == 400, len(parts)

    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "parts.json"), "w", encoding="utf-8") as f:
        json.dump({"version": 1, "count": len(parts), "parts": parts}, f,
                  ensure_ascii=False, separators=(",", ":"))

    skeleton = {
        "version": "1",
        "width": 360,
        "height": 600,
        "bones": [
            {"name": "hips", "parent": None, "x": 180, "y": 292, "rest": 0},
            {"name": "chest", "parent": "hips", "x": 180, "y": 214, "rest": 0},
            {"name": "neck", "parent": "chest", "x": 180, "y": 152, "rest": 0},
            {"name": "head", "parent": "neck", "x": 180, "y": 148, "rest": 0},
            {"name": "shoulder_l", "parent": "chest", "x": 128, "y": 168, "length": 94, "rest": 0},
            {"name": "elbow_l", "parent": "shoulder_l", "x": 118, "y": 258, "length": 80, "rest": 0},
            {"name": "shoulder_r", "parent": "chest", "x": 232, "y": 168, "length": 94, "rest": 0},
            {"name": "elbow_r", "parent": "shoulder_r", "x": 242, "y": 258, "length": 80, "rest": 0},
            {"name": "thigh_l", "parent": "hips", "x": 156, "y": 300, "length": 100, "rest": 0},
            {"name": "shin_l", "parent": "thigh_l", "x": 153, "y": 400, "length": 108, "rest": 0},
            {"name": "thigh_r", "parent": "hips", "x": 204, "y": 300, "length": 100, "rest": 0},
            {"name": "shin_r", "parent": "thigh_r", "x": 207, "y": 400, "length": 108, "rest": 0},
            {"name": "hair_back", "parent": "head", "x": 180, "y": 60, "rest": 0},
            {"name": "hair_front", "parent": "head", "x": 180, "y": 52, "rest": 0},
        ],
        "bindings": {
            "hair": "hair_back",
            "eyes": "head",
            "mouth": "head",
            "ears": "head",
            "face": "head",
            "outfit": "chest",
            "top": "chest",
            "bottom": "hips",
            "shoes": "shin_l",
            "body": "hips",
        },
        "animations": {
            "idle": {"duration": 4.0, "loop": True, "breath": 1.55, "sway": 0.62},
            "run": {"duration": 0.63, "loop": True, "cycle": 10.0},
            "jump": {"duration": 1.0, "loop": True, "float": 3.2},
        },
    }
    with open(os.path.join(OUT, "skeleton.json"), "w", encoding="utf-8") as f:
        json.dump(skeleton, f, ensure_ascii=False, indent=1)

    stats = {}
    for p in parts:
        stats[p["cat"]] = stats.get(p["cat"], 0) + 1
    print("部件统计:", stats, "总计", len(parts))
    print("parts.json", os.path.getsize(os.path.join(OUT, "parts.json")), "bytes")


if __name__ == "__main__":
    main()

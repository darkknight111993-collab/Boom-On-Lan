"""Export a comprehensive item master JSON table combining:
1. IDA-verified ItemTypeID -> GroupID / GroupSlot rules (ca_unpacked.exe.i64:
   sub_8C0D40 @ 0x8c0d40, sub_894C96 @ 0x894c96, sub_894C22 @ 0x894c22,
   sub_8BBFE8 @ 0x8bbfe8).
2. Client/data/shop_catalog.json (1,535 shop/equippable items).
3. Client/Assets/fx/Item/* (uncatalogued Group 7 / Bomber8..15 / etc. assets).

Output: docs/item_master_table.json
"""

import argparse
import io
import json
import os
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CATALOG_PATH = ROOT / "Client" / "data" / "shop_catalog.json"
FX_ITEM_DIR = ROOT / "Client" / "Assets" / "fx" / "Item"
OUT_PATH = ROOT / "docs" / "item_master_table.json"

IDDX_FALLBACK = {
    "AvatarDeco/A06_20_0007_0LayerAdjust": "IDDX/A06_20_0007/entry_00",
    "AvatarDeco/A06_20_0007_0LayerStatic": "IDDX/A06_20_0007/entry_01",
    "AvatarDeco/A06_20_0007_1LayerAdjust": "IDDX/A06_20_0007/entry_02",
    "AvatarDeco/A06_20_0007_1LayerStatic": "IDDX/A06_20_0007/entry_03",
    "AvatarDeco/A06_30_0004_0LayerStatic": "IDDX/A06_30_0004/entry_00",
    "AvatarDeco/A06_30_0004_1LayerStatic": "IDDX/A06_30_0004/entry_01",
    "AvatarDeco/A06_41_0002_0LayerAdjust": "IDDX/A06_41_0002/entry_00",
    "AvatarDeco/A06_41_0002_0LayerStatic": "IDDX/A06_41_0002/entry_01",
    "AvatarDeco/A06_41_0002_1LayerAdjust": "IDDX/A06_41_0002/entry_02",
    "AvatarDeco/A06_41_0002_1LayerStatic": "IDDX/A06_41_0002/entry_03",
    "AvatarDeco/A06_50_0002_0LayerStatic": "IDDX/A06_50_0002/entry_00",
    "AvatarDeco/A06_50_0002_1LayerStatic": "IDDX/A06_50_0002/entry_01",
    "Icon/A06_10_0001icon": "IDDX/IconA06_10_0001icon/entry_00",
    "Icon/A10_10_0001icon": "IDDX/IconA10_10_0001icon/entry_00",
}

# Verified from sub_8C0D40 (0x8c0d40)
ITEM_TYPE_GROUPS = [
    {"ItemTypeID": 1, "GroupID": 8, "GroupName": "MatchConsumable", "IconFormat": "Item/* (raw)", "IDA": "0x8c0d6b"},
    {"ItemTypeID": 2, "GroupID": 7, "GroupName": "AccountPrivilege", "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d67",
     "KnownItems": ["Item/RoomTicket", "Item/SuperChief", "Item/BanReflex", "Item/NiddlePlus", "Item/ResurrectionTicket", "Item/RescueCoinPlus"]},
    {"ItemTypeID": 3, "GroupID": 8, "GroupName": "MatchConsumable", "IconFormat": "Icon/Emotion_%c%03dIcon", "IDA": "0x8c0d6b"},
    {"ItemTypeID": 4, "GroupID": 9, "GroupName": "CosmeticSingle", "GroupSlot": 0, "IconFormat": "Icon/%sicon", "IDA": "0x8c0d6f"},
    {"ItemTypeID": 5, "GroupID": 9, "GroupName": "CosmeticSingle", "GroupSlot": 1, "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d6f"},
    {"ItemTypeID": 6, "GroupID": 9, "GroupName": "CosmeticSingle", "GroupSlot": 2, "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d6f"},
    {"ItemTypeID": 7, "GroupID": 0, "GroupName": "LegacySingle_0x894C22", "GroupSlot": 13, "IconFormat": "empty (0x8bc030)", "IDA": "0x894c46"},
    {"ItemTypeID": 8, "GroupID": 0, "GroupName": "LegacySingle_0x894C22", "GroupSlot": 14, "IconFormat": "empty (0x8bc030)", "IDA": "0x894c7d"},
    {"ItemTypeID": 9, "GroupID": 7, "GroupName": "AccountPrivilege", "IconFormat": "empty (0x8bc030)", "IDA": "0x8c0d67",
     "KnownItems": ["Item/Premium"]},
    {"ItemTypeID": 10, "GroupID": 9, "GroupName": "CosmeticSingle", "GroupSlot": "3+a2", "IconFormat": "Icon/%sIcon", "IDA": "0x8c0d6f"},
    {"ItemTypeID": 12, "GroupID": 10, "GroupName": "CharDecoAndFlag", "IconFormat": "Icon/CharDeco_%c%04dIcon", "IDA": "0x8c0d73"},
    {"ItemTypeID": 14, "GroupID": 10, "GroupName": "CharDecoAndFlag", "IconFormat": "Icon/Bomb%03dicon", "IDA": "0x8c0d73"},
    {"ItemTypeID": 16, "GroupID": 6, "GroupName": "CharacterUnlock", "IconFormat": "Item/Bomber%d", "IDA": "0x8c0d63",
     "KnownItems": ["Item/Bomber8", "Item/Bomber9", "Item/Bomber10", "Item/Bomber10_", "Item/Bomber11", "Item/Bomber12", "Item/bomber13", "Item/Bomber14", "Item/Bomber15"]},
    {"ItemTypeID": 18, "GroupID": 9, "GroupName": "CosmeticSingle", "GroupSlot": 15, "IconFormat": "Icon/ItemIDdeco_C%03d", "IDA": "0x8c0d6f"},
    {"ItemTypeID": 19, "GroupID": 5, "GroupName": "AvatarDeco", "IconFormat": "Icon/%sicon", "IDA": "0x8c0d5f"},
    {"ItemTypeID": 20, "GroupID": 7, "GroupName": "AccountPrivilege", "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d67",
     "KnownItems": ["Item/AdvMotionBlur"]},
    {"ItemTypeID": 28, "GroupID": 9, "GroupName": "CosmeticSingle", "GroupSlot": 16, "IconFormat": "Icon/GradeDeco_S%03dicon", "IDA": "0x8c0d6f"},
    {"ItemTypeID": 29, "GroupID": 9, "GroupName": "CosmeticSingle", "GroupSlot": 17, "IconFormat": "Icon/LadderDeco_%c%03dicon", "IDA": "0x8c0d6f"},
    {"ItemTypeID": 33, "GroupID": 7, "GroupName": "AccountPrivilege", "IconFormat": "empty (0x8bc030)", "IDA": "0x8c0d67",
     "KnownItems": ["Item/DoubleLucci", "Item/DoubleExp"]},
    {"ItemTypeID": 36, "GroupID": 7, "GroupName": "AccountPrivilege", "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d67",
     "KnownItems": ["Item/UserTitle"]},
    {"ItemTypeID": 41, "GroupID": 7, "GroupName": "AccountPrivilege", "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d67",
     "KnownItems": ["Item/ItemAvatarCoupon", "Item/ItemPinkTicket"]},
    {"ItemTypeID": 42, "GroupID": 4, "GroupName": "SpecialSlot_4", "GroupSlot": 0, "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d5a"},
    {"ItemTypeID": 57, "GroupID": 4, "GroupName": "SpecialSlot_4", "GroupSlot": -1, "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d5a"},
    {"ItemTypeID": 59, "GroupID": 3, "GroupName": "Pet", "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d77"},
    {"ItemTypeID": 62, "GroupID": 10, "GroupName": "CharDecoAndFlag", "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d73"},
    {"ItemTypeID": 72, "GroupID": 8, "GroupName": "MatchConsumable", "IconFormat": "raw (0x8bc018)", "IDA": "0x8c0d6b"},
]

# Verified from sub_894C96 (0x894c96)
GROUP7_PRIVILEGES = [
    {"item_code": "Item/RoomTicket", "ItemTypeID": 2, "GroupID": 7, "GroupSlot": 0, "name_vn": "Vé tạo phòng", "IDA": "0x894db8"},
    {"item_code": "Item/SuperChief", "ItemTypeID": 2, "GroupID": 7, "GroupSlot": 1, "name_vn": "Siêu chủ phòng", "IDA": "0x894dc9"},
    {"item_code": "Item/BanReflex", "ItemTypeID": 2, "GroupID": 7, "GroupSlot": 2, "name_vn": "Chống đá phòng", "IDA": "0x894ddd"},
    {"item_code": "Item/DoubleLucci", "ItemTypeID": 33, "GroupID": 7, "GroupSlot": 3, "name_vn": "Nhân đôi Lucci", "IDA": "0x894d42"},
    {"item_code": "Item/DoubleExp", "ItemTypeID": 33, "GroupID": 7, "GroupSlot": 4, "name_vn": "Nhân đôi EXP", "IDA": "0x894d65"},
    {"item_code": "Item/AdvMotionBlur", "ItemTypeID": 20, "GroupID": 7, "GroupSlot": 5, "name_vn": "Bóng mờ cao cấp", "IDA": "0x894d81"},
    {"item_code": "Item/Premium", "ItemTypeID": 9, "GroupID": 7, "GroupSlot": 6, "name_vn": "Thẻ Premium / VIP", "IDA": "0x894d9c"},
    {"item_code": "Item/NiddlePlus", "ItemTypeID": 2, "GroupID": 7, "GroupSlot": 7, "name_vn": "Kim siêu cấp", "IDA": "0x894df3"},
    {"item_code": "Item/ResurrectionTicket", "ItemTypeID": 2, "GroupID": 7, "GroupSlot": 8, "name_vn": "Vé hồi sinh", "IDA": "0x894e08"},
    {"item_code": "Item/UserTitle", "ItemTypeID": 36, "GroupID": 7, "GroupSlot": 9, "name_vn": "Danh hiệu người chơi", "IDA": "0x894d1c"},
    {"item_code": "Item/RescueCoinPlus", "ItemTypeID": 2, "GroupID": 7, "GroupSlot": 10, "name_vn": "Xu cứu trợ", "IDA": "0x894e1d"},
    {"item_code": "Item/ItemAvatarCoupon", "ItemTypeID": 41, "GroupID": 7, "GroupSlot": 11, "name_vn": "Phiếu đổi Avatar", "IDA": "0x894cda"},
    {"item_code": "Item/ItemPinkTicket", "ItemTypeID": 41, "GroupID": 7, "GroupSlot": 12, "name_vn": "Vé Hồng", "IDA": "0x894cfd"},
]

SLOT_TYPE_TO_IDA = {
    "hat": (19, 5, "AvatarDeco", 1),
    "face": (19, 5, "AvatarDeco", 2),
    "upper": (19, 5, "AvatarDeco", 3),
    "pants": (19, 5, "AvatarDeco", 4),
    "back": (19, 5, "AvatarDeco", 5),
    "shoes": (19, 5, "AvatarDeco", 6),
    "set_21": (19, 5, "AvatarDeco", 10),
    "cloth": (19, 5, "AvatarDeco", 11),
    "full_set": (19, 5, "AvatarDeco", 12),
    "char_deco": (12, 10, "CharDecoAndFlag", None),
    "bomb_skin": (28, 9, "CosmeticSingle", 16),
    "id_deco": (18, 9, "CosmeticSingle", 15),
    "character": (16, 6, "CharacterUnlock", None),
    "consumable": (1, 8, "MatchConsumable", None),
}


def resolve_sprite_dir(sp: str) -> Path:
    assets = ROOT / "Client" / "Assets"
    if sp in IDDX_FALLBACK:
        return assets / "charte" / IDDX_FALLBACK[sp]
    for prefix, sub in [("charte/", "charte"), ("emote/", "emote"), ("fxasset/", "fxasset"), ("fx/", "fx")]:
        if sp.startswith(prefix):
            return assets / sub / sp[len(prefix):]
    if sp.startswith(("BombDeco/", "AvatarDeco/", "CharDeco/")):
        return assets / "charte" / sp
    if sp.startswith(("IDDeco/", "Fanfare/")):
        return assets / "emote" / sp
    for sub in ("charte", "emote", "fx"):
        p = assets / sub / sp
        if (p / "sprite.json").is_file():
            return p
    return assets / "fx" / sp


def find_icon_png(icon_str: str, sprite_str: str) -> str | None:
    candidates = []
    for sp in (icon_str, sprite_str):
        if sp:
            candidates.append(sp)
            if sp.startswith("CharDeco/"):
                name = sp.split("/")[-1]
                candidates.extend([f"Icon/{name}icon", f"CharDeco/{name}icon", f"CharDeco/{name}Down"])
    for sp in candidates:
        dr = resolve_sprite_dir(sp)
        sj = dr / "sprite.json"
        if sj.is_file():
            try:
                meta = json.loads(sj.read_text(encoding="utf-8"))
                for fr in meta.get("frames", []):
                    f = fr.get("file")
                    if f and (dr / f).is_file():
                        return str((dr / f).relative_to(ROOT)).replace("\\", "/")
            except Exception:
                pass
        for sub in ("frames", "images"):
            sd = dr / sub
            if sd.is_dir():
                pngs = sorted(p for p in sd.iterdir() if p.suffix.lower() == ".png")
                if pngs:
                    return str(pngs[0].relative_to(ROOT)).replace("\\", "/")
    return None


def main() -> None:
    catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    rows = []
    seen_codes = set()

    # 1. All items from shop_catalog.json
    for x in catalog:
        st = x.get("slot_type", "")
        it_id, grp_id, grp_name, grp_slot = SLOT_TYPE_TO_IDA.get(st, (None, None, None, None))
        icon_path = find_icon_png(x.get("icon", ""), x.get("sprite", ""))
        code = x.get("item_code", "")
        if code:
            seen_codes.add(code.lower())
        rows.append({
            "id": x.get("id", ""),
            "item_code": code,
            "name_vn": x.get("name_vn", ""),
            "ItemTypeID": it_id,
            "GroupID": grp_id,
            "GroupName": grp_name,
            "GroupSlot": grp_slot,
            "tab": x.get("tab", ""),
            "sub_tab": x.get("sub_tab", ""),
            "slot_type": st,
            "currency": x.get("currency", ""),
            "price": x.get("price", 0),
            "charges": x.get("charges", 1),
            "badge": x.get("badge", ""),
            "sprite": x.get("sprite", ""),
            "icon": x.get("icon", ""),
            "icon_png_path": icon_path,
            "match_item_type": x.get("item_type"),
            "trap_type": x.get("trap_type"),
            "in_shop_catalog": True,
            "source": "shop_catalog",
        })

    # 2. IDA Group 7 AccountPrivilege items (and matching fx/Item/* folders)
    fx_folders = {p.name.lower(): p.name for p in FX_ITEM_DIR.iterdir() if p.is_dir()}
    for g7 in GROUP7_PRIVILEGES:
        prefix = g7["item_code"].split("/", 1)[1].lower()
        matched_dirs = [orig for low, orig in sorted(fx_folders.items()) if low.startswith(prefix)]
        if not matched_dirs:
            matched_dirs = [g7["item_code"].split("/", 1)[1]]
        for dname in matched_dirs:
            code = f"Item/{dname}"
            if code.lower() in seen_codes:
                continue
            seen_codes.add(code.lower())
            icon_path = find_icon_png(code, code)
            rows.append({
                "id": f"priv_{dname.lower()}",
                "item_code": code,
                "name_vn": g7["name_vn"] + (f" ({dname})" if dname.lower() != prefix else ""),
                "ItemTypeID": g7["ItemTypeID"],
                "GroupID": g7["GroupID"],
                "GroupName": "AccountPrivilege",
                "GroupSlot": g7["GroupSlot"],
                "tab": None,
                "sub_tab": None,
                "slot_type": "privilege",
                "currency": None,
                "price": None,
                "charges": None,
                "badge": None,
                "sprite": code,
                "icon": code,
                "icon_png_path": icon_path,
                "match_item_type": None,
                "trap_type": None,
                "in_shop_catalog": False,
                "source": f"ida_group7 ({g7['IDA']})",
            })

    # 3. Remaining uncatalogued Client/Assets/fx/Item/* folders (incl. Bomber8..15)
    for low, orig in sorted(fx_folders.items()):
        code = f"Item/{orig}"
        if code.lower() in seen_codes:
            continue
        seen_codes.add(code.lower())
        icon_path = find_icon_png(code, code)
        is_bomber = low.startswith("bomber")
        rows.append({
            "id": f"fx_{low}",
            "item_code": code,
            "name_vn": "",
            "ItemTypeID": 16 if is_bomber else None,
            "GroupID": 6 if is_bomber else None,
            "GroupName": "CharacterUnlock" if is_bomber else "FxItemAsset",
            "GroupSlot": None,
            "tab": None,
            "sub_tab": None,
            "slot_type": "character" if is_bomber else None,
            "currency": None,
            "price": None,
            "charges": None,
            "badge": None,
            "sprite": code,
            "icon": code,
            "icon_png_path": icon_path,
            "match_item_type": None,
            "trap_type": None,
            "in_shop_catalog": False,
            "source": "assets_fx_item",
        })

    out = {
        "metadata": {
            "generated_at": datetime.now(timezone.utc).isoformat(),
            "total_items": len(rows),
            "shop_catalog_count": sum(1 for r in rows if r["in_shop_catalog"]),
            "uncatalogued_count": sum(1 for r in rows if not r["in_shop_catalog"]),
            "ida_sources": ["sub_8C0D40@0x8c0d40", "sub_894C96@0x894c96", "sub_894C22@0x894c22", "sub_8BBFE8@0x8bbfe8"],
        },
        "item_type_groups": ITEM_TYPE_GROUPS,
        "group7_privileges": GROUP7_PRIVILEGES,
        "items": rows,
    }
    OUT_PATH.write_text(json.dumps(out, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Wrote {OUT_PATH}: total={len(rows)}, catalog={out['metadata']['shop_catalog_count']}, uncatalogued={out['metadata']['uncatalogued_count']}")


def export_docx(json_path: Path = OUT_PATH, docx_path: Path = ROOT / "docs" / "danh_sach_item_shop_trang_bi.docx") -> None:
    from PIL import Image
    from docx import Document
    from docx.shared import Pt, Cm
    from docx.enum.text import WD_ALIGN_PARAGRAPH
    from docx.enum.table import WD_TABLE_ALIGNMENT, WD_ALIGN_VERTICAL

    data = json.loads(json_path.read_text(encoding="utf-8"))
    items = data["items"]
    meta = data["metadata"]

    doc = Document()
    for sec in doc.sections:
        sec.top_margin = Cm(1.0)
        sec.bottom_margin = Cm(1.0)
        sec.left_margin = Cm(1.2)
        sec.right_margin = Cm(1.2)

    doc.add_heading("Danh sách đầy đủ Item (Shop, Đặc quyền, Assets)", level=1)
    p_info = doc.add_paragraph(
        f"Nguồn: docs/item_master_table.json — Tổng cộng: {len(items)} items "
        f"(Shop catalog: {meta['shop_catalog_count']}, Chưa vào catalog: {meta['uncatalogued_count']})"
    )
    p_info.paragraph_format.space_after = Pt(6)

    table = doc.add_table(rows=1, cols=6)
    table.style = "Table Grid"
    table.alignment = WD_TABLE_ALIGNMENT.CENTER

    headers = ["STT", "ItemID", "ItemType / Group", "Ảnh đại diện", "Tên hiện tại", "Mã / Nguồn"]
    col_widths = [Cm(1.0), Cm(3.5), Cm(3.0), Cm(2.0), Cm(5.5), Cm(3.6)]

    hdr_cells = table.rows[0].cells
    for i, h in enumerate(headers):
        hdr_cells[i].text = h
        hdr_cells[i].width = col_widths[i]
        hdr_cells[i].vertical_alignment = WD_ALIGN_VERTICAL.CENTER
        p = hdr_cells[i].paragraphs[0]
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        for r in p.runs:
            r.bold = True
            r.font.size = Pt(9.5)

    img_ok = 0
    img_missing = 0
    thumb_cache: dict[str, bytes] = {}

    for idx, item in enumerate(items, 1):
        row_cells = table.add_row().cells
        for i, w in enumerate(col_widths):
            row_cells[i].width = w
            row_cells[i].vertical_alignment = WD_ALIGN_VERTICAL.CENTER

        row_cells[0].text = str(idx)
        row_cells[0].paragraphs[0].alignment = WD_ALIGN_PARAGRAPH.CENTER
        row_cells[1].text = str(item.get("id", ""))

        it_id = item.get("ItemTypeID")
        grp_id = item.get("GroupID")
        grp_name = item.get("GroupName") or ""
        row_cells[2].text = f"Type {it_id} / G{grp_id} ({grp_name})" if it_id is not None else grp_name

        name_vn = item.get("name_vn") or ""
        code = item.get("item_code", "")
        row_cells[4].text = name_vn if name_vn else f"({code})"
        src = item.get("source", "")
        row_cells[5].text = f"{code}\n[{src}]"

        for ci in (0, 1, 2, 4, 5):
            for p in row_cells[ci].paragraphs:
                for r in p.runs:
                    r.font.size = Pt(8.5)

        png_rel = item.get("icon_png_path")
        png_abs = (ROOT / png_rel) if png_rel else None
        if png_abs and png_abs.is_file():
            key = str(png_abs)
            if key not in thumb_cache:
                im = Image.open(png_abs).convert("RGBA")
                im.thumbnail((44, 44), Image.LANCZOS)
                buf = io.BytesIO()
                im.save(buf, format="PNG", optimize=True)
                thumb_cache[key] = buf.getvalue()
            p_img = row_cells[3].paragraphs[0]
            p_img.alignment = WD_ALIGN_PARAGRAPH.CENTER
            p_img.add_run().add_picture(io.BytesIO(thumb_cache[key]), width=Cm(1.0))
            img_ok += 1
        else:
            row_cells[3].text = "(Không có)"
            row_cells[3].paragraphs[0].alignment = WD_ALIGN_PARAGRAPH.CENTER
            img_missing += 1

    doc.save(docx_path)
    print(f"Saved {docx_path}: {len(items)} items, img_ok={img_ok}, img_missing={img_missing}, size={docx_path.stat().st_size} bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--docx", action="store_true", help="Also export Word document from item_master_table.json")
    args = parser.parse_args()
    main()
    if args.docx:
        export_docx()

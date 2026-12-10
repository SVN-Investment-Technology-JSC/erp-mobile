#!/usr/bin/env python3
"""Sinh assets/chat/emoji_vi.json và assets/chat/stickers.json từ emojibase-data (tiếng Việt).

Dùng: python3 tool/gen_chat_emoji.py <đường dẫn emojibase-data/vi> (mặc định: bản trong ERP-tonghop).
Nhãn dán đọc từ contracts-chat-stickers.ts của web (đối số 2).
"""
import json, sys

BASE = sys.argv[1] if len(sys.argv) > 1 else '/home/tho/ERP-tonghop/node_modules/.pnpm/emojibase-data@18.0.0_emojibase@18.0.0/node_modules/emojibase-data/vi'
MAX_VERSION = 15.1  # Android cũ không vẽ được emoji mới hơn: bỏ để không hiện ô vuông.

GROUPS = [  # (khoá emojibase, mã, tên ngắn)
    (0, 'smileys', 'Mặt cười'), (1, 'people', 'Người'), (3, 'nature', 'Thiên nhiên'), (4, 'food', 'Ăn uống'),
    (5, 'travel', 'Du lịch'), (6, 'activity', 'Hoạt động'), (7, 'objects', 'Đồ vật'), (8, 'symbols', 'Ký hiệu'), (9, 'flags', 'Cờ'),
]

# Nhãn dán lấy từ hợp đồng của web (cùng id, bộ, từ khoá); đổi đường dẫn bằng đối số thứ 2.
STICKER_CONTRACT = sys.argv[2] if len(sys.argv) > 2 else '/home/tho/ERP-tonghop/packages/contracts/chat/src/lib/contracts-chat-stickers.ts'


def main():
    data = json.load(open(BASE + '/data.json', encoding='utf-8'))
    msgs = json.load(open(BASE + '/messages.json', encoding='utf-8'))
    
    out = {'groups': []}
    for gid, key, name in GROUPS:
        items = []
        for e in sorted((x for x in data if x.get('group') == gid and 'order' in x), key=lambda x: x['order']):
            if float(e.get('version', 0)) > MAX_VERSION:
                continue
            row = [e['emoji'], e['label'], '|'.join(e.get('tags', []))]
            skins = [s for s in e.get('skins', []) if isinstance(s.get('tone'), int) and float(s.get('version', 0)) <= MAX_VERSION]
            if len(skins) == 5:
                row.append([s['emoji'] for s in sorted(skins, key=lambda s: s['tone'])])
            items.append(row)
        out['groups'].append({'id': key, 'label': name, 'emoji': items})
    json.dump(out, open('assets/chat/emoji_vi.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))

    import re
    src = open(STICKER_CONTRACT, encoding='utf-8').read()
    defs = src[src.index('const PACK_DEFS'):src.index('/** Bỏ dấu, chữ thường')]
    packs = []
    seen = set()
    for m in re.finditer(r"\{\s*id: '([^']+)',\s*label: '([^']+)',\s*items: \[(.*?)\],\s*\},", defs, re.S):
        pid, name, body = m.groups()
        stickers = []
        for code, words in re.findall(r"\['([0-9a-f_]+)',\s*'([^']*)'\]", body):
            if code in seen:
                raise SystemExit('trùng ' + code)
            seen.add(code)
            stickers.append({'id': 'noto-' + code, 'k': words.split('|')})
        packs.append({'id': pid, 'name': name, 'icon': stickers[0]['id'], 'stickers': stickers})
    json.dump({'packs': packs}, open('assets/chat/stickers.json', 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print('emoji', sum(len(g['emoji']) for g in out['groups']), 'nhãn dán', len(seen), 'bộ', len(packs))

main()

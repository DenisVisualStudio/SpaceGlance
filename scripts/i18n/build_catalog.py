#!/usr/bin/env python3
"""由 translations.py 生成 Resources/Localizable.xcstrings 和 InfoPlist.xcstrings，并校验占位符数量。"""
import json, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from translations import T, LANGS, INFO

root = os.path.join(os.path.dirname(__file__), "..", "..", "Resources")
strings = {}
for key, values in T.items():
    assert len(values) == len(LANGS), f"翻译数量不对：{key}"
    loc = {"zh-Hans": {"stringUnit": {"state": "translated", "value": key}}}
    for lang, value in zip(LANGS, values):
        assert value.count("%@") == key.count("%@"), f"占位符数量不对：{key} [{lang}]"
        loc[lang] = {"stringUnit": {"state": "translated", "value": value}}
    strings[key] = {"localizations": loc}
with open(os.path.join(root, "Localizable.xcstrings"), "w", encoding="utf-8") as f:
    json.dump({"sourceLanguage": "zh-Hans", "version": "1.0", "strings": strings}, f, ensure_ascii=False, indent=2, sort_keys=True)

info = {k: {"localizations": {l: {"stringUnit": {"state": "translated", "value": v}} for l, v in d.items()}} for k, d in INFO.items()}
with open(os.path.join(root, "InfoPlist.xcstrings"), "w", encoding="utf-8") as f:
    json.dump({"sourceLanguage": "zh-Hans", "version": "1.0", "strings": info}, f, ensure_ascii=False, indent=2, sort_keys=True)
print(f"已生成 {len(strings)} 条 × {len(LANGS) + 1} 种语言")

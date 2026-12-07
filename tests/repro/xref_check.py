#!/usr/bin/env python3
"""tests/repro/xref_check.py — 粗查跨模块引用：A 文件里写了 Mod.foo，但 Mod 里没定义 foo。

用来找"调用了别的模块里不存在的函数"这类问题（改名、删函数后常见）。
不检查同一文件内 local 函数的前向引用（例如之前 Screens.lua 的 OpenReward 那次）。
只靠正则，会有误报（例如运行时动态挂上去的字段），结果需要人工核对。

运行（仓库根目录）：
  python3 tests/repro/xref_check.py game/Screens.lua
  python3 tests/repro/xref_check.py game/Game.lua
  python3 tests/repro/xref_check.py main.lua

v14 输出：只有 game/Screens.lua 报 Game missing: ['summonQ']。
它在 Game.lua 126 行用多重赋值（Game.summonQ, Game.summonIdx, ... =）定义，
正则认不出，属于误报；其余为空。
"""
import os
import re
import sys

BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "scripts")


def defined_names(path):
    src = open(path, encoding="utf8").read()
    names = set()
    for m in re.finditer(r"function\s+([A-Za-z_]\w*)[.:]([A-Za-z_]\w*)", src):
        names.add(m.group(2))
    for m in re.finditer(r"^\s*([A-Za-z_]\w*)\.([A-Za-z_]\w*)\s*=", src, re.M):
        names.add(m.group(2))
    # 模块返回表里的顶层字段（4 空格缩进）
    for m in re.finditer(r"^\s{4}([A-Za-z_]\w*)\s*=", src, re.M):
        names.add(m.group(1))
    return names


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    rel = sys.argv[1]
    src = open(os.path.join(BASE, rel), encoding="utf8").read()
    reqs = dict(re.findall(r'local\s+(\w+)\s*=\s*require\("([^"]+)"\)', src))
    for alias, mod in reqs.items():
        p = os.path.join(BASE, mod + ".lua")
        if not os.path.exists(p):
            print("skip", alias, mod)
            continue
        defs = defined_names(p)
        used = set(re.findall(r"\b" + alias + r"[.:]([A-Za-z_]\w*)", src))
        # 本文件自己给模块挂的字段（如 Screens.X = ...）
        self_defs = set(re.findall(r"\b" + alias + r"\.([A-Za-z_]\w*)\s*=[^=]", src))
        missing = sorted(u for u in used if u not in defs and u not in self_defs)
        print(alias, mod, "missing:", missing)


if __name__ == "__main__":
    main()

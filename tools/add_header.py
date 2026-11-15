#!/usr/bin/env python3
# ***************************************************************************
#                          Ada Empires - add_header
#
#           Copyright (C) 2026 By Ulrik Hørlyk Hjort
#
# Permission is hereby granted, free of charge, to any person obtaining
# a copy of this software and associated documentation files (the
# "Software"), to deal in the Software without restriction, including
# without limitation the rights to use, copy, modify, merge, publish,
# distribute, sublicense, and/or sell copies of the Software, and to
# permit persons to whom the Software is furnished to do so, subject to
# the following conditions:
#
# The above copyright notice and this permission notice shall be
# included in all copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
# EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
# MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
# NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
# LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
# OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION
# WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
# ***************************************************************************

"""Run from the project root: python3 tools/add_header.py [new files...]
Prepend HEADER.txt to source files, FILE_DESCRIPTION -> 'Ada Empires - <module>'.
The template uses Ada '--' comments; other languages get their own prefix."""
import re, subprocess, sys
PROJECT = "Ada Empires"
tmpl = open("HEADER.txt", encoding="utf-8").read().rstrip("\n").split("\n")
width = max(len(l) for l in tmpl)
PREFIX = {".adb": "--", ".ads": "--", ".gpr": "--", ".py": "#", ".sh": "#",
          ".c": "//", ".h": "//"}
UNIT = re.compile(r"^\s*(?:package\s+body|package|procedure|function|project)\s+([A-Za-z_][\w.]*)", re.M)
files = subprocess.run(["git", "ls-files"], capture_output=True, text=True).stdout.split()
files += [f for f in sys.argv[1:]]
for f in files:
    ext = "." + f.rsplit(".", 1)[-1] if "." in f else ""
    if ext not in PREFIX:
        continue
    src = open(f, encoding="utf-8").read()
    head = "\n".join(src.split("\n")[:30])
    if re.search(r"^(--|#|//)\s+Copyright \(C\)", head, re.M):
        print("skip (has header)", f); continue
    shebang = ""
    if src.startswith("#!"):
        shebang, src = src.split("\n", 1)
        shebang += "\n"
    m = UNIT.search(src)
    if ext == ".py" or not m:
        mod = f.rsplit("/", 1)[-1].rsplit(".", 1)[0]
    else:
        mod = m.group(1) + (" project file" if ext == ".gpr" else "")
    desc = f"{PROJECT} - {mod}"
    out = []
    for l in tmpl:
        if "FILE_DESCRIPTION" in l:
            pad = (width - 2 - len(desc)) // 2
            l = "--" + " " * max(1, pad) + desc
        p = PREFIX[ext]
        if p != "--" and l.startswith("--"):
            l = p + l[2:] if l[2:3] in (" ", "") else p + " " + l.lstrip("-") if set(l) != {"-"} else p + l[2:]
        out.append(l.rstrip())
    open(f, "w", encoding="utf-8").write(shebang + "\n".join(out) + "\n\n" + src)
    print(desc, "->", f)

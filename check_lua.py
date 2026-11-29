# AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
"""Rough structural checker for Luau files: balanced blocks/brackets, obvious typos."""
import re, sys, pathlib

KW_OPEN = {"function", "if", "do", "repeat"}
def tokenize(src):
    i, n, line = 0, len(src), 1
    toks = []
    while i < n:
        c = src[i]
        if c == "\n":
            line += 1; i += 1; continue
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                end = src.find("]" + m.group(1) + "]", i)
                line += src.count("\n", i, end); i = end + len(m.group(1)) + 2
            else:
                j = src.find("\n", i); i = n if j == -1 else j
            continue
        m = re.match(r"\[(=*)\[", src[i:])
        if m:
            end = src.find("]" + m.group(1) + "]", i)
            line += src.count("\n", i, end); i = end + len(m.group(1)) + 2
            toks.append(("str", line)); continue
        if c in "\"'`":
            j = i + 1
            while j < n and src[j] != c:
                if src[j] == "\\": j += 1
                if src[j] == "\n" and c != "`": raise SyntaxError(f"line {line}: unterminated string")
                j += 1
            line += src.count("\n", i, j); i = j + 1
            toks.append(("str", line)); continue
        m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", src[i:])
        if m:
            w = m.group(0); prev = src[i-1] if i else ""
            toks.append(("kw" if prev not in ".:" else "name", w, line)); i += len(w); continue
        if c in "(){}[]":
            toks.append(("br", c, line))
        i += 1
    return toks

def check(path):
    src = pathlib.Path(path).read_text()
    toks = tokenize(src)
    stack = []
    pending_loop = 0
    errors = []
    for t in toks:
        if t[0] == "br":
            c, line = t[1], t[2]
            if c in "({[": stack.append((c, line))
            else:
                want = {")": "(", "}": "{", "]": "["}[c]
                if not stack or stack[-1][0] != want:
                    errors.append(f"line {line}: unexpected '{c}' (open: {stack[-1] if stack else None})"); return errors
                stack.pop()
        elif t[0] == "kw":
            w, line = t[1], t[2]
            if w in ("for", "while"):
                stack.append((w, line)); pending_loop += 1
            elif w == "do":
                if pending_loop: pending_loop -= 1
                else: stack.append(("do", line))
            elif w in ("function", "if", "repeat"):
                stack.append((w, line))
            elif w == "end":
                if not stack or stack[-1][0] in "({[" or stack[-1][0] == "repeat":
                    errors.append(f"line {line}: unexpected 'end' (open: {stack[-1] if stack else None})"); return errors
                stack.pop()
            elif w == "until":
                if not stack or stack[-1][0] != "repeat":
                    errors.append(f"line {line}: unexpected 'until'"); return errors
                stack.pop()
    if stack:
        errors.append(f"unclosed: {stack[-5:]}")
    # common mistakes
    for no, l in enumerate(src.splitlines(), 1):
        s = re.sub(r"--.*", "", l)
        if re.search(r"\bthen\s*$", s) and not re.search(r"\b(if|elseif)\b", s):
            errors.append(f"line {no}: 'then' without if")
        if "!=" in s and not re.search(r"[\"'].*!=.*[\"']", s):
            errors.append(f"line {no}: '!=' (use ~=)")
        if re.search(r"\belse if\b", s):
            errors.append(f"line {no}: 'else if' (use elseif)")
    return errors

bad = 0
for p in sorted(pathlib.Path(sys.argv[1]).rglob("*.lua")):
    errs = check(p)
    if errs:
        bad += 1
        print(p); [print("   ", e) for e in errs]
print("files with problems:", bad)

# AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
"""Builds KitsuneCraft.rbxlx (a Roblox place file you can open in Studio) from src/.
Run:  python3 tools/build_place.py
Rules: *.server.lua -> Script, *.client.lua -> LocalScript, *.lua -> ModuleScript, folders -> Folder."""
import pathlib, itertools
from xml.sax.saxutils import escape

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
ids = itertools.count(1)

def ref():
    return "RBX%08X" % next(ids)

def cdata(text):
    return "<![CDATA[" + text.replace("]]>", "]]]]><![CDATA[>") + "]]>"

def item(cls, name, children="", extra=""):
    return (f'<Item class="{cls}" referent="{ref()}"><Properties>'
            f'<string name="Name">{escape(name)}</string>{extra}</Properties>{children}</Item>')

def script_item(path):
    name = path.name
    if name.endswith(".server.lua"):
        cls, base = "Script", name[:-len(".server.lua")]
    elif name.endswith(".client.lua"):
        cls, base = "LocalScript", name[:-len(".client.lua")]
    else:
        cls, base = "ModuleScript", name[:-len(".lua")]
    src = path.read_text(encoding="utf-8")
    return item(cls, base, extra=f'<ProtectedString name="Source">{cdata(src)}</ProtectedString>')

def folder_contents(directory):
    out = []
    for p in sorted(directory.iterdir()):
        if p.is_dir():
            out.append(item("Folder", p.name, folder_contents(p)))
        elif p.suffix == ".lua":
            out.append(script_item(p))
    return "".join(out)

services = [
    item("Workspace", "Workspace", extra='<bool name="StreamingEnabled">false</bool>'),
    item("Players", "Players", extra='<bool name="CharacterAutoLoads">false</bool>'),
    item("ReplicatedStorage", "ReplicatedStorage",
         item("Folder", "Shared", folder_contents(SRC / "ReplicatedStorage/Shared"))),
    item("ServerScriptService", "ServerScriptService",
         script_item(SRC / "ServerScriptService/Main.server.lua")),
    item("ServerStorage", "ServerStorage",
         item("Folder", "Services", folder_contents(SRC / "ServerStorage/Services"))),
    item("StarterPlayer", "StarterPlayer",
         item("StarterPlayerScripts", "StarterPlayerScripts", folder_contents(SRC / "StarterPlayer/StarterPlayerScripts"))
         + item("StarterCharacterScripts", "StarterCharacterScripts", folder_contents(SRC / "StarterPlayer/StarterCharacterScripts"))),
    item("TextChatService", "TextChatService", extra='<token name="ChatVersion">1</token>'),
]

xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
       'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
       'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
       + "".join(services) + "</roblox>")
out = ROOT / "KitsuneCraft.rbxlx"
out.write_text(xml, encoding="utf-8")
print("wrote", out, len(xml), "bytes")
